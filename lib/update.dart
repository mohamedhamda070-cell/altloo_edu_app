import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'store.dart';
import 'theme.dart';

/// رقم النسخة الحالية (بيتحط وقت الـbuild).
const int kBuildNum = int.fromEnvironment('BUILD_NUM', defaultValue: 0);

/// مصدر آخر نسخة منشورة: ملف سطر واحد JSON في المستودع، بيتحدّث بعد كل build ناجح.
const String kVersionUrl = 'https://raw.githubusercontent.com/mohamedhamda070-cell/altloo_edu_app/main/version.json';
const String kDownloadUrl = 'https://github.com/mohamedhamda070-cell/altloo_edu_app/releases/download/latest/tloo1.apk';

/// بيرجّع آخر رقم نسخة منشور. لو الشبكة فشلت بيرجع آخر رقم معروف اتخزن قبل كده.
Future<int> latestBuild() async {
  try {
    final res = await http
        .get(Uri.parse('$kVersionUrl?t=${DateTime.now().millisecondsSinceEpoch}'),
            headers: {'Cache-Control': 'no-cache'})
        .timeout(const Duration(seconds: 8));
    if (res.statusCode == 200) {
      final n = (jsonDecode(res.body)['build'] as num).toInt();
      Store.latestKnownBuild = n;
      return n;
    }
  } catch (_) {}
  return Store.latestKnownBuild;
}

/// بوابة التحديث الإجباري: لو النسخة أقدم من المنشورة، التطبيق بيقف على شاشة التحديث.
class UpdateGate extends StatefulWidget {
  final Widget child;
  const UpdateGate({super.key, required this.child});
  @override
  State<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends State<UpdateGate> with WidgetsBindingObserver {
  bool _old = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _old = kBuildNum > 0 && Store.latestKnownBuild > kBuildNum;
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    if (kBuildNum == 0) return;
    final n = await latestBuild();
    if (mounted) setState(() => _old = n > kBuildNum);
  }

  @override
  Widget build(BuildContext context) {
    if (!_old) return widget.child;
    return PopScope(canPop: false, child: const UpdateScreen());
  }
}

class UpdateScreen extends StatelessWidget {
  const UpdateScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
        backgroundColor: kBg,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Icon(Icons.system_update, size: 72, color: kGoldDark),
              const SizedBox(height: 20),
              const Text('لازم تحدّث النسخة علشان تكمل',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: kInk, height: 1.4)),
              const SizedBox(height: 10),
              const Text('في نسخة أحدث من التطبيق. نزّلها وثبّتها وبعدين افتح التطبيق تاني.',
                  textAlign: TextAlign.center, style: TextStyle(color: Colors.black54, fontSize: 15, height: 1.5)),
              const SizedBox(height: 26),
              GoldButton(
                label: 'تحميل التحديث',
                onTap: () => launchUrl(Uri.parse(kDownloadUrl), mode: LaunchMode.externalApplication),
              ),
            ]),
          ),
        ),
    );
  }
}
