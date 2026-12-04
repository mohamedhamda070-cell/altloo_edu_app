import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'gemini.dart';

/// مصدر توليد فيديو من صورة: Gradio Space مجاني على Hugging Face.
/// لإضافة مصدر جديد ضيف سطر في kVideoSources.
class VideoSource {
  final String name;
  final String host; // https://owner-space.hf.space
  final String endpoint;
  final List<dynamic> Function(Map<String, dynamic> image, String prompt) buildData;
  const VideoSource(this.name, this.host, this.endpoint, this.buildData);
}

Map<String, dynamic> _file(String path) => {
      'path': path,
      'meta': {'_type': 'gradio.FileData'}
    };

final kVideoSources = <VideoSource>[
  VideoSource('LTX Video', 'https://lightricks-ltx-video-distilled.hf.space', 'image_to_video',
      (img, p) => [p, 'worst quality, blurry, jittery', img, null, 512, 512, 'image-to-video', 5, 9, 42, true, 1, true]),
  VideoSource('Wan 2.1 Fast', 'https://multimodalart-wan2-1-fast.hf.space', 'generate_video',
      (img, p) => [img, p, 512, 512, 'blurry, low quality, watermark', 3.4, 1, 4, 42, true]),
];

String _hfToken() => keyFor('huggingface');

Future<String?> _runSource(VideoSource s, File image, String prompt) async {
  final base = '${s.host}/gradio_api';
  final headers = <String, String>{if (_hfToken().isNotEmpty) 'Authorization': 'Bearer ${_hfToken()}'};
  final up = http.MultipartRequest('POST', Uri.parse('$base/upload'))
    ..headers.addAll(headers)
    ..files.add(await http.MultipartFile.fromPath('files', image.path));
  final upRes = await http.Response.fromStream(await up.send().timeout(const Duration(seconds: 60)));
  if (upRes.statusCode != 200) return null;
  final path = (jsonDecode(upRes.body) as List).first as String;
  final call = await http
      .post(Uri.parse('$base/call/${s.endpoint}'),
          headers: {...headers, 'Content-Type': 'application/json'},
          body: jsonEncode({'data': s.buildData(_file(path), prompt)}))
      .timeout(const Duration(seconds: 30));
  if (call.statusCode != 200) return null;
  final id = jsonDecode(call.body)['event_id'];
  final req = http.Request('GET', Uri.parse('$base/call/${s.endpoint}/$id'))..headers.addAll(headers);
  final resp = await http.Client().send(req).timeout(const Duration(seconds: 240));
  final text = await resp.stream.bytesToString().timeout(const Duration(seconds: 240));
  String? event;
  for (final line in text.split('\n')) {
    if (line.startsWith('event:')) {
      event = line.substring(6).trim();
      continue;
    }
    if (line.startsWith('data:') && event == 'complete') {
      try {
        return _videoUrl(jsonDecode(line.substring(5).trim()), s);
      } catch (_) {
        return null;
      }
    }
  }
  return null;
}

/// المخرجات بترجع بأشكال مختلفة: رابط مباشر، أو كائن فيه video، أو مسار ملف على الـSpace.
String? _videoUrl(dynamic data, VideoSource s) {
  if (data is! List) return null;
  for (final item in data) {
    if (item is! Map) continue;
    final direct = item['url'];
    if (direct is String && direct.isNotEmpty) return direct;
    final vid = item['video'];
    if (vid is Map) {
      final u = vid['url'];
      if (u is String && u.isNotEmpty) return u;
      final vp = vid['path'];
      if (vp is String && vp.isNotEmpty) return '${s.host}/gradio_api/file=$vp';
    }
    final p = item['path'];
    if (p is String && p.isNotEmpty) return '${s.host}/gradio_api/file=$p';
  }
  return null;
}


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
    for (final s in kVideoSources) {
      try {
        url = await _runSource(s, images.first, prompt);
      } catch (_) {}
      if (url != null) break;
    }
  }
  return (description: desc, videoUrl: url);
}
