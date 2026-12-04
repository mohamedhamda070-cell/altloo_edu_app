import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'video_studio.dart';
import 'gemini.dart';
import 'store.dart';
import 'theme.dart';

class ChatView extends StatefulWidget {
  final String title;
  final String subtitle;
  final String hint;
  final String Function() system;
  final String? progressSubject;
  final List<String> quick;
  final String welcome;
  final String? pendingPrompt;
  final int pendingNonce;
  final bool allowImages;
  const ChatView({
    super.key,
    required this.title,
    required this.subtitle,
    required this.hint,
    required this.system,
    required this.welcome,
    this.quick = const [],
    this.progressSubject,
    this.pendingPrompt,
    this.pendingNonce = 0,
    this.allowImages = false,
  });
  @override
  State<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<ChatView> with AutomaticKeepAliveClientMixin {
  final List<ChatMsg> _msgs = [];
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  bool _busy = false;
  int _lastNonce = 0;
  final List<File> _imgs = [];

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _msgs.add(ChatMsg(false, widget.welcome));
  }

  @override
  void didUpdateWidget(covariant ChatView old) {
    super.didUpdateWidget(old);
    final p = widget.pendingPrompt;
    if (p != null && widget.pendingNonce != _lastNonce) {
      _lastNonce = widget.pendingNonce;
      WidgetsBinding.instance.addPostFrameCallback((_) => _send(p));
    }
  }

  Future<void> _pickImages() async {
    final files = await ImagePicker().pickMultiImage(maxWidth: 1280, imageQuality: 85);
    if (files.isNotEmpty) setState(() => _imgs.addAll(files.map((f) => File(f.path))));
  }

  Future<void> _send(String text) async {
    text = text.trim();
    if ((text.isEmpty && _imgs.isEmpty) || _busy) return;
    _ctrl.clear();
    final images = List<File>.from(_imgs);
    final wantsVideo = widget.allowImages && (images.isNotEmpty || text.contains('فيديو'));
    setState(() {
      _msgs.add(ChatMsg(true, text.isEmpty ? '(صور مرفقة: ${images.length})' : text));
      _imgs.clear();
      _busy = true;
    });
    _toBottom();
    if (wantsVideo) {
      if (images.isEmpty) {
        setState(() {
          _msgs.add(ChatMsg(false, 'تمام! ارفع صورة أو أكتر بزرار الصور اللي جنب خانة الكتابة، واكتب فكرة الفيديو، وأنا أكتب الوصف وأجرّب أولّد الفيديو.'));
          _busy = false;
        });
        return;
      }
      final r = await runVideoPipeline(images, text);
      if (!mounted) return;
      setState(() {
        _msgs.add(ChatMsg(false, 'وصف الفيديو:\n${r.description}'));
        _msgs.add(r.videoUrl != null
            ? ChatMsg(false, 'الفيديو جاهز.', url: r.videoUrl)
            : ChatMsg(false, 'توليد الفيديو نفسه مش متاح حالياً (المنصات المجانية مشغولة أو محتاجة مفتاح Hugging Face من الإعدادات). الوصف فوق جاهز تستخدمه في أي أداة فيديو.'));
        _busy = false;
      });
      _toBottom();
      return;
    }
    final reply = await askAI(_msgs.where((m) => m != _msgs.first).toList(), widget.system());
    if (!mounted) return;
    setState(() {
      _msgs.add(ChatMsg(false, reply));
      _busy = false;
    });
    final s = widget.progressSubject;
    if (s != null) Store.addPoint(s);
    _toBottom();
  }

  void _toBottom() {
    Future.delayed(const Duration(milliseconds: 150), () {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent + 200,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(children: [
      GoldHeader(title: widget.title, subtitle: widget.subtitle),
      Expanded(
        child: ListView(
          controller: _scroll,
          padding: const EdgeInsets.all(14),
          children: [
            for (final m in _msgs) _bubble(m),
            if (_busy)
              const Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: EdgeInsets.all(8),
                  child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: kGold)),
                ),
              ),
            if (widget.quick.isNotEmpty && _msgs.length <= 1)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final q in widget.quick)
                    ActionChip(
                      label: Text(q, style: const TextStyle(color: kGoldDark, fontWeight: FontWeight.w700)),
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: kGold),
                      onPressed: () => _send(q),
                    ),
                ]),
              ),
          ],
        ),
      ),
      Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        decoration: BoxDecoration(color: Colors.white, boxShadow: [
          BoxShadow(color: kGoldDark.withOpacity(0.12), blurRadius: 10, offset: const Offset(0, -3))
        ]),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (_imgs.isNotEmpty)
            SizedBox(
              height: 56,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final f in _imgs)
                  Container(
                    width: 56,
                    margin: const EdgeInsets.only(left: 6, bottom: 6),
                    child: ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.file(f, fit: BoxFit.cover)),
                  ),
              ]),
            ),
          Row(children: [
          if (widget.allowImages)
            IconButton(onPressed: _pickImages, icon: const Icon(Icons.add_photo_alternate, color: kGoldDark)),
          Expanded(
            child: TextField(
              controller: _ctrl,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              onSubmitted: _send,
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
            onTap: () => _send(_ctrl.text),
            child: Container(
              width: 46,
              height: 46,
              decoration: const BoxDecoration(shape: BoxShape.circle, gradient: kGoldGradient),
              child: const Icon(Icons.send_rounded, color: Colors.white, size: 22),
            ),
          ),
        ]),
        ]),
      ),
    ]);
  }

  Widget _bubble(ChatMsg m) {
    final user = m.user;
    return Align(
      alignment: user ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.82),
        decoration: BoxDecoration(
          gradient: user ? kGoldGradient : null,
          color: user ? null : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: user ? null : Border.all(color: kGold.withOpacity(0.5)),
          boxShadow: kShadow,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SelectableText(m.text, style: TextStyle(color: user ? Colors.white : kInk, fontSize: 15.5, height: 1.5)),
          if (m.url != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: GoldButton(label: 'افتح الفيديو', onTap: () => launchUrl(Uri.parse(m.url!), mode: LaunchMode.externalApplication)),
            ),
        ]),
      ),
    );
  }
}
