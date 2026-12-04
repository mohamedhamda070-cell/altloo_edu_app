import 'dart:io';

import 'package:flutter/services.dart';

import 'gemini.dart';

const _channel = MethodChannel('altloo/slideshow');

/// الطالب بيطلب فيديو طويل من الصور (دقيقة أو أكتر)؟
bool wantsPhotoVideo(String text) {
  const keys = [
    'دقيقة',
    'دقيقه',
    'دقايق',
    'دقائق',
    'طويل',
    'شرائح',
    'سلايد',
    'عرض صور',
    'فيديو من الصور',
  ];
  return keys.any(text.contains);
}

/// الطالب بيطلب تحريك صورة بموديل الذكاء الاصطناعي؟
bool wantsMotionClip(String text) {
  const keys = ['حرّك', 'حرك', 'اتحرك', 'تحريك', 'أنيميشن', 'انيميشن', 'حركة'];
  return keys.any(text.contains);
}

/// مدة الفيديو المطلوبة بالثواني (افتراضي دقيقة).
int requestedSeconds(String text) {
  final m = RegExp(r'(\d+)\s*(ثانية|ثواني|ثانيه|ث|sec)').firstMatch(text);
  if (m != null) {
    final n = int.tryParse(m.group(1)!) ?? 0;
    if (n >= 5) return n.clamp(5, 90);
  }
  if (text.contains('نص دقيقة') || text.contains('نصف دقيقة')) return 30;
  return 60;
}

/// بيبني فيديو من صور الطالب على الموبايل نفسه: عنوان + حركة + انتقالات + موسيقى.
/// من غير إنترنت ومن غير أي API.
Future<({String path, String title, String subtitle})?> makePhotoVideo(
    List<File> images, String idea, int seconds) async {
  if (images.isEmpty) return null;
  var title = idea.trim();
  var subtitle = '';
  try {
    final s = await askAI([
      ChatMsg(true,
          'فكرة الفيديو: ${idea.trim().isEmpty ? 'من غير فكرة محددة' : idea.trim()}. عدد الصور: ${images.length}.')
    ],
        'اكتب عنوان قصير للفيديو (٥ كلمات أو أقل) في سطر، وبعده سطر تاني فيه جملة قصيرة للوصف. '
        'بالعربي المصري، من غير رموز ولا ترقيم ولا علامات اقتباس ولا إيموجي.');
    final lines = s.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    if (lines.isNotEmpty) title = lines.first;
    if (lines.length > 1) subtitle = lines[1];
  } catch (_) {}
  final path = await _channel.invokeMethod<String>('make', {
    'images': images.map((f) => f.path).toList(),
    'title': title,
    'subtitle': subtitle,
    'seconds': seconds,
    'size': 720,
  });
  if (path == null) return null;
  return (path: path, title: title, subtitle: subtitle);
}
