import 'package:flutter/material.dart';

import 'invite.dart';
import 'login.dart';
import 'store.dart';
import 'support.dart';
import 'theme.dart';

/// لوحة التحكم: المستخدمون، الإشعارات، الكوينز، المحتوى، ومفاتيح التشغيل.
/// كل عملية بتروح للسيرفر بتوكن جوجل، والسيرفر هو اللي بيتحقق من الصلاحية.
class AdminPage extends StatefulWidget {
  @visibleForTesting
  final Map? demo;
  const AdminPage({super.key, this.demo});

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  bool _loading = true;
  String? _err;
  String _role = '';
  int _total = 0;
  int _blocked = 0;
  int _coins = 0;
  int _mods = 0;
  int _msgs = 0;
  List _users = [];
  List _content = [];
  Map<String, bool> _flags = {};
  String _assistant = '';

  String _q = '';
  final _search = TextEditingController();
  final Set<String> _open = {};
  bool _allUsers = true;
  final _notifyBody = TextEditingController();
  final _notifyUser = TextEditingController();
  final _coinUser = TextEditingController();
  final _coinAmount = TextEditingController();

  bool get _isOwner => _role == 'owner';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    _notifyBody.dispose();
    _notifyUser.dispose();
    _coinUser.dispose();
    _coinAmount.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (widget.demo != null) {
      _apply(widget.demo!);
      return;
    }
    setState(() => _loading = true);
    try {
      final tok = await adminCred(interactive: true);
      if (tok.isEmpty) {
        if (mounted) {
          setState(() {
            _loading = false;
            _err = 'محتاج تسجيل دخول بحساب جوجل.';
          });
        }
        return;
      }
      final r = await rpc('tloo_admin_stats', {'p_secret': tok}) as Map;
      if (!mounted) return;
      _apply(r);
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _err = 'مش قادر أحمّل البيانات. جرّب تاني.';
        });
      }
    }
  }

  void _apply(Map r) {
    final us = (r['users'] as List?) ?? [];
    final f = (r['flags'] as Map?) ?? {};
    setState(() {
      _role = '${r['role'] ?? ''}';
      _total = ((r['total'] as num?) ?? 0).toInt();
      _blocked = ((r['blocked'] as num?) ?? 0).toInt();
      _coins = ((r['coins'] as num?) ?? 0).toInt();
      _users = us;
      _mods = us.where((u) => '${u['role']}' == 'mod').length;
      _msgs = us.fold<int>(0, (a, u) => a + (((u['msgs'] as num?) ?? 0).toInt()));
      _content = (r['content'] as List?) ?? [];
      _flags = {
        for (final e in f.entries) '${e.key}': '${e.value}' == '1' || '${e.value}' == 'true',
      };
      _assistant = '${r['assistant'] ?? ''}';
      _loading = false;
      _err = null;
    });
  }

  void _snack(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _call(String fn, Map<String, dynamic> args, String ok) async {
    try {
      final tok = await adminCred(interactive: true);
      if (tok.isEmpty) {
        _snack('محتاج تسجيل دخول بحساب جوجل.');
        return;
      }
      final r = await rpc(fn, {'p_secret': tok, ...args});
      String extra = '';
      if (r is Map && r['sent'] != null) extra = ' (${r['sent']})';
      if (r is Map && r['balance'] != null) extra = ' — الرصيد: ${r['balance']}';
      _snack('$ok$extra');
      await _load();
    } catch (_) {
      _snack('مش قادر أنفّذ العملية. جرّب تاني.');
    }
  }

  Map? _findUser(String q) {
    final s = q.trim().toLowerCase();
    if (s.isEmpty) return null;
    for (final u in _users) {
      final code = '${u['code'] ?? ''}'.toLowerCase();
      final email = '${u['email'] ?? ''}'.toLowerCase();
      final name = '${u['name'] ?? ''}'.toLowerCase();
      if (code == s || email == s || name == s) return u as Map;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: kBg,
        appBar: AppBar(
          title: const Text('لوحة التحكم'),
          backgroundColor: kGoldDark,
          foregroundColor: Colors.white,
          actions: [
            IconButton(
              onPressed: _load,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: kGold))
            : _err != null
                ? _errorView()
                : RefreshIndicator(
                    onRefresh: _load,
                    color: kGold,
                    child: ListView(padding: const EdgeInsets.all(14), children: [
                      Row(children: [
                        _stat('$_total', 'الطلبة'),
                        const SizedBox(width: 10),
                        _stat('$_msgs', 'رسائل جديدة'),
                        const SizedBox(width: 10),
                        _stat('$_mods', 'مشرفين'),
                      ]),
                      const SizedBox(height: 12),
                      _usersSection(),
                      const SizedBox(height: 12),
                      _notifySection(),
                      const SizedBox(height: 12),
                      _coinsSection(),
                      const SizedBox(height: 12),
                      _contentSection(),
                      const SizedBox(height: 12),
                      _flagsSection(),
                    ]),
                  ),
      ),
    );
  }

  Widget _errorView() => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_err!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: kInk, fontSize: 16, height: 1.5)),
            const SizedBox(height: 14),
            GoldButton(
                label: 'تسجيل الدخول بجوجل',
                onTap: () {
                  setState(() => _loading = true);
                  _load();
                }),
          ]),
        ),
      );

  Widget _stat(String n, String label) => Expanded(
        child: GoldCard(
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 6),
          child: Column(children: [
            Text(n, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900, color: kGoldDark)),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 11.5, color: Colors.black54)),
          ]),
        ),
      );

  Widget _section(String title, {String? sub, required Widget child}) => GoldCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 5,
              height: 19,
              decoration: BoxDecoration(gradient: kGoldGradient, borderRadius: BorderRadius.circular(3)),
            ),
            const SizedBox(width: 8),
            Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: kInk)),
          ]),
          if (sub != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(sub, style: const TextStyle(fontSize: 12.5, color: Colors.black54)),
            ),
          const SizedBox(height: 12),
          child,
        ]),
      );

  Widget _pill(String t, {bool on = false, VoidCallback? onTap}) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            gradient: on ? kGoldGradient : null,
            color: on ? null : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: on ? Colors.transparent : kGold.withValues(alpha: 0.45)),
          ),
          child: Text(t,
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w800, color: on ? Colors.white : kGoldDark)),
        ),
      );

  Widget _smallBtn(String t, {bool solid = false, IconData? icon, VoidCallback? onTap}) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: BoxDecoration(
            gradient: solid ? kGoldGradient : null,
            color: solid ? null : const Color(0xFFFDF6E7),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: kGold.withValues(alpha: 0.5)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) Icon(icon, size: 15, color: solid ? Colors.white : kGoldDark),
            if (icon != null) const SizedBox(width: 5),
            Text(t,
                style: TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w800, color: solid ? Colors.white : kGoldDark)),
          ]),
        ),
      );

  Widget _field(String hint, TextEditingController c, {String? tail, TextInputType? kb, VoidCallback? tailTap}) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: kGold.withValues(alpha: 0.4)),
        ),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: c,
              keyboardType: kb,
              style: const TextStyle(fontSize: 13.5, color: kInk),
              decoration: InputDecoration(hintText: hint, border: InputBorder.none, isDense: true, contentPadding: const EdgeInsets.symmetric(vertical: 12)),
            ),
          ),
          if (tail != null)
            GestureDetector(
              onTap: tailTap,
              child: Text(tail,
                  style: const TextStyle(fontSize: 13, color: kGoldDark, fontWeight: FontWeight.w800)),
            ),
        ]),
      );

  // ===== المستخدمون =====
  Widget _usersSection() {
    final q = _q.trim().toLowerCase();
    final list = q.isEmpty
        ? _users
        : _users.where((u) {
            final s = '${u['name'] ?? ''} ${u['email'] ?? ''} ${u['code'] ?? ''}'.toLowerCase();
            return s.contains(q);
          }).toList();
    return _section('المستخدمون',
        sub: _blocked > 0 ? 'بحث بالاسم أو الكود — $_blocked محظور' : 'بحث بالاسم أو الكود، وبعدها تحكم كامل في الحساب',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: kGold.withValues(alpha: 0.4)),
            ),
            child: TextField(
              controller: _search,
              onChanged: (v) => setState(() => _q = v),
              style: const TextStyle(fontSize: 13.5, color: kInk),
              decoration: const InputDecoration(
                hintText: 'ابحث بالاسم أو الكود...',
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Text('مفيش طلبة مطابقين.', style: TextStyle(color: Colors.black54)),
            ),
          for (final u in list) _userCard(u as Map),
        ]));
  }

  Widget _userCard(Map u) {
    final id = '${u['id']}';
    final open = _open.contains(id);
    final blocked = u['blocked'] == true;
    final archived = u['archived'] == true;
    final isMod = '${u['role']}' == 'mod';
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: kGold.withValues(alpha: 0.45)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          InkWell(
            onTap: () => setState(() => open ? _open.remove(id) : _open.add(id)),
            child: Row(children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: kGold.withValues(alpha: 0.16),
                child: const Icon(Icons.person, color: kGoldDark, size: 19),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text((u['name'] ?? '').toString().isEmpty ? 'كود ${u['code']}' : '${u['name']}',
                      style: const TextStyle(fontWeight: FontWeight.w800, color: kInk, fontSize: 13.5)),
                  if ((u['email'] ?? '').toString().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Text('${u['email']}',
                          style: const TextStyle(fontSize: 11.5, color: Colors.black54)),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                        'كود ${u['code']}  ·  ${u['coins'] ?? 0} كوينز  ·  ${u['msgs'] ?? 0} رسالة',
                        style: const TextStyle(fontSize: 11.5, color: Colors.black54)),
                  ),
                ]),
              ),
              _pill(archived ? 'مؤرشف' : blocked ? 'محظور' : isMod ? 'مشرف' : 'نشط',
                  on: !archived && !blocked),
              const SizedBox(width: 4),
              Icon(open ? Icons.expand_less : Icons.expand_more, color: kGoldDark, size: 20),
            ]),
          ),
          if (open) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              _smallBtn(blocked ? 'تفعيل' : 'حظر',
                  icon: blocked ? Icons.lock_open : Icons.block,
                  onTap: () => _call('tloo_admin_user', {'p_user': id, 'p_action': blocked ? 'unblock' : 'block'}, blocked ? 'تم التفعيل' : 'تم الحظر')),
              _smallBtn('المحادثة',
                  icon: Icons.chat_bubble_outline,
                  onTap: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => adminChatPage(u)))
                      .then((_) => _load())),
              if (_isOwner)
                _smallBtn(archived ? 'رجوع للأرشيف' : 'أرشفة',
                    icon: archived ? Icons.unarchive_outlined : Icons.archive_outlined,
                    onTap: () => _call('tloo_admin_user', {'p_user': id, 'p_action': archived ? 'unarchive' : 'archive'}, archived ? 'تم الرجوع' : 'تمت الأرشفة')),
              if (_isOwner)
                _smallBtn(isMod ? 'إلغاء المشرف' : 'تعيين مشرف',
                    icon: Icons.verified_user_outlined,
                    solid: !isMod,
                    onTap: () => _call('tloo_admin_user', {'p_user': id, 'p_action': isMod ? 'remove_mod' : 'make_mod'}, isMod ? 'اتشال' : 'اتعين مشرف')),
            ]),
          ],
        ]),
      ),
    );
  }

  // ===== إشعار =====
  Widget _notifySection() => _section('إشعار', child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          _pill('لكل الطلبة', on: _allUsers, onTap: () => setState(() => _allUsers = true)),
          const SizedBox(width: 8),
          _pill('لطالب واحد', on: !_allUsers, onTap: () => setState(() => _allUsers = false)),
        ]),
        const SizedBox(height: 11),
        if (!_allUsers) ...[
          _field('كود الطالب أو إيميله...', _notifyUser),
          const SizedBox(height: 10),
        ],
        _field('اكتب نص الإشعار...', _notifyBody),
        const SizedBox(height: 11),
        GoldButton(
            label: 'إرسال الإشعار',
            onTap: () {
              final body = _notifyBody.text.trim();
              if (body.isEmpty) {
                _snack('اكتب نص الإشعار الأول.');
                return;
              }
              String? target;
              if (!_allUsers) {
                final u = _findUser(_notifyUser.text);
                if (u == null) {
                  _snack('مش لاقي الطالب ده.');
                  return;
                }
                target = '${u['id']}';
              }
              _notifyBody.clear();
              _call('tloo_admin_notify', {'p_body': body, 'p_user': target}, 'اتبعت الإشعار');
            }),
      ]));

  // ===== الكوينز =====
  Widget _coinsSection() => _section('الكوينز',
      sub: _isOwner ? null : 'الكوينز للمالك فقط',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _field('كود الطالب أو إيميله...', _coinUser),
        const SizedBox(height: 10),
        _field('عدد الكوينز', _coinAmount, tail: '${_coins} إجمالي', kb: TextInputType.number),
        const SizedBox(height: 11),
        Row(children: [
          Expanded(
            child: GoldButton(
                label: 'إضافة',
                onTap: _isOwner ? () => _coinsOp(1) : null),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              onTap: _isOwner ? () => _coinsOp(-1) : null,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: kGold, width: 1.4),
                ),
                child: const Text('خصم',
                    style: TextStyle(color: kGoldDark, fontWeight: FontWeight.w800, fontSize: 15)),
              ),
            ),
          ),
        ]),
      ]));

  void _coinsOp(int sign) {
    final u = _findUser(_coinUser.text);
    if (u == null) {
      _snack('مش لاقي الطالب ده.');
      return;
    }
    final n = int.tryParse(_coinAmount.text.trim());
    if (n == null || n <= 0) {
      _snack('اكتب عدد كوينز صحيح.');
      return;
    }
    _coinAmount.clear();
    _call('tloo_admin_coins', {'p_user': '${u['id']}', 'p_delta': sign * n}, sign > 0 ? 'اتضافت الكوينز' : 'اتخصمت الكوينز');
  }

  // ===== المحتوى =====
  Widget _contentSection() => _section('المحتوى', child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          _smallBtn('مادة جديدة', icon: Icons.add, solid: true, onTap: () => _addContent('subject')),
          _smallBtn('درس جديد', icon: Icons.playlist_add, onTap: () => _addContent('lesson')),
          _smallBtn('نص المساعد', icon: Icons.edit_outlined, onTap: _editAssistant),
        ]),
        if (_content.isNotEmpty) const SizedBox(height: 10),
        for (final c in _content)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(children: [
              const Icon(Icons.article_outlined, size: 16, color: kGoldDark),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                    '${c['kind'] == 'subject' ? 'مادة' : c['kind'] == 'lesson' ? 'درس' : 'محتوى'}: ${c['title']}'
                    '${(c['subject'] ?? '').toString().isEmpty ? '' : ' — ${c['subject']}'}',
                    style: const TextStyle(fontSize: 12.5, color: kInk)),
              ),
              if (_isOwner)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.delete_outline, size: 18, color: Colors.black45),
                  onPressed: () => _call('tloo_admin_content_del', {'p_id': c['id']}, 'اتشال'),
                ),
            ]),
          ),
      ]));

  List<String> get _subjectNames => [
        ...kSubjects,
        for (final c in _content)
          if (c['kind'] == 'subject') '${c['title']}',
      ];

  Future<void> _addContent(String kind) async {
    final t = TextEditingController();
    final b = TextEditingController();
    String subj = _subjectNames.first;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text(kind == 'subject' ? 'مادة جديدة' : 'درس جديد'),
          content: StatefulBuilder(
            builder: (d2, setS) => Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: t, decoration: const InputDecoration(labelText: 'العنوان')),
              TextField(controller: b, decoration: const InputDecoration(labelText: 'التفاصيل'), maxLines: 3),
              if (kind == 'lesson')
                DropdownButtonFormField<String>(
                  value: subj,
                  items: [for (final s in _subjectNames) DropdownMenuItem(value: s, child: Text(s))],
                  onChanged: (v) => setS(() => subj = v ?? subj),
                  decoration: const InputDecoration(labelText: 'المادة'),
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('إلغاء')),
            TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('إضافة')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (t.text.trim().isEmpty) {
      _snack('اكتب العنوان.');
      return;
    }
    await _call('tloo_admin_content',
        {'p_kind': kind, 'p_title': t.text.trim(), 'p_body': b.text.trim(), 'p_subject': kind == 'lesson' ? subj : null},
        'اتضاف');
  }

  Future<void> _editAssistant() async {
    final t = TextEditingController(text: _assistant);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('نص المساعد الذكي'),
          content: TextField(controller: t, maxLines: 6, decoration: const InputDecoration(hintText: 'نص تعريفي للمساعد...')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('إلغاء')),
            TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('حفظ')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await _call('tloo_admin_assistant', {'p_text': t.text}, 'اتحفظ');
  }

  // ===== مفاتيح التشغيل =====
  Widget _flagsSection() {
    Widget row(String key, String label, String note) {
      final on = _flags[key] ?? false;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: kInk)),
              Text(note, style: const TextStyle(fontSize: 11.5, color: Colors.black54)),
            ]),
          ),
          Switch(
            value: on,
            onChanged: _isOwner
                ? (v) => _call('tloo_admin_flag', {'p_key': key, 'p_on': v}, v ? 'اتفتح' : 'اتقفل')
                : null,
          ),
        ]),
      );
    }

    return _section('مفاتيح التشغيل',
        sub: _isOwner ? null : 'المفاتيح للمالك فقط',
        child: Column(children: [
          row('subscription', 'الاشتراك الشهري', (_flags['subscription'] ?? false) ? 'مفتوح للطلبة' : 'مقفول — بيظهر «قريبًا»'),
          row('coins', 'الكوينز', (_flags['coins'] ?? false) ? 'الشراء شغال' : 'مقفول — بيظهر «قريبًا»'),
          row('invites', 'دعوة الأصدقاء', (_flags['invites'] ?? false) ? 'مفتوحة' : 'مقفولة — بيظهر «قريبًا»'),
        ]));
  }
}
