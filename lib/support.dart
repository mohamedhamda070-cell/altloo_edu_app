import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'invite.dart';
import 'login.dart';
import 'store.dart';
import 'theme.dart';

class _Msg {
  final bool mine;
  final String body;
  _Msg(this.mine, this.body);
}

/// واجهة محادثة بسيطة بتتحدث كل كام ثانية. بتستخدمها خدمة الطلاب ولوحة المالك.
class _Thread extends StatefulWidget {
  final List<_Msg>? demo;
  final Future<List<_Msg>> Function() load;
  final Future<void> Function(String) send;
  final String hint;
  const _Thread({this.demo, required this.load, required this.send, required this.hint});
  @override
  State<_Thread> createState() => _ThreadState();
}

class _ThreadState extends State<_Thread> {
  List<_Msg> _msgs = [];
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  Timer? _t;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    if (widget.demo != null) {
      _msgs = widget.demo!;
      return;
    }
    _refresh();
    _t = Timer.periodic(const Duration(seconds: 6), (_) => _refresh());
  }

  @override
  void dispose() {
    _t?.cancel();
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final m = await widget.load();
      if (!mounted) return;
      final grew = m.length != _msgs.length;
      setState(() => _msgs = m);
      if (grew) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
        });
      }
    } catch (_) {}
  }

  Future<void> _go() async {
    final t = _ctrl.text.trim();
    if (t.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await widget.send(t);
      _ctrl.clear();
      await _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('الرسالة ماتبعتتش، جرّب تاني.')));
      }
    }
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Expanded(
        child: ListView(controller: _scroll, padding: const EdgeInsets.all(14), children: [
          for (final m in _msgs)
            Align(
              alignment: m.mine ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 5),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
                decoration: BoxDecoration(
                  gradient: m.mine ? kGoldGradient : null,
                  color: m.mine ? null : Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: m.mine ? null : Border.all(color: kGold.withOpacity(0.5)),
                  boxShadow: kShadow,
                ),
                child: SelectableText(m.body,
                    style: TextStyle(color: m.mine ? Colors.white : kInk, fontSize: 15.5, height: 1.5)),
              ),
            ),
        ]),
      ),
      Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        color: Colors.white,
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _ctrl,
              minLines: 1,
              maxLines: 4,
              onSubmitted: (_) => _go(),
              decoration: InputDecoration(
                hintText: widget.hint,
                filled: true,
                fillColor: kSoft,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
              ),
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: _go,
            child: Container(
              width: 46,
              height: 46,
              decoration: const BoxDecoration(shape: BoxShape.circle, gradient: kGoldGradient),
              child: const Icon(Icons.send_rounded, color: Colors.white, size: 22),
            ),
          ),
        ]),
      ),
    ]);
  }
}

/// خدمة الطلاب: الطالب بيكلّم صاحب المنصة والرد بيوصله هنا.
/// الهوية بتيجي من توكن جوجل والسيرفر بيطلع منها صاحب الرسالة، مفيش أي id في الطلب.
class SupportPage extends StatefulWidget {
  @visibleForTesting
  final List<List<dynamic>>? demo;
  const SupportPage({super.key, this.demo});
  @override
  State<SupportPage> createState() => _SupportPageState();
}

class _SupportPageState extends State<SupportPage> {
  bool _busy = false;

  Future<void> _signIn() async {
    setState(() => _busy = true);
    try {
      final g = GoogleSignIn(scopes: const ['email', 'profile'], serverClientId: kWebClientId);
      final acc = await g.signIn();
      if (acc != null) {
        Store.gEmail = acc.email;
        Store.gName = acc.displayName ?? '';
        await myCode();
        await registerSelf();
      }
    } catch (_) {}
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final demo = widget.demo;
    final needLogin = demo == null && Store.gEmail.isEmpty;
    return Column(children: [
      const GoldHeader(title: 'خدمة الطلاب', subtitle: 'اكتب رسالتك وهييجيلك رد هنا'),
      Expanded(
        child: (!invitesEnabled && demo == null)
            ? const Center(child: Text('الخدمة هتشتغل قريب.', style: TextStyle(color: Colors.black54)))
            : needLogin
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text('سجّل دخولك بحساب جوجل علشان تراسل خدمة الطلاب',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: kInk, fontSize: 16, height: 1.5)),
                        const SizedBox(height: 14),
                        GoldButton(label: _busy ? 'بنسجّل...' : 'تسجيل الدخول بجوجل', onTap: _busy ? () {} : _signIn),
                      ]),
                    ),
                  )
                : _Thread(
                    demo: demo == null ? null : [for (final d in demo) _Msg(d[0] as bool, d[1] as String)],
                    hint: 'اكتب رسالتك...',
                    load: () async {
                      final tok = await adminCred(interactive: true);
                      if (tok.isEmpty) return <_Msg>[];
                      final r = await rpc('tloo_inbox_t', {'p_token': tok}) as List;
                      return [for (final e in r) _Msg(e['from_admin'] != true, '${e['body']}')];
                    },
                    send: (t) async {
                      final tok = await adminCred(interactive: true);
                      if (tok.isEmpty) return;
                      await rpc('tloo_send_t', {'p_token': tok, 'p_body': t});
                    },
                  ),
      ),
    ]);
  }
}

/// لوحة المالك: عدد المستخدمين، قائمة المسجلين، ومحادثة مع أي مستخدم.
class AdminPage extends StatefulWidget {
  @visibleForTesting
  final Map? demo;
  const AdminPage({super.key, this.demo});
  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  int _total = 0;
  List _users = [];
  bool _loading = true;
  String? _err;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final Map r;
      if (widget.demo != null) {
        r = widget.demo!;
      } else {
        // توكن المالك: لو مفيش توكن بنطلب تسجيل دخول بدل ما الصفحة تفضل فاضية.
        final tok = await adminCred(interactive: true);
        if (tok.isEmpty) {
          if (mounted) setState(() {
                _loading = false;
                _err = 'محتاج تسجيل دخول بحساب جوجل.';
              });
          return;
        }
        r = await rpc('tloo_admin_stats', {'p_secret': tok}) as Map;
      }
      if (!mounted) return;
      setState(() {
        _total = (r['total'] as num).toInt();
        _users = r['users'] as List;
        _loading = false;
        _err = null;
      });
    } catch (_) {
      if (mounted) setState(() {
            _loading = false;
            _err = 'مش قادر أحمّل البيانات. جرّب تاني.';
          });
    }
  }

  String _d(dynamic s) => s == null ? '-' : '$s'.substring(0, 10);

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: kBg,
        appBar: AppBar(title: const Text('لوحة المالك'), backgroundColor: kGoldDark, foregroundColor: Colors.white, actions: [
          IconButton(onPressed: () {
            setState(() => _loading = true);
            _load();
          }, icon: const Icon(Icons.refresh)),
        ]),
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: kGold))
            : _err != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(_err!, textAlign: TextAlign.center, style: const TextStyle(color: kInk, fontSize: 16, height: 1.5)),
                        const SizedBox(height: 14),
                        GoldButton(label: 'تسجيل الدخول بجوجل', onTap: () {
                          setState(() => _loading = true);
                          _load();
                        }),
                      ]),
                    ),
                  )
                : ListView(padding: const EdgeInsets.all(14), children: [
                    GoldCard(
                      child: Row(children: [
                        const Expanded(child: Text('إجمالي المسجلين', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: kInk))),
                        Text('$_total', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 28, color: kGoldDark)),
                      ]),
                    ),
                    for (final u in _users)
                      GoldCard(
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => _AdminChat(user: u))).then((_) => _load()),
                        child: Row(children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text((u['name'] ?? '').toString().isEmpty ? 'كود ${u['code']}' : '${u['name']} (${u['code']})${(u['email'] ?? '').toString().isEmpty ? '' : '\n${u['email']}'}',
                                  style: const TextStyle(fontWeight: FontWeight.w800, color: kInk)),
                              const SizedBox(height: 4),
                              Text('سجّل: ${_d(u['created_at'])}   |   دعاه: ${u['invited_by'] ?? 'لا أحد'}   |   دعا: ${u['invited_count']}',
                                  style: const TextStyle(color: Colors.black54, fontSize: 13)),
                            ]),
                          ),
                          if ((u['msgs'] as num) > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(gradient: kGoldGradient, borderRadius: BorderRadius.circular(12)),
                              child: Text('${u['msgs']} رسالة', style: const TextStyle(color: Colors.white, fontSize: 12)),
                            ),
                          const Icon(Icons.chevron_left, color: kGoldDark),
                        ]),
                      ),
                  ]),
      ),
    );
  }
}

class _AdminChat extends StatelessWidget {
  final Map user;
  const _AdminChat({required this.user});
  @override
  Widget build(BuildContext context) {
    final id = user['id'] as String;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: kBg,
        appBar: AppBar(title: Text('محادثة ${user['code']}'), backgroundColor: kGoldDark, foregroundColor: Colors.white),
        body: _Thread(
          hint: 'اكتب ردك...',
          load: () async {
            final r = await rpc('tloo_admin_thread', {'p_secret': await adminCred(interactive: true), 'p_user': id}) as List;
            return [for (final e in r) _Msg(e['from_admin'] == true, '${e['body']}')];
          },
          send: (t) async => rpc('tloo_admin_reply', {'p_secret': await adminCred(interactive: true), 'p_user': id, 'p_body': t}),
        ),
      ),
    );
  }
}

@visibleForTesting
Widget adminChatPreview(Map user, List<List<dynamic>> msgs) => Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: kBg,
        appBar: AppBar(title: Text('محادثة ${user['code']}'), backgroundColor: kGoldDark, foregroundColor: Colors.white),
        body: _Thread(
          demo: [for (final d in msgs) _Msg(d[0] as bool, d[1] as String)],
          hint: 'اكتب ردك...',
          load: () async => [],
          send: (t) async {},
        ),
      ),
    );
