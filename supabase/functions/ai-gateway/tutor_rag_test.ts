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
  authStatus = 200,
  quotaStatus = 200,
  enabled = true,
  projectUrl = 'https://stagingsupabase12345.supabase.co',
  expectedUrl,
}: { authStatus?: number; quotaStatus?: number; enabled?: boolean;
      projectUrl?: string; expectedUrl?: string } = {}) {
  let generated = 0;
  let reserved = 0;
  const handler = createHandler({
    env: name => ({
      SUPABASE_URL: projectUrl,
      TUTOR_RAG_STAGING_URL: expectedUrl ?? projectUrl,
      SUPABASE_ANON_KEY: 'test-public',
      ENABLE_TUTOR_RAG: enabled ? 'true' : undefined,
    })[name],
    fetcher: async (input, _init) => {
      const url = String(input);
      if (url.endsWith('/auth/v1/user')) {
        return Response.json({ id: 'learner', role: 'authenticated' }, { status: authStatus });
      }
      if (url.endsWith('/rest/v1/rpc/reserve_ai_chat_request')) {
        reserved++;
        return Response.json(quotaStatus);
      }
      generated++;
      throw new Error('Extract mode must not invoke a provider');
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
Deno.test('authenticated consented RAG returns one openable server excerpt without a Gemini key', async () => {
  const f = fixture();
  const result = await f.run();
  assert(result.status === 200);
  const { output } = await result.json();
  assert(output.grounding === 'reference_used');
  assert(output.text.includes('Đây là đoạn học liệu liên quan.'));
  assert(output.text.includes('không xác nhận toàn bộ câu hỏi'));
  assert(output.citations.length === 1);
  assert(output.citations[0].id === id);
  assert(output.citations[0].title === 'Present Perfect và Past Simple');
  assert(output.citations[0].revision === 1);
  assert(output.citations[0].excerpt === retrieveTutorNote(supported)?.passage);
  assert(f.counts().generated === 0 && f.counts().reserved === 1);
});

Deno.test('unknown topic abstains without invoking Gemini', async () => {
  const f = fixture();
  const result = await f.run('Tra đáp án bài IELTS của tôi.');
  assert(result.status === 200);
  const { output } = await result.json();
  assert(output.grounding === 'insufficient_evidence' && output.citations.length === 0);
  assert(f.counts().generated === 0);
});

Deno.test('a mixed prompt receives only related material, not a generated full answer', async () => {
  const f = fixture();
  const response = await f.run('Dùng Past Simple thế nào và đỉnh Phú Sĩ cao bao nhiêu?');
  assert(response.status === 200);
  const { output } = await response.json();
  assert(output.grounding === 'reference_used');
  assert(output.text.includes('không xác nhận toàn bộ câu hỏi'));
  assert(!output.text.includes('Phú Sĩ'));
  assert(output.citations.length === 1);
  assert(output.citations[0].excerpt === retrieveTutorNote(supported)?.passage);
  assert(f.counts().generated === 0 && f.counts().reserved === 1);
});

Deno.test('multiple candidate notes abstain rather than select an arbitrary source', async () => {
  const f = fixture();
  const response = await f.run('So sánh Past Simple, mạo từ và borrow.');
  assert(response.status === 200);
  const { output } = await response.json();
  assert(output.grounding === 'insufficient_evidence' && output.citations.length === 0);
  assert(f.counts().generated === 0 && f.counts().reserved === 1);
});

Deno.test('RAG uses existing auth and quota/consent gates', async () => {
  const auth = fixture({ authStatus: 401 });
  const denied = fixture({ quotaStatus: 403 });
  const limited = fixture({ quotaStatus: 429 });
  const duplicate = fixture({ quotaStatus: 409 });
  const invalidSession = await auth.run();
  const noConsent = await denied.run();
  assert(invalidSession.status === 401);
  assert(noConsent.status === 403);
  assert(auth.counts().generated === 0 && auth.counts().reserved === 0);
  assert(denied.counts().generated === 0 && denied.counts().reserved === 1);
  for (const [f, status] of [[limited, 429], [duplicate, 409]] as const) {
    const blocked = await f.run();
    assert(blocked.status === status);
    assert(f.counts().generated === 0 && f.counts().reserved === 1);
    await blocked.body?.cancel();
  }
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

Deno.test('RAG cannot activate with a mismatched project or on production', async () => {
  for (const f of [
    fixture({ expectedUrl: 'https://differentproject1234.supabase.co' }),
    fixture({ expectedUrl: '' }),
    fixture({ projectUrl: 'https://sxrbxlsuuqidjrpgzxwb.supabase.co' }),
  ]) {
    assert((await f.run()).status === 422);
    assert(f.counts().generated === 0 && f.counts().reserved === 0);
  }
});
