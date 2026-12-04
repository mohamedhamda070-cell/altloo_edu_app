import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'store.dart';

/// ⬇️⬇️ مكان واحد لإعدادات الدعوات ⬇️⬇️
/// لو فاضي: نظام الدعوات بيقف والتطبيق بيفتح عادي (عشان التطبيق مايتقفلش على حد بالغلط).
const String kSupabaseUrl = String.fromEnvironment('SUPABASE_URL', defaultValue: '');
const String kSupabaseAnon = String.fromEnvironment('SUPABASE_ANON', defaultValue: '');

/// عدد الدعوات المطلوبة لفتح المنصة — غيّر الرقم من هنا وبس.
const int kInvitesRequired = 10;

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

/// كود المستخدم (بيتعمل مرة واحدة وبيتخزن على الجهاز).
Future<String> myCode() async {
  final saved = Store.myInviteCode;
  if (saved.isNotEmpty) return saved;
  final code = _rand(6);
  Store.myInviteCode = code;
  if (!invitesEnabled) return code;
  try {
    await http.post(
      Uri.parse('$kSupabaseUrl/rest/v1/tloo_users'),
      headers: {..._headers, 'Prefer': 'resolution=merge-duplicates,return=minimal'},
      body: jsonEncode([
        {'id': Store.deviceId, 'code': code}
      ]),
    ).timeout(const Duration(seconds: 12));
  } catch (_) {}
  return code;
}

/// بيدخل كود صاحب الدعوة. بيرجّع true لو الكود اتحفظ (حتى لو الشبكة فشلت بنحاول تاني بعدين).
Future<bool> redeemCode(String raw) async {
  final code = raw.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  if (code.length < 4) return false;
  if (code == Store.myInviteCode) return false;
  Store.myInviter = code;
  if (!invitesEnabled) return true;
  try {
    await http.post(
      Uri.parse('$kSupabaseUrl/rest/v1/tloo_invites'),
      headers: {..._headers, 'Prefer': 'resolution=merge-duplicates,return=minimal'},
      body: jsonEncode([
        {'inviter_code': code, 'invitee_id': Store.deviceId}
      ]),
    ).timeout(const Duration(seconds: 12));
    return true;
  } catch (_) {
    return true; // بنخليها محفوظة محلياً ونحاول تاني بعدين
  }
}

/// عدد الناس اللي دخلوا بكودي.
Future<int> myInviteCount() async {
  if (!invitesEnabled) return Store.inviteCountLocal;
  try {
    final res = await http.get(
      Uri.parse('$kSupabaseUrl/rest/v1/tloo_invites?inviter_code=eq.${Store.myInviteCode}&select=invitee_id'),
      headers: _headers,
    ).timeout(const Duration(seconds: 12));
    if (res.statusCode == 200) {
      final list = jsonDecode(res.body) as List;
      Store.inviteCountLocal = list.length;
      return list.length;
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
