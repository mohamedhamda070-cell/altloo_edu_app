import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'login.dart';
import 'store.dart';

/// ⬇️⬇️ مكان واحد لإعدادات الدعوات ⬇️⬇️
/// لو فاضي: نظام الدعوات بيقف والتطبيق بيفتح عادي (عشان التطبيق مايتقفلش على حد بالغلط).
const String kSupabaseUrl = String.fromEnvironment('SUPABASE_URL', defaultValue: '');
const String kSupabaseAnon = String.fromEnvironment('SUPABASE_ANON', defaultValue: '');

/// عدد الدعوات المطلوبة لفتح المنصة — غيّر الرقم من هنا وبس.
const int kInvitesRequired = 1;

/// مفتاح واحد: بوابة الدعوات مقفولة دلوقتي (قريباً). غيّره لـtrue لتشغيلها.
const bool kInviteGate = false;

bool get invitesEnabled => kSupabaseUrl.isNotEmpty && kSupabaseAnon.isNotEmpty;

Map<String, String> get _headers => {
      'apikey': kSupabaseAnon,
      'Authorization': 'Bearer $kSupabaseAnon',
      'Content-Type': 'application/json',
    };

String _rand(int n) {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final r = Random.secure();
  return List.generate(n, (_) => chars[r.nextInt(chars.length)]).join();
}

Future<dynamic> rpc(String fn, Map<String, dynamic> args) async {
  final res = await http
      .post(Uri.parse('$kSupabaseUrl/rest/v1/rpc/$fn'), headers: _headers, body: jsonEncode(args))
      .timeout(const Duration(seconds: 15));
  if (res.statusCode != 200) throw Exception('rpc ${res.statusCode}');
  return res.body.isEmpty ? null : jsonDecode(res.body);
}

/// كود المستخدم (بيتعمل مرة واحدة وبيتخزن على الجهاز).
Future<String> myCode() async {
  var code = Store.myInviteCode;
  if (code.isEmpty) {
    code = _rand(6);
    Store.myInviteCode = code;
  }
  await registerSelf();
  return code;
}

Future<void> registerSelf() async {
  if (!invitesEnabled || Store.myInviteCode.isEmpty) return;
  final tok = await googleIdToken();
  if (tok == null || tok.isEmpty) return;
  try {
    await rpc('tloo_register_t', {'p_token': tok, 'p_id': Store.deviceId, 'p_code': Store.myInviteCode, 'p_name': Store.gName.isEmpty ? null : Store.gName});
    if (Store.myInviter.isNotEmpty && !Store.inviterSynced) {
      final ok = await rpc('tloo_redeem_t', {'p_token': tok, 'p_code': Store.myInviter});
      if (ok == true) Store.inviterSynced = true;
    }
  } catch (_) {}
}

/// بيدخل كود صاحب الدعوة.
Future<bool> redeemCode(String raw) async {
  final code = raw.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  if (code.length < 4) return false;
  if (code == Store.myInviteCode) return false;
  if (!invitesEnabled) {
    Store.myInviter = code;
    return true;
  }
  try {
    await registerSelf();
    final tok = await googleIdToken();
    if (tok == null || tok.isEmpty) return false;
    final ok = await rpc('tloo_redeem_t', {'p_token': tok, 'p_code': code});
    if (ok == true) {
      Store.myInviter = code;
      Store.inviterSynced = true;
      return true;
    }
    return false;
  } catch (_) {
    return false;
  }
}

/// عدد الناس اللي دخلوا بكودي.
Future<int> myInviteCount() async {
  if (!invitesEnabled) return Store.inviteCountLocal;
  try {
    final tok = await googleIdToken();
    if (tok == null || tok.isEmpty) return Store.inviteCountLocal;
    final n = await rpc('tloo_count_t', {'p_token': tok});
    if (n is int) {
      Store.inviteCountLocal = n;
      return n;
    }
  } catch (_) {}
  return Store.inviteCountLocal;
}

/// هل المنصة اتفتحت؟
bool get isUnlocked => !invitesEnabled || Store.unlocked || Store.inviteCountLocal >= kInvitesRequired;

void checkUnlock(int count) {
  if (count >= kInvitesRequired) Store.unlocked = true;
}

String inviteLink(String code) => 'https://tloo.app/i/$code';
