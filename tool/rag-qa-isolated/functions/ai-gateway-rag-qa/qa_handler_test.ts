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

function fixture({ env = {}, user = learner, production = false }: {
  env?: Record<string, string>; user?: string; production?: boolean;
} = {}) {
  const events: string[] = [];
  const handler = createIsolatedRagQaHandler({
    production,
    env: name => ({
      SUPABASE_URL: 'https://example.invalid',
      SUPABASE_ANON_KEY: 'synthetic-public',
      API_TUTOR: 'synthetic-fixture',
      // Simulate production having other settings; the isolated adapter ignores them.
      ENABLE_TUTOR_RAG: 'true',
      TUTOR_RAG_TEST_USER_IDS: learner,
      GEMINI_API_KEY: 'synthetic-fixture',
      ...env,
    })[name],
    fetcher: async (input, init) => {
      const url = String(input);
      if (url.endsWith('/auth/v1/user')) {
        events.push('auth');
        return Response.json({ id: user, role: 'authenticated' });
      }
      if (url.endsWith('/reserve_ai_chat_request')) {
        events.push('quota');
        return Response.json(200);
      }
      if (url !== 'https://api.deepseek.com/chat/completions') {
        events.push('unexpected');
        throw new Error('Unexpected provider');
      }
      events.push('DeepSeek mock');
      const payload = JSON.parse(String(init?.body));
      check(payload.model === 'deepseek-flash');
      check(!JSON.stringify(payload).includes('learner-private-fixture'));
      return Response.json({
        choices: [{ finish_reason: 'stop', message: { content: JSON.stringify({
          source_id: 'sd-grammar-tense-01', sections: [1, 2],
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
        input: { text: 'Phân biệt Present Perfect và Past Simple.',
          mode: 'studydeck_materials',
          history: [{ role: 'user', text: 'learner-private-fixture' }] },
      }) } : {}),
    }));
  return { send, events };
}

const enabled = { ENABLE_TUTOR_RAG_QA: 'true', TUTOR_RAG_QA_USER_ID: learner };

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
  const allowed = fixture({ env: enabled, production: true });
  check((await allowed.send('rag_availability')).status === 403);
  check(allowed.events.length === 0);
  const yes = await allowed.send('rag_availability', origin);
  check(yes.status === 200 && (await yes.json()).output.available === true);
  check(allowed.events.join() === 'auth');
  const no = fixture({ env: enabled, user: other, production: true });
  const denied = await no.send('rag_availability', origin);
  check(denied.status === 200 && (await denied.json()).output.available === false);
  check((await no.send('rag_chat', origin)).status === 422);
  check(no.events.join() === 'auth,auth');
  const result = await allowed.send('rag_chat', origin);
  check(result.status === 200 && (await result.json()).output.citations.length === 1);
  check(allowed.events.join() === 'auth,auth,quota,DeepSeek mock');
});
