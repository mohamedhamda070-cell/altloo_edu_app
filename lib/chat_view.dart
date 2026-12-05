import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import 'slideshow.dart';
import 'video_studio.dart';
import 'gemini.dart';
import 'store.dart';
import 'theme.dart';
import 'voice.dart';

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
  final bool onceWelcome;
  @visibleForTesting
  final List<ChatMsg>? debugMsgs;
  @visibleForTesting
  final bool debugListening;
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
    this.onceWelcome = false,
    this.debugMsgs,
    this.debugListening = false,
  });
  @override
  State<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<ChatView> with AutomaticKeepAliveClientMixin {
  final List<ChatMsg> _msgs = [];
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  bool _busy = false;
  bool _listening = false;
  int _lastNonce = 0;
  final List<File> _imgs = [];

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    if (widget.debugMsgs != null) {
      _msgs.addAll(widget.debugMsgs!);
      _listening = widget.debugListening;
      return;
    }
    final show = widget.welcome.isNotEmpty && (!widget.onceWelcome || !Store.welcomeShown);
    if (show) {
      _msgs.add(ChatMsg(false, widget.welcome));
      if (widget.onceWelcome) Store.welcomeShown = true;
    }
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
      // فيديو طويل من الصور بيتعمل على الموبايل (لحد دقيقة أو أكتر) — من غير إنترنت.
      if (wantsPhotoVideo(text) && !wantsMotionClip(text)) {
        final secs = requestedSeconds(text);
        final made = await makePhotoVideo(images, text, secs);
        if (!mounted) return;
        setState(() {
          _msgs.add(made != null
              ? ChatMsg(false, 'الفيديو جاهز: ${made.title} — مدته حوالي $secs ثانية، وفيه موسيقى وانتقالات.',
                  localPath: made.path)
              : ChatMsg(false, 'مش قادر أطلع الفيديو دلوقتي، جرّب تاني بعد شوية.'));
          _busy = false;
        });
        _toBottom();
        return;
      }
      final r = await runVideoPipeline(images, text);
      if (!mounted) return;
      setState(() {
        _msgs.add(ChatMsg(false, 'وصف الفيديو:\n${r.description}'));
        _msgs.add(r.videoUrl != null
            ? ChatMsg(false, 'الفيديو جاهز.', url: r.videoUrl)
            : ChatMsg(false, 'مش قادر أطلع الفيديو دلوقتي، جرّب تاني بعد شوية. الوصف فوق جاهز.'));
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
    Voice.speak(reply);
    final s = widget.progressSubject;
    if (s != null) Store.addPoint(s);
    _toBottom();
  }

  Future<void> _mic() async {
    if (_listening) {
      await Voice.stopListening();
      setState(() => _listening = false);
      return;
    }
    await Voice.stop();
    setState(() => _listening = true);
    final ok = await Voice.startListening((t) {
      if (!mounted) return;
      setState(() => _listening = false);
      _send(t);
    });
    if (!ok && mounted) {
      setState(() => _listening = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('الميكروفون مش متاح، اتأكد من الإذن وجرّب تاني.')));
    }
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
          IconButton(
            onPressed: _mic,
            icon: Icon(_listening ? Icons.stop_circle : Icons.mic, color: _listening ? Colors.red : kGoldDark),
          ),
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
          if (m.localPath != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: LocalVideo(path: m.localPath!),
            ),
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


/// مشغّل فيديو صغير جوه الشات للفيديو اللي اتعمل على الموبايل.
class LocalVideo extends StatefulWidget {
  final String path;
  const LocalVideo({super.key, required this.path});
  @override
  State<LocalVideo> createState() => _LocalVideoState();
}

class _LocalVideoState extends State<LocalVideo> {
  VideoPlayerController? _c;
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final c = VideoPlayerController.file(File(widget.path));
      await c.initialize();
      await c.setLooping(true);
      if (!mounted) {
        c.dispose();
        return;
      }
      setState(() {
        _c = c;
        _ready = true;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return const Text('الفيديو اتعمل بس مش قادر أشغّله هنا.', style: TextStyle(color: kInk, fontSize: 14));
    }
    if (!_ready) {
      return const SizedBox(
        height: 40,
        child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: kGoldDark))),
      );
    }
    final c = _c!;
    return GestureDetector(
      onTap: () {
        setState(() {
          if (c.value.isPlaying) {
            c.pause();
          } else {
            c.play();
          }
        });
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(alignment: Alignment.center, children: [
          AspectRatio(aspectRatio: c.value.aspectRatio == 0 ? 1 : c.value.aspectRatio, child: VideoPlayer(c)),
          if (!c.value.isPlaying)
            Container(
              decoration: const BoxDecoration(color: Colors.black38, shape: BoxShape.circle),
              padding: const EdgeInsets.all(10),
              child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 30),
            ),
        ]),
      ),
    );
  }
}
