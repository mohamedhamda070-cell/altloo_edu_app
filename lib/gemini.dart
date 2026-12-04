import 'dart:convert';
import 'package:http/http.dart' as http;
import 'store.dart';

/// مفاتيح مدمجة وقت البناء: AI_KEYS بصيغة id=key مفصولة بفاصلة، مثال: groq=xxx,mistral=yyy
const _bAll = String.fromEnvironment('AI_KEYS');
const _bGemini = String.fromEnvironment('GEMINI_KEY');

Map<String, String> _builtIn() {
  final m = <String, String>{};
  for (final part in _bAll.split(',')) {
    final i = part.indexOf('=');
    if (i > 0) m[part.substring(0, i).trim()] = part.substring(i + 1).trim();
  }
  if (_bGemini.isNotEmpty) m['gemini'] = _bGemini;
  return m;
}

final Map<String, String> _builtKeys = _builtIn();

class ChatMsg {
  final bool user;
  final String text;
  final String? url;
  final String? localPath; // فيديو اتعمل على الموبايل
  ChatMsg(this.user, this.text, {this.url, this.localPath});
}

/// مزوّد ذكاء اصطناعي: لإضافة واحد جديد ضيف سطر في kProviders بس.
class Provider {
  final String id;
  final String name;
  final String url; // OpenAI-compatible chat/completions (أو gemini)
  final List<String> models;
  final String how; // إزاي نجيب المفتاح مجاناً
  final bool keyless; // شغّال من غير مفتاح
  const Provider(this.id, this.name, this.url, this.models, this.how, {this.keyless = false});
}

/// الترتيب هنا هو ترتيب الـ fallback. أي مزوّد مفتاحه فاضي بيتخطّى.
const kProviders = <Provider>[
  Provider('gemini', 'Gemini', 'gemini', ['gemini-flash-latest', 'gemini-3.5-flash-lite'], 'aistudio.google.com/apikey'),
  Provider('groq', 'Groq', 'https://api.groq.com/openai/v1/chat/completions',
      ['llama-3.3-70b-versatile', 'llama-3.1-8b-instant'], 'console.groq.com/keys'),
  Provider('cerebras', 'Cerebras', 'https://api.cerebras.ai/v1/chat/completions',
      ['llama-3.3-70b', 'llama3.1-8b'], 'cloud.cerebras.ai'),
  Provider('openrouter', 'OpenRouter', 'https://openrouter.ai/api/v1/chat/completions',
      ['openrouter/free', 'meta-llama/llama-3.3-70b-instruct:free'], 'openrouter.ai/keys'),
  Provider('perplexity', 'Perplexity', 'https://api.perplexity.ai/chat/completions',
      ['sonar'], 'perplexity.ai/settings/api (مدفوع — محتاج بطاقة)'),
  Provider('mistral', 'Mistral', 'https://api.mistral.ai/v1/chat/completions',
      ['mistral-small-latest', 'open-mistral-nemo'], 'console.mistral.ai (Experiment plan)'),
  Provider('sambanova', 'SambaNova', 'https://api.sambanova.ai/v1/chat/completions',
      ['Meta-Llama-3.3-70B-Instruct', 'Meta-Llama-3.1-8B-Instruct'], 'cloud.sambanova.ai/apis'),
  Provider('github', 'GitHub Models', 'https://models.github.ai/inference/chat/completions',
      ['openai/gpt-4.1-mini', 'meta/Llama-3.3-70B-Instruct'], 'github.com/settings/tokens (models:read)'),
  Provider('nvidia', 'NVIDIA NIM', 'https://integrate.api.nvidia.com/v1/chat/completions',
      ['meta/llama-3.3-70b-instruct', 'meta/llama-3.1-8b-instruct'], 'build.nvidia.com'),
  Provider('huggingface', 'Hugging Face', 'https://router.huggingface.co/v1/chat/completions',
      ['meta-llama/Llama-3.3-70B-Instruct', 'Qwen/Qwen2.5-72B-Instruct'], 'huggingface.co/settings/tokens'),
  Provider('cloudflare', 'Cloudflare Workers AI (ACCOUNT_ID:TOKEN)', 'cloudflare',
      ['@cf/meta/llama-3.3-70b-instruct-fp8-fast', '@cf/meta/llama-3.1-8b-instruct'], 'dash.cloudflare.com > AI > Workers AI'),
  Provider('zai', 'Z.ai (GLM)', 'https://api.z.ai/api/paas/v4/chat/completions',
      ['glm-4.5-flash'], 'z.ai/manage-apikey/apikey-list'),
  Provider('siliconflow', 'SiliconFlow', 'https://api.siliconflow.com/v1/chat/completions',
      ['Qwen/Qwen2.5-7B-Instruct', 'THUDM/glm-4-9b-chat'], 'cloud.siliconflow.com/account/ak'),
  Provider('cohere', 'Cohere', 'https://api.cohere.ai/compatibility/v1/chat/completions',
      ['command-r7b-12-2024', 'command-a-03-2025'], 'dashboard.cohere.com/api-keys (Trial)'),
  Provider('together', 'Together', 'https://api.together.xyz/v1/chat/completions',
      ['meta-llama/Llama-3.3-70B-Instruct-Turbo-Free'], 'api.together.ai'),
  // من غير مفتاح (احتياطي أخير)
  Provider('pollinations', 'Pollinations', 'https://text.pollinations.ai/openai', ['openai', 'mistral'],
      'من غير مفتاح', keyless: true),
];

String keyFor(String id) {
  if (kProviders.any((p) => p.id == id && p.keyless)) return Store.keyOf(id).isNotEmpty ? Store.keyOf(id) : 'none';
  final u = Store.keyOf(id);
  return u.isNotEmpty ? u : (_builtKeys[id] ?? '');
}

bool get hasKey => kProviders.any((p) => !p.keyless && keyFor(p.id).isNotEmpty);
bool get canAsk => kProviders.any((p) => keyFor(p.id).isNotEmpty);

String _clean(String s) =>
    s.replaceAll('**', '').replaceAll(RegExp(r'^\s*[*#]+\s', multiLine: true), '- ').trim();

List<ChatMsg> _trim(List<ChatMsg> h) => h.length > 16 ? h.sublist(h.length - 16) : h;

Future<String?> _gemini(Provider p, List<ChatMsg> h, String system, String key) async {
  for (final model in p.models) {
    final r = await http
        .post(
          Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent'),
          headers: {'Content-Type': 'application/json', 'x-goog-api-key': key},
          body: jsonEncode({
            'systemInstruction': {
              'parts': [
                {'text': system}
              ]
            },
            'contents': [
              for (final m in _trim(h))
                {
                  'role': m.user ? 'user' : 'model',
                  'parts': [
                    {'text': m.text}
                  ]
                }
            ],
          }),
        )
        .timeout(const Duration(seconds: 40));
    if (r.statusCode == 200) {
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      final t = j['candidates']?[0]?['content']?['parts']?[0]?['text'];
      if (t is String && t.isNotEmpty) return t;
    }
  }
  return null;
}

Future<String?> _openAi(String url, String key, List<String> models, List<ChatMsg> h, String system) async {
  for (final model in models) {
    try {
      final r = await http
          .post(
            Uri.parse(url),
            headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $key'},
            body: jsonEncode({
              'model': model,
              'messages': [
                {'role': 'system', 'content': system},
                for (final m in _trim(h)) {'role': m.user ? 'user' : 'assistant', 'content': m.text},
              ],
            }),
          )
          .timeout(const Duration(seconds: 40));
      if (r.statusCode == 200) {
        final j = jsonDecode(utf8.decode(r.bodyBytes));
        final t = j['choices']?[0]?['message']?['content'];
        if (t is String && t.isNotEmpty) return t;
      } else if (r.statusCode == 401 || r.statusCode == 403 || r.statusCode == 429) {
        return null; // مفتاح غلط أو حد الاستخدام: كمّل على المزوّد اللي بعده
      }
    } catch (_) {}
  }
  return null;
}

Future<String?> _call(Provider p, List<ChatMsg> h, String system, String key) {
  if (p.url == 'gemini') return _gemini(p, h, system, key);
  if (p.url == 'cloudflare') {
    final i = key.indexOf(':');
    if (i < 1) return Future.value(null);
    return _openAi('https://api.cloudflare.com/client/v4/accounts/${key.substring(0, i)}/ai/v1/chat/completions',
        key.substring(i + 1), p.models, h, system);
  }
  return _openAi(p.url, key, p.models, h, system);
}

/// بيجرّب المزوّدين بالترتيب وبيتحوّل تلقائي لو حصل خطأ أو انتهت الحصة.
Future<String> askAI(List<ChatMsg> history, String system) async {
  if (!canAsk) {
    return 'مش قادر أرد دلوقتي، جرّب تاني بعد شوية.';
  }
  for (final p in kProviders) {
    final key = keyFor(p.id);
    if (key.isEmpty) continue;
    try {
      final t = await _call(p, history, system, key);
      if (t != null && t.trim().isNotEmpty) return _clean(t);
    } catch (_) {}
  }
  return 'مش قادر أرد دلوقتي، جرّب تاني بعد شوية.';
}

String tutorSystem(String stage, String? subject) =>
    'أنت «المدرّس الذكي» في تطبيق «منصة التلو للذكاء الاصطناعي» لطلاب مصريين. '
    'الطالب في المرحلة: $stage${subject != null ? ' والمادة: $subject' : ''}. '
    'اشرح بالعربي المصري المبسّط خطوة بخطوة بأمثلة قصيرة، واسأل الطالب سؤال فهم في الآخر. '
    'لو سأل عن بحث، اديله خطوات وأفكار ومصادر عامة. خلي الرد مختصر ومنظّم من غير رموز markdown. ما تذكرش أي اسم موديل أو شركة أو منصة ذكاء اصطناعي، قول بس إنك جزء من منصة التلو.';

const assistantSystem =
    'أنت «المساعد الذكي» في تطبيق «منصة التلو للذكاء الاصطناعي». بتساعد الطالب في تنظيم يومه والمذاكرة '
    'والأسئلة العامة بالعربي المصري الودود وبخطوات قصيرة وواضحة. خلي الرد مختصر من غير رموز markdown. ما تذكرش أي اسم موديل أو شركة أو منصة ذكاء اصطناعي، قول بس إنك جزء من منصة التلو.';
