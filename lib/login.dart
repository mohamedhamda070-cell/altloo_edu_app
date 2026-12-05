import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'invite.dart';
import 'store.dart';
import 'theme.dart';

/// مفتاح واحد لتشغيل شاشة الدخول بجوجل.
const bool kGoogleLogin = true;

/// Web client ID (بيتحط كـserverClientId عشان جوجل يديني idToken يتحقق منه السيرفر).
const String kWebClientId = '408378950421-8kp9n0q9u13k48djcr55oohgadkt6o4e.apps.googleusercontent.com';

GoogleSignIn _gsi() => GoogleSignIn(scopes: const ['email', 'profile'], serverClientId: kWebClientId);

/// idToken جديد من حساب جوجل المسجّل (بيتجدد تلقائي).
/// [interactive] = لو مفيش حساب مسجّل أو الدخول الصامت فشل، افتح شاشة اختيار الحساب.
Future<String?> googleIdToken({bool interactive = false}) async {
  Future<String?> tryOnce(bool ask) async {
    try {
      final g = _gsi();
      var acc = g.currentUser ?? await g.signInSilently();
      if (acc == null && ask) acc = await g.signIn();
      final auth = await acc?.authentication;
      return auth?.idToken;
    } catch (_) {
      return null;
    }
  }

  final t = await tryOnce(false);
  if (t != null && t.isNotEmpty) return t;
  if (!interactive) return null;
  return tryOnce(true);
}

/// بيانات دخول المالك: الـidToken بس (السيرفر بيتحقق إن الإيميل في قائمة المالكين).
Future<String> adminCred({bool interactive = false}) async => (await googleIdToken(interactive: interactive)) ?? '';

/// هل الحساب الحالي مالك؟ التحقق على السيرفر.
Future<bool> isOwnerNow({bool interactive = false}) async {
  if (!invitesEnabled) return false;
  try {
    final t = await googleIdToken(interactive: interactive);
    if (t == null || t.isEmpty) return false;
    return await rpc('tloo_is_admin', {'p_secret': t}) == true;
  } catch (_) {
    return false;
  }
}

class LoginScreen extends StatefulWidget {
  final VoidCallback onDone;
  const LoginScreen({super.key, required this.onDone});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _busy = false;
  bool _failed = false;

  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final g = _gsi();
      final acc = await g.signIn();
      if (acc == null) {
        setState(() {
          _busy = false;
          _failed = true;
        });
        return;
      }
      Store.gEmail = acc.email;
      Store.gName = acc.displayName ?? '';
      await myCode();
      await registerSelf();
      if (mounted) widget.onDone();
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.account_circle, size: 84, color: kGoldDark),
            const SizedBox(height: 18),
            const Text('سجّل دخولك بحساب جوجل',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: kInk)),
            const SizedBox(height: 8),
            const Text('عشان نحفظ تقدّمك وتقدر تتواصل مع خدمة الطلاب.',
                textAlign: TextAlign.center, style: TextStyle(color: Colors.black54, fontSize: 15, height: 1.5)),
            const SizedBox(height: 28),
            _busy
                ? const CircularProgressIndicator(color: kGold)
                : GoldButton(label: 'الدخول بحساب جوجل', onTap: _signIn),
            if (_failed) ...[
              const SizedBox(height: 14),
              const Text('ماقدرناش نسجّل دخولك. جرّب تاني.', style: TextStyle(color: Colors.black54)),
              TextButton(
                onPressed: () {
                  Store.loginSkipped = true;
                  widget.onDone();
                },
                child: const Text('المتابعة بدون حساب'),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}
