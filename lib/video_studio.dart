import 'dart:io';
import 'gemini.dart';

/// استوديو الفيديو جوه المساعد: 1) وصف بالموديل النصي 2) توليد بالترتيب من kVideoSources.
/// بيرجّع الوصف دايماً، ورابط الفيديو لو نجح مصدر.
Future<({String description, String? videoUrl})> runVideoPipeline(List<File> images, String idea) async {
  final desc = await askAI([
    ChatMsg(true, 'فكرة الفيديو: ${idea.trim().isEmpty ? 'من غير فكرة محددة' : idea.trim()}. عدد الصور: ${images.length}.')
  ],
      'أنت خبير كتابة أوصاف فيديو لموديلات توليد الفيديو. اكتب «وصف الفيديو» كـ prompt مفصل بالإنجليزي (مشهد، حركة الكاميرا، الإضاءة، الأسلوب، المدة ٢ إلى ٥ ثواني) في فقرة واحدة، '
      'وبعدها سطر بالعربي المصري يلخّص الفكرة للطالب. من غير رموز markdown.');
  String? url;
  if (images.isNotEmpty) {
    final prompt = desc.split('\n').first;
    url = await aiVideo(images.first, prompt);
  }
  return (description: desc, videoUrl: url);
}
