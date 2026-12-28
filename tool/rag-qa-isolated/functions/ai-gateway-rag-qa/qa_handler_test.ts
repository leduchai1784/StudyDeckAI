import { createIsolatedRagQaHandler } from './qa_handler.ts';

const synthetic = (last: number) => [8, 4, 4, 4, 12]
  .map((size, index) => (index === 4 ? last : index).toString(16).padStart(size, '0'))
  .join('-');
const learner = synthetic(1);
const other = synthetic(2);
const csrfOrigin = 'http://localhost:3000';
const requestId = ['11111111', '1111', '4111', '8111', '111111111111'].join('-');

function check(value: unknown): asserts value {
  if (!value) throw new Error('Isolated RAG contract mismatch');
}

function fixture({
  question = 'Phân biệt Present Perfect và Past Simple.',
  sections = [1, 2],
  sourceId = 'sd-grammar-tense-01',
  env = {}, user = learner, production = false,
  now = () => Date.parse('2026-12-23T05:00:00Z'),
  onQuota = () => {}, onProvider = () => {},
  beforeEnvRead = (_name: string) => {},
}: {
  question?: string; sections?: number[] | null; sourceId?: string;
  env?: Record<string, string>; user?: string; production?: boolean; now?: () => number;
  onQuota?: () => void; onProvider?: () => void;
  beforeEnvRead?: (name: string) => void;
} = {}) {
  const events: string[] = [];
  const handler = createIsolatedRagQaHandler({
    production,
    now,
    env: name => {
      beforeEnvRead(name);
      return ({
        SUPABASE_URL: 'https://example.invalid',
        SUPABASE_ANON_KEY: 'synthetic-public',
        API_TUTOR: 'test-synthetic-fixture',
        // Simulate production having other settings; the isolated adapter ignores them.
        ENABLE_TUTOR_RAG: 'true',
        TUTOR_RAG_TEST_USER_IDS: learner,
        GEMINI_API_KEY: 'test-synthetic-fixture',
        ...env,
      })[name];
    },
    fetcher: async (input, init) => {
      const url = String(input);
      if (url.endsWith('/auth/v1/user')) {
        events.push('auth');
        return Response.json({ id: user, role: 'authenticated' });
      }
      if (url.endsWith('/reserve_ai_chat_request')) {
        events.push('quota');
        onQuota();
        return Response.json(200);
      }
      if (url !== 'https://api.deepseek.com/chat/completions') {
        events.push('unexpected');
        throw new Error('Unexpected provider');
      }
      events.push('DeepSeek mock');
      onProvider();
      const payload = JSON.parse(String(init?.body));
      check(payload.model === 'deepseek-flash');
      check(!JSON.stringify(payload).includes('learner-private-fixture'));
      if (sections === null) return new Response('invented answer', { status: 503 });
      return Response.json({
        choices: [{ finish_reason: 'stop', message: { content: JSON.stringify({
          source_id: sourceId, sections,
        }) } }],
      });
    },
  });
  const send = (operation = 'rag_chat', origin = csrfOrigin, method = 'POST') =>
    handler(new Request('https://example.invalid/functions/v1/ai-gateway-rag-qa', {
      method,
      headers: { Authorization: 'Bearer synthetic', Origin: origin },
      ...(method === 'POST' ? { body: JSON.stringify(operation === 'rag_availability' ? { operation } : {
        operation,
        request_id: requestId,
        input: { text: question,
          mode: 'studydeck_materials',
          history: [{ role: 'user', text: 'learner-private-fixture' }] },
      }) } : {}),
    }));
  return { send, events };
}

const enabled = { ENABLE_TUTOR_RAG_QA: 'true', TUTOR_RAG_QA_USER_ID: learner };
const productionEnabled = { ...enabled, TUTOR_RAG_QA_EXPIRES_AT: '2026-12-23T06:00:00Z' };

Deno.test('QA ignores the normal product flag and allowlist by default', async () => {
  const f = fixture();
  check((await f.send()).status === 422);
  check(f.events.join() === 'auth');
});
Deno.test('QA excludes every non-approved learner and fails closed for multiple IDs', async () => {
  for (const f of [
    fixture({ env: enabled, user: other }),
    fixture({ env: { ...enabled, TUTOR_RAG_QA_USER_ID: learner + ',' + other } }),
    fixture({ env: { ENABLE_TUTOR_RAG_QA: 'true' } }),
    fixture({ env: { ...enabled, ENABLE_TUTOR_RAG_QA: 'TRUE' } }),
  ]) {
    check((await f.send()).status === 422);
    check(f.events.join() === 'auth');
  }
});
Deno.test('QA slug denies ordinary chat and connectivity before quota or provider', async () => {
  for (const operation of ['chat', 'connectivity_check']) {
    const f = fixture({ env: enabled });
    check((await f.send(operation)).status === 422);
    check(f.events.join() === 'auth');
  }
});
Deno.test('QA rejects production origin, allows localhost preflight and canonical RAG', async () => {
  const f = fixture({ env: enabled });
  check((await f.send('rag_chat', 'https://studydeck-ai-omega.vercel.app')).status === 403);
  check(f.events.length === 0);
  const preflight = await f.send('rag_chat', csrfOrigin, 'OPTIONS');
  check(preflight.status === 204);
  check(preflight.headers.get('Access-Control-Allow-Origin') === csrfOrigin);
  const result = await f.send();
  check(result.status === 200);
  const { output } = await result.json();
  check(output.text.startsWith('Trích nguyên văn từ học liệu StudyDeck'));
  check(output.citations.length === 1);
  check(f.events.join() === 'auth,quota,DeepSeek mock');
});

Deno.test('production origin and signed-in account are both required, probe costs no quota', async () => {
  const origin = 'https://studydeck-ai-omega.vercel.app';
  const allowed = fixture({ env: productionEnabled, production: true });
  check((await allowed.send('rag_availability')).status === 403);
  check(allowed.events.length === 0);
  const yes = await allowed.send('rag_availability', origin);
  check(yes.status === 200 && (await yes.json()).output.available === true);
  check(allowed.events.join() === 'auth');
  const no = fixture({ env: productionEnabled, user: other, production: true });
  const denied = await no.send('rag_availability', origin);
  check(denied.status === 200 && (await denied.json()).output.available === false);
  check((await no.send('rag_chat', origin)).status === 422);
  check(no.events.join() === 'auth,auth');
  const result = await allowed.send('rag_chat', origin);
  check(result.status === 200 && (await result.json()).output.citations.length === 1);
  check(allowed.events.join() === 'auth,auth,quota,DeepSeek mock');
});

Deno.test('a selected section opens exactly its quote, not another section', async () => {
  for (const [question, sections, included, excluded] of [
    ['Khi nào dùng Past Simple?', [1], 'Past Simple describes', 'Present Perfect (have/has'],
    ['Khi nào dùng Present Perfect?', [2], 'Present Perfect (have/has', 'Past Simple describes'],
  ] as const) {
    const f = fixture({ env: enabled, question, sections: [...sections] });
    const result = await f.send();
    check(result.status === 200);
    const { output } = await result.json();
    check(f.events.join() === 'auth,quota,DeepSeek mock');
    const excerpt = output.citations[0].excerpt;
    check(excerpt.includes(included) && !excerpt.includes(excluded));
    check(output.text === 'Trích nguyên văn từ học liệu StudyDeck:\n\n' + excerpt);
  }
});

Deno.test('comparison sources open exactly both selected sections in source order', async () => {
  const f = fixture({ env: enabled, sections: [2, 1] });
  const { output } = await (await f.send()).json();
  const excerpt = output.citations[0].excerpt;
  check(excerpt.startsWith('Past Simple describes'));
  check(excerpt.includes('\n\nPresent Perfect (have/has'));
  check(output.text === 'Trích nguyên văn từ học liệu StudyDeck:\n\n' + excerpt);
  check(f.events.join() === 'auth,quota,DeepSeek mock');
});

Deno.test('provider failure or invalid selection retains only the related note with notice', async () => {
  const question = 'Khi nào dùng Present Perfect?';
  for (const fixtureOptions of [
    { sections: null },
    { sections: [1] },
    { sections: [2, 2] },
    { sections: [2], sourceId: 'sd-grammar-articles-01' },
    { sections: [] },
  ]) {
    const f = fixture({ env: enabled, question, ...fixtureOptions });
    const { output } = await (await f.send()).json();
    check(f.events.join() === 'auth,quota,DeepSeek mock');
    check(output.grounding === 'reference_used');
    check(output.text.startsWith('Đây là đoạn học liệu liên quan.'));
    check(output.text.includes('không xác nhận toàn bộ câu hỏi'));
    check(output.citations.length === 1);
    check(output.citations[0].excerpt.startsWith('Past Simple describes'));
    check(output.citations[0].excerpt.includes('Present Perfect (have/has'));
  }
});

Deno.test('no-hit and ambiguous topics give insufficient evidence without a provider call', async () => {
  for (const question of ['Giải thích câu bị động.', 'Past Simple và borrow?', 'Mạo từ cho danh từ không đếm được?']) {
    const f = fixture({ env: enabled, question });
    const { output } = await (await f.send()).json();
    check(output.grounding === 'insufficient_evidence' && output.citations.length === 0);
    check(f.events.join() === 'auth,quota');
  }
});

Deno.test('noncanonical query gets a related excerpt without sending learner question to provider', async () => {
  const f = fixture({ env: enabled, question: 'Past Simple và nội dung riêng tư learner-private-fixture?' });
  const { output } = await (await f.send()).json();
  check(output.grounding === 'reference_used' && output.citations.length === 1);
  check(output.text.includes('không xác nhận toàn bộ câu hỏi'));
  check(f.events.join() === 'auth,quota');
});

Deno.test('production expiry denies absent, malformed, normalized-invalid or elapsed grants without quota', async () => {
  const origin = 'https://studydeck-ai-omega.vercel.app';
  for (const env of [enabled,
    ...['', 'never', '2026-12-23T06:00:00+00:00', '2026-02-30T00:00:00Z',
      '2026-12-23T05:00:00Z', '2026-12-23T04:59:59Z'].map(value =>
        ({ ...enabled, TUTOR_RAG_QA_EXPIRES_AT: value }))]) {
    const f = fixture({ env, production: true });
    const probe = await f.send('rag_availability', origin);
    check(probe.status === 200 && (await probe.json()).output.available === false);
    check((await f.send('rag_chat', origin)).status === 422);
    check(f.events.join() === 'auth,auth');
  }
});

Deno.test('a valid grant automatically stops accepting chat after expiry', async () => {
  const origin = 'https://studydeck-ai-omega.vercel.app';
  let time = Date.parse('2026-12-23T05:59:59Z');
  const f = fixture({ env: productionEnabled, production: true, now: () => time });
  const probe = await f.send('rag_availability', origin);
  check(probe.status === 200 && (await probe.json()).output.available === true);
  time += 1000;
  check((await f.send('rag_chat', origin)).status === 422);
  check(f.events.join() === 'auth,auth');
});

Deno.test('expiry during quota denies the admitted request before any provider or excerpt', async () => {
  const origin = 'https://studydeck-ai-omega.vercel.app';
  const expiry = Date.parse(productionEnabled.TUTOR_RAG_QA_EXPIRES_AT);
  for (const question of [
    'Khi nào dùng Past Simple?',
    'Past Simple và nội dung riêng tư learner-private-fixture?',
    'Giải thích câu điều kiện loại ba.',
  ]) {
    let time = expiry - 1;
    const f = fixture({
      env: productionEnabled, production: true, question,
      now: () => time, onQuota: () => { time = expiry; },
    });
    const result = await f.send('rag_chat', origin);
    check(result.status === 422);
    check(JSON.stringify(await result.json()) === '{"error":"unsupported_operation"}');
    check(f.events.join() === 'auth,quota');
  }
});

Deno.test('expiry during provider denies an exact quote or fallback related source', async () => {
  const origin = 'https://studydeck-ai-omega.vercel.app';
  const expiry = Date.parse(productionEnabled.TUTOR_RAG_QA_EXPIRES_AT);
  for (const sections of [[1], [2], null]) {
    let time = expiry - 1;
    const f = fixture({
      env: productionEnabled, production: true, question: 'Khi nào dùng Past Simple?',
      sections, now: () => time, onProvider: () => { time = expiry; },
    });
    const result = await f.send('rag_chat', origin);
    check(result.status === 422);
    check(JSON.stringify(await result.json()) === '{"error":"unsupported_operation"}');
    check(f.events.join() === 'auth,quota,DeepSeek mock');
  }
});

Deno.test('a revoked or unreadable grant fails closed at both asynchronous boundaries', async () => {
  const origin = 'https://studydeck-ai-omega.vercel.app';
  for (const boundary of ['quota', 'provider']) {
    for (const failure of ['revoked', 'unreadable']) {
      const grant = { ...productionEnabled };
      let interrupted = false;
      const interrupt = () => {
        interrupted = true;
        if (failure === 'revoked') grant.ENABLE_TUTOR_RAG_QA = 'false';
      };
      const f = fixture({
        env: grant, production: true, question: 'Khi nào dùng Past Simple?', sections: [1],
        onQuota: boundary === 'quota' ? interrupt : undefined,
        onProvider: boundary === 'provider' ? interrupt : undefined,
        beforeEnvRead: name => {
          if (name === 'ENABLE_TUTOR_RAG_QA' && interrupted && failure === 'unreadable') {
            throw new Error('synthetic configuration read error');
          }
        },
      });
      const result = await f.send('rag_chat', origin);
      check(result.status === (failure === 'revoked' ? 422 : 503));
      check(JSON.stringify(await result.json()) === (failure === 'revoked'
        ? '{"error":"unsupported_operation"}'
        : '{"error":"unavailable"}'));
      check(f.events.join() === (boundary === 'quota' ? 'auth,quota' : 'auth,quota,DeepSeek mock'));
    }
  }
});

Deno.test('each of the three discoverable material prompts resolves to the reviewed note', async () => {
  const scenarios = [
    { question: 'Phân biệt Present Perfect và Past Simple.', sourceId: 'sd-grammar-tense-01', sections: [1, 2], expected: ['Past Simple describes', 'Present Perfect (have/has'] },
    { question: 'Khi nào dùng mạo từ a và an?', sourceId: 'sd-grammar-articles-01', sections: [1], expected: ['Use a/an for one non-specific'] },
    { question: 'Phân biệt borrow và lend.', sourceId: 'sd-vocab-contrast-01', sections: [1, 2], expected: ['Borrow means receive', 'Lend means give'] },
  ];
  for (const { expected, ...options } of scenarios) {
    const f = fixture({ ...options, env: productionEnabled, production: true });
    const reply = await f.send('rag_chat', 'https://studydeck-ai-omega.vercel.app');
    check(reply.status === 200);
    const { output } = await reply.json();
    check(output.grounding === 'reference_used');
    check(output.citations.length === 1 && output.citations[0].id === options.sourceId);
    const excerpt = output.citations[0].excerpt;
    check(output.text === 'Trích nguyên văn từ học liệu StudyDeck:\n\n' + excerpt);
    for (const fragment of expected) check(excerpt.includes(fragment));
    check(f.events.join() === 'auth,quota,DeepSeek mock');
  }
});

Deno.test('expanded original notes are related excerpts only, never new paid provider prompts', async () => {
  const samples = [
    ['Danh từ không đếm được là gì?', 'sd-grammar-countable-01', 'a little water'],
    ['Giải thích sự hòa hợp chủ ngữ và động từ.', 'sd-grammar-agreement-01', 'Does Linh check the schedule?'],
    ['Phân biệt make và do.', 'sd-vocab-make-do-01', 'make a decision'],
    ['Giải thích câu điều kiện loại ba.', 'sd-grammar-third-conditional-01', 'If Mai had set an alarm'],
  ] as const;
  for (const [question, sourceId, fragment] of samples) {
    const f = fixture({ question, sourceId, env: productionEnabled, production: true });
    const result = await f.send('rag_chat', 'https://studydeck-ai-omega.vercel.app');
    check(result.status === 200);
    const { output } = await result.json();
    check(output.grounding === 'reference_used');
    check(output.text.includes('không xác nhận toàn bộ câu hỏi'));
    check(output.citations.length === 1 && output.citations[0].id === sourceId);
    check(output.citations[0].revision === 1 && output.citations[0].excerpt.includes(fragment));
    check(f.events.join() === 'auth,quota');
  }
});
