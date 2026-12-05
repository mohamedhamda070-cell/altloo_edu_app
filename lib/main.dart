import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'chat_view.dart';
import 'dhikr.dart';
import 'gemini.dart';
import 'store.dart';
import 'theme.dart';
import 'voice.dart';
import 'invite.dart';
import 'invite_gate.dart';
import 'support.dart';
import 'update.dart';
import 'login.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Store.init();
  runApp(const EduApp());
  Dhikr.init();
}

class EduApp extends StatelessWidget {
  const EduApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'منصة التلو للذكاء الاصطناعي',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: const Locale('ar', 'EG'),
      supportedLocales: const [Locale('ar', 'EG'), Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (c, child) => Directionality(textDirection: TextDirection.rtl, child: UpdateGate(child: child!)),
      home: const Shell(),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;
  String? _tutorPrompt;
  String? _tutorSubject;
  int _tick = 0;

  void _openTutor(String subject, String prompt) {
    setState(() {
      _tutorSubject = subject;
      _tutorPrompt = prompt;
      _tick++;
      _tab = 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    // نظام الدعوات: شاشة واحدة هادية لحد ما العدد المطلوب يوصل.
    if (kInviteGate && invitesEnabled && !isUnlocked) {
      return InviteGate(onUnlocked: () => setState(() {}));
    }
    if (kGoogleLogin && Store.gEmail.isEmpty && !Store.loginSkipped) {
      return LoginScreen(onDone: () => setState(() {}));
    }
    final pages = <Widget>[
      HomePage(onSubject: (s) => _openTutor(s, 'عايز أذاكر $s'), onTutor: () => setState(() => _tab = 1), onDhikr: () => setState(() => _tab = 5)),
      ChatView(
        title: 'المدرّس الذكي',
        subtitle: 'اسأل أي سؤال في أي مادة',
        hint: 'اكتب سؤالك هنا...',
        welcome: 'أهلاً! أنا المدرّس الذكي. اسألني في أي مادة وأنا أشرحلك خطوة بخطوة.',
        system: () => tutorSystem(Store.stage, _tutorSubject),
        progressSubject: _tutorSubject ?? kSubjects[0],
        quick: const ['اشرحلي درس من الأول', 'لخصلي الفصل', 'اديني تمارين وصحّحلي'],
        pendingPrompt: _tutorPrompt,
        pendingNonce: _tick,
      ),
      const ProgressPage(),
      ChatView(
        title: 'المساعد الذكي',
        subtitle: 'مساعد المنصة اللي بيساعد الطالب',
        hint: 'اكتب للمساعد الذكي...',
        welcome: 'أهلاً بكم في منصة التلو للذكاء الاصطناعي، أنا هنا علشان أساعدك.',
        onceWelcome: true,
        system: () => assistantSystem,
        quick: const ['ذاكرلي الدرس', 'نظّم يومي', 'لخصلي البحث', 'اعملي فيديو من صوري'],
        allowImages: true,
      ),
      const SupportPage(),
      const SettingsPage(),
    ];
    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(color: Colors.white, boxShadow: [
          BoxShadow(color: kGoldDark.withOpacity(0.18), blurRadius: 12, offset: const Offset(0, -3))
        ]),
        child: NavigationBar(
          backgroundColor: Colors.white,
          indicatorColor: kSoft,
          selectedIndex: _tab,
          onDestinationSelected: (i) {
            setState(() => _tab = i);
          },
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home, color: kGoldDark), label: 'الرئيسية'),
            NavigationDestination(icon: Icon(Icons.school_outlined), selectedIcon: Icon(Icons.school, color: kGoldDark), label: 'المدرّس'),
            NavigationDestination(icon: Icon(Icons.bar_chart_outlined), selectedIcon: Icon(Icons.bar_chart, color: kGoldDark), label: 'التقدّم'),
            NavigationDestination(icon: Icon(Icons.auto_awesome_outlined), selectedIcon: Icon(Icons.auto_awesome, color: kGoldDark), label: 'المساعد الذكي'),
            NavigationDestination(icon: Icon(Icons.support_agent_outlined), selectedIcon: Icon(Icons.support_agent, color: kGoldDark), label: 'خدمة الطلاب'),
            NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings, color: kGoldDark), label: 'الإعدادات'),
          ],
        ),
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  final void Function(String) onSubject;
  final VoidCallback onTutor;
  final VoidCallback onDhikr;
  const HomePage({super.key, required this.onSubject, required this.onTutor, required this.onDhikr});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  @override
  Widget build(BuildContext context) {
    return ListView(padding: EdgeInsets.zero, children: [
      GoldHeader(
        title: 'عايز تذاكر إيه النهارده؟',
        subtitle: 'منصة التلو للذكاء الاصطناعي',
        top: const Padding(
          padding: EdgeInsets.only(bottom: 6),
          child: Text('أهلاً بيك', style: TextStyle(color: Colors.white, fontSize: 15)),
        ),
      ),
      Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('المرحلة', style: TextStyle(fontWeight: FontWeight.w800, color: kInk, fontSize: 16)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (final s in kStages)
              ChoiceChip(
                label: Text(s, style: TextStyle(fontWeight: FontWeight.w700, color: Store.stage == s ? Colors.white : kGoldDark)),
                selected: Store.stage == s,
                selectedColor: kGold,
                backgroundColor: Colors.white,
                side: const BorderSide(color: kGold),
                showCheckmark: false,
                onSelected: (_) => setState(() => Store.stage = s),
              ),
          ]),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 2.1,
            children: [
              for (final s in kSubjects)
                InkWell(
                  onTap: () => widget.onSubject(s),
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: kGold, width: 1.5),
                      boxShadow: kShadow,
                    ),
                    child: Text(s, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: kGoldDark)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          GoldCard(
            onTap: widget.onTutor,
            child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('اسأل المدرّس الذكي', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: kInk)),
              SizedBox(height: 4),
              Text('أي سؤال، وهتاخد الإجابة والبحث والمراجعة', style: TextStyle(color: Colors.black54)),
            ]),
          ),
          GoldCard(
            onTap: widget.onDhikr,
            child: Row(children: [
              const Icon(Icons.notifications_active, color: kGold),
              const SizedBox(width: 10),
              const Expanded(
                child: Text('تذكير الذكر · كل ٣٠ دقيقة', style: TextStyle(fontWeight: FontWeight.w800, color: kInk, fontSize: 16)),
              ),
              Switch(
                value: Store.dhikrOn,
                onChanged: (v) => setState(() {
                  Store.dhikrOn = v;
                  Dhikr.apply();
                }),
              ),
            ]),
          ),
        ]),
      ),
    ]);
  }
}

class ProgressPage extends StatefulWidget {
  const ProgressPage({super.key});
  @override
  State<ProgressPage> createState() => _ProgressPageState();
}

class _ProgressPageState extends State<ProgressPage> {
  @override
  Widget build(BuildContext context) {
    // الصفحة بتتبني تاني كل ما التاب يتفتح عن طريق Key جديد في الشِل؛ هنا نحدّث بسحب لتحت.
    final total = Store.totalPoints;
    final maxPts = kSubjects.map(Store.points).fold<int>(10, (a, b) => b > a ? b : a);
    return RefreshIndicator(
      onRefresh: () async => setState(() {}),
      child: ListView(padding: EdgeInsets.zero, children: [
        const GoldHeader(title: 'تقدّمي', subtitle: 'كل سؤال بتسأله بيزوّد نقطة في المادة'),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            GoldCard(
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${Store.streak} أيام متواصلة', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: kGoldDark)),
                    const SizedBox(height: 4),
                    Text('$total نقطة', style: const TextStyle(color: Colors.black54)),
                  ]),
                ),
                const Icon(Icons.local_fire_department, size: 44, color: kGold),
              ]),
            ),
            for (final s in kSubjects)
              GoldCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(s, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: kInk))),
                    Text('${Store.points(s)}', style: const TextStyle(color: kGoldDark, fontWeight: FontWeight.w800)),
                  ]),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: Store.points(s) / maxPts,
                      minHeight: 10,
                      color: kGold,
                      backgroundColor: kSoft,
                    ),
                  ),
                ]),
              ),
            const SizedBox(height: 6),
            const Text('اسحب لتحت لتحديث الأرقام', style: TextStyle(color: Colors.black45, fontSize: 12)),
          ]),
        ),
      ]),
    );
  }
}

class SettingsPage extends StatefulWidget {
  @visibleForTesting
  final bool debugOwner;
  const SettingsPage({super.key, this.debugOwner = false});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _admin = false; // لوحة مفاتيح المزوّدين (احتياطي): ضغطة مطوّلة على عنوان الإعدادات
  late bool _owner = widget.debugOwner; // المالك بالإيميل (جوجل)
  final _ctrls = {for (final p in kProviders) p.id: TextEditingController(text: Store.keyOf(p.id))};
  @override
  void initState() {
    super.initState();
    if (Store.gEmail.isNotEmpty) {
      isOwnerNow().then((v) {
        if (mounted && v) setState(() => _owner = true);
      });
    }
  }

  Future<void> _ownerEntry() async {
    if (Store.adminKey.isNotEmpty) {
      setState(() => _admin = !_admin);
      return;
    }
    final c = TextEditingController();
    final key = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('مفتاح المالك'),
          content: TextField(controller: c, obscureText: true, autofocus: true),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            TextButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('دخول')),
          ],
        ),
      ),
    );
    if (key == null || key.trim().isEmpty) return;
    if (await verifyAdminKey(key)) {
      Store.adminKey = key.trim();
      if (mounted) setState(() => _admin = true);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('المفتاح مش صح')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: EdgeInsets.zero, children: [
      GestureDetector(
        onLongPress: _ownerEntry,
        child: const GoldHeader(title: 'الإعدادات', subtitle: 'تذكير الذكر الصوتي'),
      ),
      Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          GoldCard(
            child: Row(children: [
              const Expanded(
                child: Text('تشغيل التذكير', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: kInk)),
              ),
              Switch(
                value: Store.dhikrOn,
                onChanged: (v) => setState(() {
                  Store.dhikrOn = v;
                  Dhikr.apply();
                }),
              ),
            ]),
          ),
          GoldCard(
            child: Row(children: [
              const Expanded(
                child: Text('الرد الصوتي', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: kInk)),
              ),
              Switch(
                value: Store.voiceOn,
                onChanged: (v) => setState(() {
                  Store.voiceOn = v;
                  if (!v) Voice.stop();
                }),
              ),
            ]),
          ),
          if (_owner || (_admin && Store.adminKey.isNotEmpty))
            GoldCard(
              child: GoldButton(
                label: 'لوحة المالك',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdminPage())),
              ),
            ),
          GoldCard(
            child: Row(children: [
              const Expanded(
                child: Text('الكوينز والاشتراك الشهري', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: kInk)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(color: kSoft, borderRadius: BorderRadius.circular(12)),
                child: const Text('قريباً', style: TextStyle(color: kGoldDark, fontWeight: FontWeight.w800)),
              ),
            ]),
          ),
          GoldCard(
            child: Row(children: [
              const Expanded(
                child: Text('دعوة الأصدقاء', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: kInk)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(color: kSoft, borderRadius: BorderRadius.circular(12)),
                child: const Text('قريباً', style: TextStyle(color: kGoldDark, fontWeight: FontWeight.w800)),
              ),
            ]),
          ),
          GoldCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('كل ٣٠ دقيقة أثناء استخدام التطبيق', style: TextStyle(fontWeight: FontWeight.w800, color: kInk)),
              const SizedBox(height: 4),
              const Text('بيشتغل الصوت وبيظهر إشعار طول ما التطبيق مفتوح.', style: TextStyle(color: Colors.black54)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: GoldButton(label: 'سماع الذكر', onTap: Dhikr.playSound)),
                const SizedBox(width: 10),
                Expanded(child: GoldButton(label: 'إيقاف الصوت', onTap: Dhikr.stopSound)),
              ]),
            ]),
          ),
          if (_admin)
          GoldCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('مزوّدين الذكاء الاصطناعي (مجاني)', style: TextStyle(fontWeight: FontWeight.w800, color: kInk)),
              const SizedBox(height: 4),
              Text(
                  hasKey
                      ? 'لو مزوّد وقف أو خلصت حصته بيتحوّل للتالي تلقائي (الترتيب من فوق لتحت).'
                      : 'مفيش مفتاح: الشات الذكي مش هيشتغل لحد ما تضيف مفتاح.',
                  style: const TextStyle(color: Colors.black54)),
              for (final p in kProviders) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _ctrls[p.id],
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: '${p.name}${keyFor(p.id).isNotEmpty ? ' (متوصل)' : ''}',
                    filled: true,
                    fillColor: kSoft,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              GoldButton(
                label: 'حفظ المفاتيح',
                onTap: () {
                  for (final p in kProviders) {
                    Store.setKey(p.id, _ctrls[p.id]!.text);
                  }
                  setState(() {});
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اتحفظ')));
                },
              ),
            ]),
          ),
        ]),
      ),
    ]);
  }
}
