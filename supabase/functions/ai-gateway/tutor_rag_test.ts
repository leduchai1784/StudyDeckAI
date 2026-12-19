import { createHandler } from './handler.ts';
import { retrieveTutorNote } from './tutor_rag.ts';

function assert(condition: unknown, label = 'RAG check failed'): asserts condition {
  if (!condition) throw new Error(label);
}
const supported = 'So sánh hiện tại hoàn thành với quá khứ đơn.';
const id = 'sd-grammar-tense-01';

Deno.test('retrieval handles Vietnamese accents, English synonyms and whole words', () => {
  assert(retrieveTutorNote(supported)?.id === id);
  assert(retrieveTutorNote('Present perfect vs Past Simple')?.id === id);
  assert(retrieveTutorNote('Ví dụ dùng mao tu')?.id === 'sd-grammar-articles-01');
  assert(retrieveTutorNote('Can I borrow her notebook?')?.id === 'sd-vocab-contrast-01');
  assert(!retrieveTutorNote('Is there a lender?'));
  assert(!retrieveTutorNote('Bài IELTS Reading Part 2 đáp án gì?'));
  assert(!retrieveTutorNote('Tôi hỏi về Present Perfect và borrow.'));
});

function fixture({
  response = JSON.stringify({ answer: 'Dùng Past Simple với yesterday.', citation_id: id }),
  authStatus = 200,
  quotaStatus = 200,
  finishReason = 'STOP',
  enabled = true,
} = {}) {
  let generated = 0;
  let reserved = 0;
  const handler = createHandler({
    env: name => ({
      SUPABASE_URL: 'https://example.supabase.co',
      SUPABASE_ANON_KEY: 'test-public',
      GEMINI_API_KEY: 'test-key',
      ENABLE_TUTOR_RAG: enabled ? 'true' : undefined,
    })[name],
    fetcher: async (input, init) => {
      const url = String(input);
      if (url.endsWith('/auth/v1/user')) {
        return Response.json({ id: 'learner', role: 'authenticated' }, { status: authStatus });
      }
      if (url.endsWith('/rest/v1/rpc/reserve_ai_chat_request')) {
        reserved++;
        return Response.json(quotaStatus);
      }
      generated++;
      const request = JSON.parse(String(init?.body));
      assert(url.startsWith('https://generativelanguage.googleapis.com/'));
      assert(request.contents.length === 1);
      assert(!String(init?.body).includes('PRIVATE_PAST_MESSAGE'));
      assert(request.systemInstruction.parts[0].text.includes(id));
      assert(request.generationConfig.responseMimeType === 'application/json');
      return Response.json({
        candidates: [{ finishReason, content: { parts: [{ text: response }] } }],
      });
    },
  });
  return {
    run: (text = supported) => handler(new Request('https://example.test', {
      method: 'POST',
      headers: { Authorization: 'Bearer test' },
      body: JSON.stringify({
        operation: 'rag_chat',
        request_id: '11111111-1111-4111-8111-111111111111',
        input: { text, mode: 'studydeck_materials',
          history: [{ role: 'assistant', text: 'PRIVATE_PAST_MESSAGE' }] },
      }),
    })),
    counts: () => ({ generated, reserved }),
  };
}
Deno.test('authenticated consented RAG sends one curated passage and returns openable server evidence', async () => {
  const f = fixture();
  const result = await f.run();
  assert(result.status === 200);
  const { output } = await result.json();
  assert(output.grounding === 'reference_used');
  assert(output.text === 'Dùng Past Simple với yesterday.');
  assert(output.citations.length === 1);
  assert(output.citations[0].id === id);
  assert(output.citations[0].title === 'Present Perfect và Past Simple');
  assert(output.citations[0].excerpt.includes('I visited my aunt yesterday.'));
  assert(f.counts().generated === 1 && f.counts().reserved === 1);
});

Deno.test('unknown topic abstains without invoking Gemini', async () => {
  const f = fixture();
  const result = await f.run('Tra đáp án bài IELTS của tôi.');
  assert(result.status === 200);
  const { output } = await result.json();
  assert(output.grounding === 'insufficient_evidence' && output.citations.length === 0);
  assert(f.counts().generated === 0);
});

for (const [name, response, finishReason] of [
  ['missing evidence', '{"answer":"","citation_id":""}', 'STOP'],
  ['invented citation', '{"answer":"Other","citation_id":"fabricated"}', 'STOP'],
  ['unretrieved valid corpus ID', '{"answer":"Other","citation_id":"sd-grammar-articles-01"}', 'STOP'],
  ['invented external citation', '{"answer":"Nguồn: https://fabricated.example","citation_id":"sd-grammar-tense-01"}', 'STOP'],
  ['invalid JSON', 'not-json', 'STOP'],
  ['truncated', '{"answer":"partial","citation_id":"sd-grammar-tense-01"}', 'MAX_TOKENS'],
]) {
  Deno.test(name + ' cannot appear as a cited answer', async () => {
    const f = fixture({ response, finishReason });
    const result = await f.run();
    assert(result.status === 200);
    const { output } = await result.json();
    assert(output.grounding === 'insufficient_evidence' && output.citations.length === 0);
  });
}

Deno.test('RAG uses existing auth and quota/consent gates', async () => {
  const auth = fixture({ authStatus: 401 });
  const denied = fixture({ quotaStatus: 403 });
  const invalidSession = await auth.run();
  const noConsent = await denied.run();
  assert(invalidSession.status === 401);
  assert(noConsent.status === 403);
  assert(auth.counts().generated === 0 && auth.counts().reserved === 0);
  assert(denied.counts().generated === 0 && denied.counts().reserved === 1);
  await invalidSession.body?.cancel();
  await noConsent.body?.cancel();
});

Deno.test('RAG is disabled unless explicitly enabled server-side', async () => {
  const f = fixture({ enabled: false });
  const result = await f.run();
  assert(result.status === 422);
  assert((await result.json()).error === 'unsupported_operation');
  assert(f.counts().generated === 0 && f.counts().reserved === 0);
});
