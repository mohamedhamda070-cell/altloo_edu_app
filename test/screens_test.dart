import 'dart:io';
import 'dart:typed_data';

import 'package:altloo_edu/chat_view.dart';
import 'package:altloo_edu/gemini.dart';
import 'package:altloo_edu/login.dart';
import 'package:altloo_edu/main.dart';
import 'package:altloo_edu/store.dart';
import 'package:altloo_edu/admin.dart';
import 'package:altloo_edu/support.dart';
import 'package:altloo_edu/theme.dart';
import 'package:altloo_edu/update.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    final b = File(f).readAsBytesSync();
    l.addFont(Future.value(ByteData.view(Uint8List.fromList(b).buffer)));
  }
  await l.load();
}

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme().copyWith(
        textTheme: buildTheme().textTheme.apply(fontFamily: 'NA').apply(fontFamilyFallback: const ['NL', 'NS', 'NS2']),
        primaryTextTheme: buildTheme().primaryTextTheme.apply(fontFamily: 'NA').apply(fontFamilyFallback: const ['NL', 'NS', 'NS2']),
      ),
      locale: const Locale('ar', 'EG'),
      supportedLocales: const [Locale('ar', 'EG'), Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (c, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
      home: home,
    );

void main() {
  setUpAll(() async {
    const d = '/usr/share/fonts/truetype/noto/';
    await _font('NA', ['${d}NotoSansArabic-Regular.ttf', '${d}NotoSansArabic-Medium.ttf', '${d}NotoSansArabic-Bold.ttf', '${d}NotoSansArabic-Black.ttf']);
    await _font('MaterialIcons', ['/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
    await _font('NL', ['${d}NotoSans-Regular.ttf', '${d}NotoSans-Bold.ttf']);
    await _font('NS', ['${d}NotoSansSymbols-Regular.ttf']);
    await _font('NS2', ['${d}NotoSansSymbols2-Regular.ttf']);
    SharedPreferences.setMockInitialValues({});
    await Store.init();
    Store.gEmail = 'student@gmail.com';
  });

  Future<void> shot(WidgetTester t, Widget w, String name) async {
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.625;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(w));
    await t.pump(const Duration(milliseconds: 300));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
  }

  testWidgets('login', (t) async => shot(t, LoginScreen(onDone: () {}), '01_login'));
  testWidgets('home', (t) async => shot(t, const Shell(), '02_home'));

  Future<void> tab(WidgetTester t, String label, String name) async {
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.625;
    addTearDown(t.view.reset);
    Store.welcomeShown = false;
    await t.pumpWidget(_app(const Shell()));
    await t.pump(const Duration(milliseconds: 200));
    await t.tap(find.text(label).last);
    await t.pump(const Duration(milliseconds: 900));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
  }

  testWidgets('tutor', (t) async => tab(t, 'المدرّس', '03_tutor'));
  testWidgets('assistant', (t) async => tab(t, 'المساعد الذكي', '04_assistant'));
  testWidgets('settings', (t) async => tab(t, 'الإعدادات', '08_settings'));

  testWidgets('voice', (t) async => shot(
      t,
      Scaffold(
        body: ChatView(
          title: 'المساعد الذكي',
          subtitle: 'مساعد المنصة اللي بيساعد الطالب',
          hint: 'اكتب للمساعد الذكي...',
          welcome: '',
          system: () => '',
          allowImages: true,
          debugListening: true,
          debugMsgs: [
            ChatMsg(false, 'أهلاً بكم في منصة التلو للذكاء الاصطناعي، أنا هنا علشان أساعدك.'),
            ChatMsg(true, 'ممكن تشرحلي قانون نيوتن الثاني؟'),
            ChatMsg(false, 'طبعاً! قانون نيوتن الثاني: القوة = الكتلة × العجلة. يعني كل ما زادت القوة زادت العجلة.'),
          ],
        ),
      ),
      '05_voice'));

  testWidgets('support', (t) async => shot(
      t,
      const Scaffold(
        body: SupportPage(demo: [
          [true, 'السلام عليكم، عندي مشكلة في الاشتراك'],
          [false, 'وعليكم السلام، أهلاً بيك. ابعتلي التفاصيل وهساعدك.'],
        ]),
      ),
      '06_support'));

  testWidgets('admin', (t) async {
    t.view.physicalSize = const Size(1080, 4700);
    t.view.devicePixelRatio = 2.625;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(AdminPage(demo: {
      'role': 'owner',
      'total': 128,
      'blocked': 2,
      'coins': 3400,
      'users': [
        {'id': 'a', 'code': 'K7M2QX', 'name': 'أحمد علي', 'email': 'ahmed@gmail.com', 'created_at': '2026-12-05T01:10:00', 'invited_by': null, 'invited_count': 3, 'msgs': 2, 'coins': 150, 'blocked': false, 'archived': false, 'role': 'student'},
        {'id': 'b', 'code': 'P4T9ZN', 'name': 'سارة محمود', 'email': 'sara@gmail.com', 'created_at': '2026-12-04T19:30:00', 'invited_by': 'K7M2QX', 'invited_count': 0, 'msgs': 0, 'coins': 0, 'blocked': false, 'archived': false, 'role': 'student'},
        {'id': 'c', 'code': 'W3H8RB', 'name': 'يوسف حسن', 'email': 'yousef@gmail.com', 'created_at': '2026-12-04T11:05:00', 'invited_by': 'K7M2QX', 'invited_count': 1, 'msgs': 1, 'coins': 0, 'blocked': false, 'archived': false, 'role': 'mod'},
      ],
      'content': [
        {'id': 1, 'kind': 'subject', 'subject': null, 'title': 'الحاسب الآلي', 'body': ''},
      ],
      'flags': {'subscription': '1', 'coins': '0', 'invites': '0'},
      'assistant': '',
    })));
    await t.pump(const Duration(milliseconds: 300));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/07_admin.png'));
  });

  testWidgets('admin chat', (t) async => shot(
      t,
      adminChatPreview({'code': 'K7M2QX'}, [
        [false, 'السلام عليكم، عندي مشكلة في الاشتراك'],
        [true, 'وعليكم السلام، أهلاً بيك. ابعتلي التفاصيل وهساعدك.'],
      ]),
      '07b_admin_chat'));

  testWidgets('owner settings', (t) async => shot(t, const Scaffold(body: SettingsPage(debugOwner: true)), '08b_settings_owner'));

  testWidgets('update', (t) async => shot(t, const UpdateScreen(), '09_update'));
}
