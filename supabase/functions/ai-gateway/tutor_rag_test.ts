import { createHandler } from './handler.ts';
import { retrieveTutorNote } from './tutor_rag.ts';

function assert(condition: unknown, label = 'RAG check failed'): asserts condition {
  if (!condition) throw new Error(label);
}
const supported = 'So sánh hiện tại hoàn thành với quá khứ đơn.';
const id = 'sd-grammar-tense-01';
const learner = 'abababab-0000-4000-a000-000000000001';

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
  userId = learner,
  allowlist = learner,
  provider,
}: { authStatus?: number; quotaStatus?: number; enabled?: boolean;
      userId?: string; allowlist?: string;
      provider?: (request: Request) => Response | Promise<Response> } = {}) {
  let generated = 0;
  let reserved = 0;
  const handler = createHandler({
    env: name => ({
      SUPABASE_URL: 'https://project.example.test',
      TUTOR_RAG_TEST_USER_IDS: allowlist,
      API_TUTOR: provider ? 'fixture-deepseek-key' : undefined,
      GEMINI_API_KEY: 'fixture-gemini-key',
      SUPABASE_ANON_KEY: 'test-public',
      ENABLE_TUTOR_RAG: enabled ? 'true' : undefined,
    })[name],
    fetcher: async (input, init) => {
      const url = String(input);
      if (url.endsWith('/auth/v1/user')) {
        return Response.json({ id: userId, role: 'authenticated' }, { status: authStatus });
      }
      if (url.endsWith('/rest/v1/rpc/reserve_ai_chat_request')) {
        reserved++;
        return Response.json(quotaStatus);
      }
      generated++;
      if (provider) return provider(new Request(url, init));
      throw new Error('Extract mode must not invoke a provider');
    },
  });
  return {
    run: (text = supported, operation = 'rag_chat', claimedId?: string) => handler(new Request('https://example.test', {
      method: 'POST',
      headers: { Authorization: 'Bearer test' },
      body: JSON.stringify({
        operation,
        ...(claimedId ? { user_id: claimedId } : {}),
        request_id: '11111111-1111-4111-8111-111111111111',
        input: { text, mode: 'studydeck_materials',
          history: [{ role: 'assistant', text: 'PRIVATE_PAST_MESSAGE' }] },
      }),
    })),
    counts: () => ({ generated, reserved }),
  };
}
Deno.test('authenticated consented RAG returns one openable server excerpt without a DeepSeek key', async () => {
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
  assert(output.citations[0].excerpt === retrieveTutorNote(supported)?.sections.join(' '));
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
  assert(output.citations[0].excerpt === retrieveTutorNote(supported)?.sections.join(' '));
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

Deno.test('RAG needs an exact authenticated user ID, with malformed allowlists failing closed', async () => {
  for (const f of [
    fixture({ userId: 'abababab-0000-4000-a000-000000000002' }),
    fixture({ allowlist: '' }),
    fixture({ allowlist: learner + ',oops' }),
    fixture({ allowlist: learner.slice(0, -1) }),
    fixture({ allowlist: '*' }),
  ]) {
    const rd = await f.run();
    assert(rd.status === 422 && (await rd.json()).error === 'unsupported_operation');
    assert(f.counts().generated === 0 && f.counts().reserved === 0);
  }
});

function completion(content: unknown, finish_reason = 'stop') {
  return Response.json({ choices: [{
    finish_reason, message: { content: JSON.stringify(content) },
  }] });
}

Deno.test('allowlisted canonical question selects exact approved excerpts with a real local citation', async () => {
  const f = fixture({ provider: async request => {
    assert(request.url === 'https://api.deepseek.com/chat/completions');
    assert(request.headers.get('Authorization') === 'Bearer fixture-deepseek-key');
    const raw = await request.text();
    assert(!raw.includes('PRIVATE_PAST_MESSAGE') && !raw.includes(learner));
    assert(!raw.includes(supported) && !raw.includes('fixture-deepseek-key'));
    const body = JSON.parse(raw);
    assert(body.model === 'deepseek-flash' && body.thinking.type === 'disabled');
    assert(body.response_format.type === 'json_object' && body.stream === false);
    assert(JSON.parse(body.messages[1].content).question === 'Compare Present Perfect and Past Simple.');
    return completion({ source_id: id, sections: [2, 1] });
  }});
  const result = await f.run();
  const {output} = await result.json();
  assert(result.status === 200 && f.counts().generated === 1 && f.counts().reserved === 1);
  assert(output.text === 'Trích nguyên văn từ học liệu StudyDeck:\n\n' +
    retrieveTutorNote(supported)?.sections.join('\n\n'));
  assert(output.citations[0].id === id && output.citations[0].revision === 1);
});

Deno.test('valid citation with incomplete coverage, incorrect citation, prose or outage falls back', async () => {
  for (const provider of [
    () => completion({ source_id: id, sections: [1] }),
    () => completion({ source_id: 'sd-grammar-articles-01', sections: [1, 2] }),
    () => completion({ source_id: id, sections: [1, 2], answer: 'unsupported prose' }),
    () => completion({ source_id: id, sections: [1, 1] }),
    () => completion({ source_id: id, sections: [1, 3] }),
    () => completion({ source_id: id, sections: [1, 2] }, 'length'),
    () => Response.json({}, { status: 429 }),
    () => new Response('{not json'),
    () => { throw new TypeError('network failure'); },
  ]) {
    const f = fixture({ provider });
    const result = await f.run();
    const { output } = await result.json();
    assert(result.status === 200 && f.counts().generated === 1);
    assert(output.text.includes('Đây là đoạn học liệu liên quan'));
    assert(output.citations[0].id === id);
  }
});

Deno.test('no hit, multi-hit, mixed or non-canonical prompts never reach DeepSeek', async () => {
  const f = fixture({ provider: () => completion({ source_id: id, sections: [1, 2] }) });
  for (const question of [
    'Đáp án Reading?',
    'So sánh Past Simple và borrow.',
    'So sánh hiện tại hoàn thành với quá khứ đơn và núi cao nhất?',
    'So sánh hiện tại hoàn thành với quá khứ đơn. 東京',
    'Tôi dùng Past Simple lúc nào?',
  ]) {
    const r = await f.run(question);
    assert(r.status === 200);
    await r.body?.cancel();
  }
  assert(f.counts().generated === 0 && f.counts().reserved === 5);
});

Deno.test('Gemini ordinary chat unaffected for non-test accounts even with RAG flag and secret', async () => {
  const f = fixture({ userId: 'abababab-0000-4000-a000-000000000002', provider: async request => {
    assert(request.url.startsWith('https://generativelanguage.googleapis.com/'));
    assert(request.headers.get('x-goog-api-key') === 'fixture-gemini-key');
    assert(request.headers.get('Authorization') === null);
    const input = await request.json();
    assert(input.contents[1].parts[0].text === supported);
    return Response.json({ candidates: [{ finishReason: 'STOP', content: { parts: [{ text: 'ordinary reply' }] } }] });
  }});
  const r = await f.run(supported, 'chat');
  assert(r.status === 200 && (await r.json()).output.text === 'ordinary reply');
  assert(f.counts().generated === 1 && f.counts().reserved === 1);
});

Deno.test('client-supplied allowlisted ID cannot override the verified Auth user', async () => {
  const f = fixture({ userId: 'abababab-0000-4000-a000-000000000002' });
  const r = await f.run(supported, 'rag_chat', learner);
  assert(r.status === 422 && f.counts().reserved === 0 && f.counts().generated === 0);
});
