import 'package:shared_preferences/shared_preferences.dart';

import 'invite.dart';

const kStages = ['ابتدائي', 'إعدادي', 'ثانوي', 'جامعة'];
const kSubjects = ['الرياضيات', 'العلوم', 'اللغة العربية', 'الإنجليزي'];

class Store {
  static late SharedPreferences p;

  /// نص المساعد اللي المالك بيعدّله من لوحة التحكم (فاضي = النص الافتراضي).
  static String assistantText = '';
  /// مفاتيح التشغيل من السيرفر (subscription / coins / invites).
  static Map<String, bool> flags = {};

  /// بنقرا الإعدادات العامة من السيرفر في الخلفية، من غير ما نعطّل فتح التطبيق.
  static Future<void> loadPublic() async {
    try {
      final r = await rpc('tloo_public', {});
      if (r is! Map) return;
      assistantText = '${r['assistant'] ?? ''}';
      final f = (r['flags'] as Map?) ?? {};
      flags = {
        for (final e in f.entries) '${e.key}': e.value == true || '${e.value}' == '1',
      };
    } catch (_) {}
  }

  static Future<void> init() async => p = await SharedPreferences.getInstance();

  static String get stage => p.getString('stage') ?? kStages[0];
  static set stage(String v) => p.setString('stage', v);

  static bool get dhikrOn => p.getBool('dhikr_on') ?? true;
  static set dhikrOn(bool v) => p.setBool('dhikr_on', v);

  static String get deviceId {
    var v = p.getString('device_id') ?? '';
    if (v.isEmpty) {
      v = 'd${DateTime.now().microsecondsSinceEpoch}${(1000 + (DateTime.now().millisecond))}';
      p.setString('device_id', v);
    }
    return v;
  }

  static String get myInviteCode => p.getString('invite_code') ?? '';
  static set myInviteCode(String v) => p.setString('invite_code', v);

  static String get myInviter => p.getString('inviter') ?? '';
  static set myInviter(String v) => p.setString('inviter', v);

  static int get inviteCountLocal => p.getInt('invite_count') ?? 0;
  static set inviteCountLocal(int v) => p.setInt('invite_count', v);

  static bool get inviterSynced => p.getBool('inviter_synced') ?? false;
  static set inviterSynced(bool v) => p.setBool('inviter_synced', v);

  static int get latestKnownBuild => p.getInt('latest_build') ?? 0;
  static set latestKnownBuild(int v) => p.setInt('latest_build', v);

  static String get gEmail => p.getString('g_email') ?? '';
  static set gEmail(String v) => p.setString('g_email', v);
  static String get gName => p.getString('g_name') ?? '';
  static set gName(String v) => p.setString('g_name', v);

  static bool get loginSkipped => p.getBool('login_skipped') ?? false;
  static set loginSkipped(bool v) => p.setBool('login_skipped', v);

  static bool get unlocked => p.getBool('unlocked') ?? false;
  static set unlocked(bool v) => p.setBool('unlocked', v);

  /// رسالة الترحيب بتظهر مرة واحدة بس
  static bool get welcomeShown => p.getBool('welcome_shown') ?? false;
  static set welcomeShown(bool v) => p.setBool('welcome_shown', v);

  /// الرد بالصوت في المساعد الذكي
  static bool get voiceOn => p.getBool('voice_on') ?? true;
  static set voiceOn(bool v) => p.setBool('voice_on', v);


  static int points(String subject) => p.getInt('pts_$subject') ?? 0;
  static void addPoint(String subject, [int n = 1]) {
    p.setInt('pts_$subject', points(subject) + n);
    _touchToday();
  }

  static int get totalPoints => kSubjects.fold(0, (a, s) => a + points(s));

  static String _today() {
    final d = DateTime.now();
    return '${d.year}-${d.month}-${d.day}';
  }

  static List<String> get days => p.getStringList('days') ?? [];

  static void _touchToday() {
    final d = days;
    if (!d.contains(_today())) {
      d.add(_today());
      p.setStringList('days', d);
    }
  }

  static int get streak {
    final d = days.toSet();
    var n = 0;
    var cur = DateTime.now();
    while (d.contains('${cur.year}-${cur.month}-${cur.day}')) {
      n++;
      cur = cur.subtract(const Duration(days: 1));
    }
    return n;
  }
}
