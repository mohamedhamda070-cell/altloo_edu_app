import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'invite.dart';
import 'store.dart';
import 'theme.dart';

/// شاشة واحدة هادية عند أول تشغيل: ادعُ أصحابك بكودك، أو دخّل كود صاحبك.
class InviteGate extends StatefulWidget {
  final VoidCallback onUnlocked;
  const InviteGate({super.key, required this.onUnlocked});
  @override
  State<InviteGate> createState() => _InviteGateState();
}

class _InviteGateState extends State<InviteGate> {
  final _ctrl = TextEditingController();
  String _code = '';
  int _count = 0;
  bool _busy = false;
  String? _note;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final c = await myCode();
    final n = await myInviteCount();
    checkUnlock(n);
    if (!mounted) return;
    setState(() {
      _code = c;
      _count = n;
    });
    if (n >= kInvitesRequired) widget.onUnlocked();
  }

  Future<void> _refresh() async {
    final n = await myInviteCount();
    checkUnlock(n);
    if (!mounted) return;
    setState(() => _count = n);
    if (n >= kInvitesRequired) widget.onUnlocked();
  }

  Future<void> _share() async {
    final text = 'ادخل منصة التلو للذكاء الاصطناعي معايا. كود الدعوة بتاعي: $_code';
    try {
      await Share.share(text, subject: 'دعوة لمنصة التلو');
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) setState(() => _note = 'اتنسخ الكود، ابعته لأصحابك.');
    }
  }

  Future<void> _redeem() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _note = null;
    });
    final ok = await redeemCode(_ctrl.text);
    await _refresh();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _note = ok ? 'تمام، اتسجلت دعوتك.' : 'الكود مش صح، راجع الكود وجرب تاني.';
      if (ok) _ctrl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final done = _count >= kInvitesRequired;
    return Scaffold(
      backgroundColor: kBg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 28),
          children: [
            const Text('عشان تفتح المنصة، ادعُ أصحابك',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: kInk, height: 1.35)),
            const SizedBox(height: 8),
            Text('كل صاحب بيدخل بكودك بيتحسب لك. لما يوصلوا $kInvitesRequired تفتح المنصة كلها.',
                style: const TextStyle(color: Colors.black54, fontSize: 15, height: 1.5)),
            const SizedBox(height: 22),
            GoldCard(
              child: Column(children: [
                const Text('كود الدعوة بتاعك', style: TextStyle(color: Colors.black54)),
                const SizedBox(height: 8),
                Text(_code.isEmpty ? '···' : _code,
                    style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: kGoldDark, letterSpacing: 6)),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(child: GoldButton(label: 'شارك الكود', onTap: _share)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GoldButton(
                      label: 'انسخ',
                      onTap: () async {
                        await Clipboard.setData(ClipboardData(text: _code));
                        if (mounted) setState(() => _note = 'اتنسخ.');
                      },
                    ),
                  ),
                ]),
              ]),
            ),
            const SizedBox(height: 14),
            GoldCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Expanded(
                    child: Text('اللي دخلوا بكودك', style: TextStyle(fontWeight: FontWeight.w800, color: kInk, fontSize: 16)),
                  ),
                  Text('$_count / $kInvitesRequired',
                      style: const TextStyle(fontWeight: FontWeight.w900, color: kGoldDark, fontSize: 18)),
                ]),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: LinearProgressIndicator(
                    value: (_count / kInvitesRequired).clamp(0.0, 1.0),
                    minHeight: 10,
                    backgroundColor: kSoft,
                    valueColor: const AlwaysStoppedAnimation(kGoldDark),
                  ),
                ),
                if (done) ...[
                  const SizedBox(height: 14),
                  GoldButton(label: 'افتح المنصة', onTap: widget.onUnlocked),
                ],
              ]),
            ),
            const SizedBox(height: 14),
            GoldCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('صاحبك بعتلك كود؟', style: TextStyle(fontWeight: FontWeight.w800, color: kInk, fontSize: 16)),
                const SizedBox(height: 10),
                TextField(
                  controller: _ctrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    hintText: 'اكتب الكود هنا',
                    filled: true,
                    fillColor: kSoft,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 10),
                GoldButton(label: _busy ? 'بنحفظ...' : 'دخّل الكود', onTap: _redeem),
                if (_note != null) ...[
                  const SizedBox(height: 8),
                  Text(_note!, style: const TextStyle(color: Colors.black54)),
                ],
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
