import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'invite.dart';
import 'login.dart';
import 'store.dart';

/// الذكاء الاصطناعي كله بيمر من السيرفر (Supabase Edge Function). مفيش أي مفتاح بيوصل للجهاز.
const String kAiBusy = 'مش قادر أرد دلوقتي، جرّب تاني بعد شوية.';

/// الزائر من غير حساب جوجل: true = مسموح له باستخدام محدود (الحد على السيرفر: GUEST_CHAT_LIMIT)، false = لازم تسجيل دخول.
const bool kGuestAi = true;

class ChatMsg {
  final bool user;
  final String text;
  final String? url;
  final String? localPath; // فيديو اتعمل على الموبايل
  ChatMsg(this.user, this.text, {this.url, this.localPath});
}

Future<http.Response?> aiCall(Map<String, dynamic> body, {int seconds = 60}) async {
  if (!invitesEnabled) return null;
  if (Store.gEmail.isEmpty && !kGuestAi) return null;
  try {
    final tok = Store.gEmail.isEmpty ? null : await googleIdToken();
    return await http
        .post(
          Uri.parse('$kSupabaseUrl/functions/v1/ai'),
          headers: {
            'Content-Type': 'application/json',
            'apikey': kSupabaseAnon,
            'Authorization': 'Bearer $kSupabaseAnon',
            'x-device': Store.deviceId,
            if (tok != null) 'x-g-token': tok,
          },
          body: jsonEncode(body),
        )
        .timeout(Duration(seconds: seconds));
  } catch (_) {
    return null;
  }
}

/// رسالة للطالب بتختلف حسب سبب الفشل (من غير أي اسم مزوّد).
String aiFailText(http.Response? r) {
  if (r != null && r.statusCode == 429) return 'خلّصت عدد الرسائل المتاح النهارده. جرّب تاني بكرة.';
  if (r != null && r.statusCode == 401) return 'سجّل دخولك بحساب جوجل علشان تكمل.';
  return kAiBusy;
}

Future<String> askAI(List<ChatMsg> history, String system) async {
  final h = history.length > 16 ? history.sublist(history.length - 16) : history;
  final r = await aiCall({
    'action': 'chat',
    'system': system,
    'messages': [
      for (final m in h) {'user': m.user, 'text': m.text}
    ],
  });
  if (r != null && r.statusCode == 200) {
    try {
      final t = jsonDecode(utf8.decode(r.bodyBytes))['text'];
      if (t is String && t.trim().isNotEmpty) return t;
    } catch (_) {}
  }
  return aiFailText(r);
}

/// فيديو من صورة: السيرفر بيجرّب المصادر بالترتيب ويرجّع رابط الفيديو (أو null).
Future<String?> aiVideo(File image, String prompt) async {
  final bytes = await image.readAsBytes();
  final r = await aiCall({'action': 'video', 'prompt': prompt, 'image': base64Encode(bytes)}, seconds: 170);
  if (r != null && r.statusCode == 200) {
    try {
      final u = jsonDecode(utf8.decode(r.bodyBytes))['url'];
      if (u is String && u.isNotEmpty) return u;
    } catch (_) {}
  }
  return null;
}

String tutorSystem(String stage, String? subject) =>
    'أنت «المدرّس الذكي» في تطبيق «منصة التلو للذكاء الاصطناعي» لطلاب مصريين. '
    'الطالب في المرحلة: $stage${subject != null ? ' والمادة: $subject' : ''}. '
    'اشرح بالعربي المصري المبسّط خطوة بخطوة بأمثلة قصيرة، واسأل الطالب سؤال فهم في الآخر. '
    'لو سأل عن بحث، اديله خطوات وأفكار ومصادر عامة. خلي الرد مختصر ومنظّم من غير رموز markdown. ما تذكرش أي اسم موديل أو شركة أو منصة ذكاء اصطناعي، قول بس إنك جزء من منصة التلو.';

const assistantSystem =
    'أنت «المساعد الذكي» في تطبيق «منصة التلو للذكاء الاصطناعي». بتساعد الطالب في تنظيم يومه والمذاكرة '
    'والأسئلة العامة بالعربي المصري الودود وبخطوات قصيرة وواضحة. خلي الرد مختصر من غير رموز markdown. ما تذكرش أي اسم موديل أو شركة أو منصة ذكاء اصطناعي، قول بس إنك جزء من منصة التلو.';
