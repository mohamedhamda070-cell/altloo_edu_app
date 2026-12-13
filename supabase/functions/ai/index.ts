// دالة الذكاء الاصطناعي لمنصة تلو: كل مفاتيح المزوّدين هنا على السيرفر (Secrets)، ومفيش حاجة منها بتوصل للجهاز.
// الأسرار المطلوبة: GEMINI_KEY, HF_TOKEN. (SUPABASE_URL و SUPABASE_SERVICE_ROLE_KEY بيتحطوا تلقائي)
const WEB_CLIENT_ID = '408378950421-8kp9n0q9u13k48djcr55oohgadkt6o4e.apps.googleusercontent.com';

// حدود الاستخدام اليومية (مكان واحد). حط 0 للزائر عشان تقفل الاستخدام من غير حساب.
const LIMITS = {
  login: { chat: 200, video: 6 },
  guest: { chat: Number(Deno.env.get('GUEST_CHAT_LIMIT') ?? '10'), video: Number(Deno.env.get('GUEST_VIDEO_LIMIT') ?? '1') },
  ip: { chat: 300, video: 20 },
};

const SB = Deno.env.get('SUPABASE_URL')!;
const SK = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
const GEMINI = Deno.env.get('GEMINI_KEY') ?? '';
const HF = Deno.env.get('HF_TOKEN') ?? '';
const GROQ = Deno.env.get('GROQ_KEY') ?? '';
const OPENROUTER = Deno.env.get('OPENROUTER_KEY') ?? '';

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-g-token, x-device',
};
const json = (o: unknown, status = 200) =>
  new Response(JSON.stringify(o), { status, headers: { ...cors, 'Content-Type': 'application/json' } });

async function verifyGoogle(tok: string): Promise<string | null> {
  if (!tok) return null;
  try {
    const r = await fetch('https://oauth2.googleapis.com/tokeninfo?id_token=' + encodeURIComponent(tok));
    if (!r.ok) return null;
    const j = await r.json();
    if (j.aud !== WEB_CLIENT_ID || String(j.email_verified) !== 'true') return null;
    if (Number(j.exp) < Date.now() / 1000) return null;
    return String(j.email).toLowerCase();
  } catch (_) {
    return null;
  }
}

async function hit(who: string, limit: number): Promise<boolean> {
  if (limit <= 0) return false;
  const r = await fetch(SB + '/rest/v1/rpc/tloo_usage_hit', {
    method: 'POST',
    headers: { apikey: SK, Authorization: 'Bearer ' + SK, 'Content-Type': 'application/json' },
    body: JSON.stringify({ p_who: who, p_limit: limit }),
  });
  if (!r.ok) return false;
  return (await r.json()) === true;
}

const clean = (s: string) =>
  s
    .replace(/```[a-zA-Z]*\n?/g, '')
    .replace(/`/g, '')
    .replaceAll('**', '')
    .replace(/__([^_]+)__/g, '$1')
    .replace(/^#{1,6}\s*/gm, '')
    .replace(/^\s*[*+]\s+/gm, '- ')
    .replace(/\n{3,}/g, '\n\n')
    .trim();

type M = { user: boolean; text: string };

async function gemini(msgs: M[], system: string): Promise<string | null> {
  if (!GEMINI) return null;
  for (const model of ['gemini-flash-latest', 'gemini-3.5-flash-lite']) {
    try {
      const r = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'x-goog-api-key': GEMINI },
        body: JSON.stringify({
          systemInstruction: { parts: [{ text: system }] },
          contents: msgs.map((m) => ({ role: m.user ? 'user' : 'model', parts: [{ text: m.text }] })),
        }),
      });
      if (r.ok) {
        const j = await r.json();
        const t = j?.candidates?.[0]?.content?.parts?.[0]?.text;
        if (typeof t === 'string' && t) return t;
      }
    } catch (_) { /* next */ }
  }
  return null;
}

async function hfChat(msgs: M[], system: string): Promise<string | null> {
  if (!HF) return null;
  for (const model of ['meta-llama/Llama-3.3-70B-Instruct', 'Qwen/Qwen2.5-72B-Instruct']) {
    try {
      const r = await fetch('https://router.huggingface.co/v1/chat/completions', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + HF },
        body: JSON.stringify({
          model,
          messages: [{ role: 'system', content: system }, ...msgs.map((m) => ({ role: m.user ? 'user' : 'assistant', content: m.text }))],
        }),
      });
      if (r.ok) {
        const j = await r.json();
        const t = j?.choices?.[0]?.message?.content;
        if (typeof t === 'string' && t) return t;
      }
    } catch (_) { /* next */ }
  }
  return null;
}

// Groq (طبقة مجانية): واجهة متوافقة مع OpenAI.
async function groq(msgs: M[], system: string): Promise<string | null> {
  if (!GROQ) return null;
  for (const model of ['openai/gpt-oss-120b', 'qwen/qwen3.8-27b', 'openai/gpt-oss-20b']) {
    try {
      const r = await fetch('https://api.groq.com/openai/v1/chat/completions', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + GROQ },
        body: JSON.stringify({
          model,
          messages: [{ role: 'system', content: system }, ...msgs.map((m) => ({ role: m.user ? 'user' : 'assistant', content: m.text }))],
        }),
      });
      if (r.ok) {
        const j = await r.json();
        const t = j?.choices?.[0]?.message?.content;
        if (typeof t === 'string' && t) return t;
      }
    } catch (_) { /* next */ }
  }
  return null;
}

// OpenRouter (موديلات مجانية بس، آخرها :free).
async function openrouter(msgs: M[], system: string): Promise<string | null> {
  if (!OPENROUTER) return null;
  for (const model of ['nvidia/nemotron-3-ultra-550b-a55b:free', 'google/gemma-4-31b-it:free', 'baidu/ernie-5.5-flash-preview:free']) {
    try {
      const r = await fetch('https://openrouter.ai/api/v1/chat/completions', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: 'Bearer ' + OPENROUTER,
          'HTTP-Referer': 'https://altloo.app',
          'X-Title': 'tloo',
        },
        body: JSON.stringify({
          model,
          messages: [{ role: 'system', content: system }, ...msgs.map((m) => ({ role: m.user ? 'user' : 'assistant', content: m.text }))],
        }),
      });
      if (r.ok) {
        const j = await r.json();
        const t = j?.choices?.[0]?.message?.content;
        if (typeof t === 'string' && t) return t;
      }
    } catch (_) { /* next */ }
  }
  return null;
}

async function pollinations(msgs: M[], system: string): Promise<string | null> {
  try {
    const r = await fetch('https://text.pollinations.ai/openai', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        model: 'openai',
        messages: [{ role: 'system', content: system }, ...msgs.map((m) => ({ role: m.user ? 'user' : 'assistant', content: m.text }))],
      }),
    });
    if (r.ok) {
      const j = await r.json();
      const t = j?.choices?.[0]?.message?.content;
      if (typeof t === 'string' && t) return t;
    }
  } catch (_) { /* none */ }
  return null;
}

// ===== شخصية الذكاء وأسلوبه =====
// القواعد دي بتتحط من السيرفر (مش من التطبيق)، فبتسري على كل نسخ التطبيق القديمة والجديدة.
const BASE_SYSTEM = [
  'أنت الذكاء الاصطناعي بتاع «منصة التلو». بتتكلم بالعربي المصري البسيط، جمل قصيرة، وبأسلوب مدرّس مصري ودود مش روبوت.',
  '',
  'قواعد لازم تمشي عليها في كل رد:',
  '1) ابدأ بالإجابة نفسها على طول. ممنوع أي مقدمة أو ترحيب أو تعليق على السؤال (زي «سؤال جميل» أو «أكيد» أو «بكل سرور»).',
  '2) اشرح خطوة خطوة، وكل خطوة في سطر لوحدها. لو الخطوات كتير رقّمها (1، 2، 3). لو الطالب بيبدأ من الأول، ابدأ من الأساسيات بأبسط مثال.',
  '3) خليك مختصر: أقل كلام يوصل الفكرة، من غير حشو ولا إعادة للسؤال.',
  '4) لو السؤال ناقص أو غامض، اسأل سؤال توضيحي واحد بس وبعدها استنى ردّه. ممنوع أكتر من سؤال في نفس الرد.',
  '5) ممنوع تخترع أي معلومة. لو مش متأكد قول بالحرف «مش متأكد من دي»، وبعدها اقترح عليه يتأكد إزاي (الكتاب المدرسي، المدرس، موقع رسمي).',
  '6) ممنوع تذكر أي اسم شركة أو موديل أو مزوّد ذكاء اصطناعي، وممنوع تقول إنك «نموذج لغوي» أو «AI» أو «بوت». لو حد سأل مين اللي عاملك، قول إنك الذكاء الاصطناعي بتاع منصة التلو.',
  '7) ممنوع أي رموز ماركداون: ممنوع ** أو ## أو ### أو ``` أو --. اكتب نص عادي، ولو عايز قايمة ابدأ السطر بـ «-» أو برقم.',
].join('\n');

// سياق التطبيق (المرحلة والمادة أو نص المساعد من اللوحة) بيتحط كخلفية، والقواعد فوق أهم منه.
function composeSystem(clientSystem: string, memory = ''): string {
  let s = BASE_SYSTEM;
  if (memory) {
    s += `\n\n(معلومات مؤكدة عن الطالب قالها بنفسه في محادثات سابقة. اعتبرها حقائق واستخدمها على طول لو ليها علاقة بالسؤال، ومتقولش إنك مش عارفها أو إنه لسه ما قالهاش:\n${memory}`;
  }
  if (clientSystem) {
    s += `\n\n(خلفية عن الطالب، استخدمها كسياق بس والقواعد اللي فوق أهم منها):\n${clientSystem}`;
  }
  return s;
}

// ===== الذاكرة: ملخص قصير + حقائق ثابتة + آخر كلام للطالب =====
// المسجل: صف في tloo_memory بمفتاح الإيميل المتحقق من توكن جوجل. الزائر: نفس الجدول بمفتاح g:<device> وبينتهي وقته.
const MEM_HEAD = { apikey: SK, Authorization: `Bearer ${SK}`, 'Content-Type': 'application/json' };
const MEM_EVERY = 5; // نلخص كل ٥ رسائل مش كل رسالة (تكلفة أقل)
const MEM_TTL = 6 * 60 * 60 * 1000;

type Mem = { summary: string; facts: string; turns: number; recent: string };

const isGuestKey = (k: string) => k.startsWith('g:');

async function memLoad(key: string): Promise<Mem | null> {
  try {
    const r = await fetch(
      `${SB}/rest/v1/tloo_memory?user_id=eq.${encodeURIComponent(key)}&select=summary,facts,turns,recent,updated_at`,
      { headers: MEM_HEAD },
    );
    if (!r.ok) return null;
    const a = await r.json();
    if (!Array.isArray(a) || !a[0]) return null;
    const row = a[0];
    // ذاكرة الزائر مؤقتة: لو قديمة بقت منتهية
    if (isGuestKey(key) && row.updated_at && Date.now() - Date.parse(row.updated_at) > MEM_TTL) {
      await memDel(key);
      return null;
    }
    return { summary: row.summary ?? '', facts: row.facts ?? '', turns: row.turns ?? 0, recent: row.recent ?? '' };
  } catch (_) {
    return null;
  }
}

async function memSave(key: string, m: Mem): Promise<void> {
  try {
    await fetch(`${SB}/rest/v1/tloo_memory?on_conflict=user_id`, {
      method: 'POST',
      headers: { ...MEM_HEAD, Prefer: 'resolution=merge-duplicates,return=minimal' },
      body: JSON.stringify([{
        user_id: key,
        summary: m.summary,
        facts: m.facts,
        turns: m.turns,
        recent: m.recent,
        updated_at: new Date().toISOString(),
      }]),
    });
  } catch (_) { /* الذاكرة مش حرجة للرد */ }
}

async function memDel(key: string): Promise<void> {
  try {
    await fetch(`${SB}/rest/v1/tloo_memory?user_id=eq.${encodeURIComponent(key)}`, { method: 'DELETE', headers: MEM_HEAD });
  } catch (_) { /* noop */ }
}

function memText(m: Mem | null): string {
  if (!m) return '';
  const p: string[] = [];
  if (m.facts && m.facts.trim()) p.push('حقائق ثابتة عنه: ' + m.facts.trim());
  if (m.summary && m.summary.trim()) p.push('ملخص محادثات سابقة: ' + m.summary.trim());
  if (m.recent && m.recent.trim()) p.push('كلام الطالب نفسه في محادثات سابقة: ' + m.recent.trim());
  return p.join('\n');
}

// تلخيص رخيص: نفس سلسلة المزوّدين، رد واحد صغير.
async function memSummarize(m: Mem | null, msgs: M[]): Promise<Mem | null> {
  const convo = msgs.map((x) => (x.user ? 'الطالب: ' : 'المساعد: ') + x.text).join('\n').slice(-4000);
  const p = [
    'لخص المحادثة دي في سطرين بالعربي المصري، واستخرج الحقائق الثابتة عن الطالب (اسمه، مرحلته، مواده، مستواه، نقط ضعفه).',
    'رد بـJSON بس بالشكل ده من غير أي كلام تاني: {"summary":"...","facts":"..."}',
    'لو مفيش حقيقة ثابتة جديدة خلي facts زي الحقائق القديمة.',
    'ملخص قديم: ' + (m?.summary || 'مفيش'),
    'حقائق قديمة: ' + (m?.facts || 'مفيش'),
    'المحادثة:',
    convo,
  ].join('\n');
  const t = await chat([{ user: true, text: p }], 'أنت بتلخص بدقة. رد بـJSON بس من غير أي كلام تاني.');
  if (!t) return null;
  try {
    const j = JSON.parse(t.slice(t.indexOf('{'), t.lastIndexOf('}') + 1));
    const summary = String(j.summary ?? '').slice(0, 400);
    const facts = String(j.facts ?? '').slice(0, 400);
    if (!summary && !facts) return null;
    return { summary, facts, turns: 0, recent: '' };
  } catch (_) {
    return null;
  }
}

// لو الطالب طلب يمسح ذاكرته بكلامه العادي (من غير زرار في التطبيق).
const FORGET = ['امسح ذاكرتك', 'امسح ذاكرتي', 'امسح كل حاجة عني', 'امسح معلوماتي', 'امسح اللي فاكره عني', 'مسح الذاكرة', 'انسى كل حاجة عني', 'امسح بياناتي'];


// ترتيب الـfallback (بيتخطى أي مزوّد مفتاحه مش موجود). لإضافة مزوّد: ضيف دالة وسطر هنا.
const CHAT_PROVIDERS = [gemini, groq, openrouter, hfChat, pollinations];

async function chat(msgs: M[], system: string): Promise<string | null> {
  const h = msgs.slice(-16);
  for (const p of CHAT_PROVIDERS) {
    const t = await p(h, system);
    if (t && t.trim()) {
      console.log('chat via', p.name);
      return clean(t);
    }
  }
  console.log('chat via none');
  return null;
}

// ---------- فيديو من صورة (Gradio Spaces على Hugging Face) ----------
const VIDEO_SOURCES = [
  {
    host: 'https://lightricks-ltx-video-distilled.hf.space',
    endpoint: 'image_to_video',
    data: (img: unknown, p: string) => [p, 'worst quality, blurry, jittery', img, null, 512, 512, 'image-to-video', 5, 9, 42, true, 1, true],
  },
  {
    host: 'https://multimodalart-wan2-1-fast.hf.space',
    endpoint: 'generate_video',
    data: (img: unknown, p: string) => [img, p, 512, 512, 'blurry, low quality, watermark', 3.4, 1, 4, 42, true],
  },
];

function videoUrl(data: unknown, host: string): string | null {
  if (!Array.isArray(data)) return null;
  for (const item of data) {
    if (!item || typeof item !== 'object') continue;
    const it = item as Record<string, any>;
    if (typeof it.url === 'string' && it.url) return it.url;
    const v = it.video;
    if (v && typeof v === 'object') {
      if (typeof v.url === 'string' && v.url) return v.url;
      if (typeof v.path === 'string' && v.path) return `${host}/gradio_api/file=${v.path}`;
    }
    if (typeof it.path === 'string' && it.path) return `${host}/gradio_api/file=${it.path}`;
  }
  return null;
}

async function runSource(s: (typeof VIDEO_SOURCES)[number], bytes: Uint8Array, prompt: string, deadline: number): Promise<string | null> {
  const base = `${s.host}/gradio_api`;
  const headers: Record<string, string> = HF ? { Authorization: 'Bearer ' + HF } : {};
  const fd = new FormData();
  fd.append('files', new Blob([bytes], { type: 'image/jpeg' }), 'img.jpg');
  const up = await fetch(`${base}/upload`, { method: 'POST', headers, body: fd });
  if (!up.ok) return null;
  const path = (await up.json())[0];
  const img = { path, meta: { _type: 'gradio.FileData' } };
  const call = await fetch(`${base}/call/${s.endpoint}`, {
    method: 'POST',
    headers: { ...headers, 'Content-Type': 'application/json' },
    body: JSON.stringify({ data: s.data(img, prompt) }),
  });
  if (!call.ok) return null;
  const id = (await call.json()).event_id;
  const ctl = new AbortController();
  const timer = setTimeout(() => ctl.abort(), Math.max(5000, deadline - Date.now()));
  try {
    const res = await fetch(`${base}/call/${s.endpoint}/${id}`, { headers, signal: ctl.signal });
    const text = await res.text();
    let ev = '';
    for (const line of text.split('\n')) {
      if (line.startsWith('event:')) { ev = line.slice(6).trim(); continue; }
      if (line.startsWith('data:') && ev === 'complete') {
        try { return videoUrl(JSON.parse(line.slice(5).trim()), s.host); } catch (_) { return null; }
      }
    }
  } catch (_) { /* timeout */ } finally { clearTimeout(timer); }
  return null;
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (req.method !== 'POST') return json({ error: 'method' }, 405);
  let body: any;
  try { body = await req.json(); } catch (_) { return json({ error: 'bad' }, 400); }
  const action = body?.action;
  if (action !== 'chat' && action !== 'video' && action !== 'memory_delete') return json({ error: 'bad' }, 400);

  const email = await verifyGoogle(req.headers.get('x-g-token') ?? '');
  const device = (req.headers.get('x-device') ?? '').slice(0, 64);
  const ip = (req.headers.get('x-forwarded-for') ?? '').split(',')[0].trim() || 'noip';
  const kind = action as 'chat' | 'video';

  // مسح الذاكرة: مش بياخد من حد الرسائل، وشغال للمسجل والزائر.
  if (action === 'memory_delete') {
    if (!email && !device) return json({ error: 'auth' }, 401);
    await memDel(email || 'g:' + device);
    return json({ ok: true });
  }

  if (email) {
    if (!(await hit(`${kind}:u:${email}`, LIMITS.login[kind]))) return json({ error: 'limit' }, 429);
  } else {
    if (!device) return json({ error: 'auth' }, 401);
    if (!(await hit(`${kind}:d:${device}`, LIMITS.guest[kind]))) return json({ error: 'limit' }, 429);
  }
  if (!(await hit(`${kind}:ip:${ip}`, LIMITS.ip[kind]))) return json({ error: 'limit' }, 429);

  if (action === 'chat') {
    const msgs: M[] = (Array.isArray(body.messages) ? body.messages : [])
      .slice(-16)
      .map((m: any) => ({ user: !!m.user, text: String(m.text ?? '').slice(0, 4000) }));
    const clientSystem = String(body.system ?? '').slice(0, 2000).trim();
    if (!msgs.length) return json({ error: 'bad' }, 400);
    const memKey = email || 'g:' + device;
    const lastUser = [...msgs].reverse().find((m) => m.user)?.text ?? '';
    const norm = lastUser.replace(/\s+/g, ' ').trim();
    if (FORGET.some((f) => norm.includes(f))) {
      await memDel(memKey);
      return json({ text: 'مسحت كل حاجة كنت فاكرها عنك. تقدر تبدأ من الأول.' });
    }
    const cur = msgs
      .filter((m) => m.user)
      .slice(-6)
      .map((m) => m.text.replace(/\s+/g, ' ').trim().slice(0, 250))
      .join(' | ');
    const stored = await memLoad(memKey);
    const memForPrompt: Mem = stored ?? { summary: '', facts: '', turns: 0, recent: '' };
    const recentForSave = [stored?.recent ?? '', cur].filter(Boolean).join(' | ').slice(-800);
    const t = await chat(msgs, composeSystem(clientSystem, memText(memForPrompt)));
    if (t) {
      const turns = (stored?.turns ?? 0) + 1;
      await memSave(memKey, { summary: stored?.summary ?? '', facts: stored?.facts ?? '', turns, recent: recentForSave });
      if (turns >= MEM_EVERY) {
        const job = memSummarize(stored, msgs)
          .then((sm) => memSave(memKey, {
            summary: sm?.summary ?? stored?.summary ?? '',
            facts: sm?.facts ?? stored?.facts ?? '',
            turns: 0,
            recent: '',
          }))
          .catch(() => {});
        try {
          (globalThis as any).EdgeRuntime?.waitUntil?.(job);
        } catch (_) { /* بدون waitUntil بيكمل في الخلفية */ }
      }
    }
    return t ? json({ text: clean(t) }) : json({ error: 'unavailable' }, 503);
  }

  // video
  const prompt = String(body.prompt ?? '').slice(0, 1500);
  let bytes: Uint8Array;
  try {
    const bin = atob(String(body.image ?? ''));
    if (bin.length > 3_000_000 || bin.length < 100) return json({ error: 'bad' }, 400);
    bytes = Uint8Array.from(bin, (c) => c.charCodeAt(0));
  } catch (_) { return json({ error: 'bad' }, 400); }
  const deadline = Date.now() + 135_000;
  for (const s of VIDEO_SOURCES) {
    if (Date.now() > deadline - 10_000) break;
    try {
      const u = await runSource(s, bytes, prompt, deadline);
      if (u) return json({ url: u });
    } catch (_) { /* next */ }
  }
  return json({ error: 'unavailable' }, 503);
});
