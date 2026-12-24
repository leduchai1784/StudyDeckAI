import { type PlanSnapshot, type PlanLesson, proposePlan } from './plan_proposal.ts';
import parity from './plan_parity.synthetic.json' with { type: 'json' };

const assert = (ok: unknown, label = 'contract') => {
  if (!ok) throw new Error(label);
};
const lesson = (id: string, minutes: number, order: number, skill = 'grammar'): PlanLesson =>
  ({ id, title: 'private-catalog-title-' + id, minutes, order, skill });
const snapshot = (overrides: Partial<PlanSnapshot> = {}): PlanSnapshot => ({
  budgetMinutes: 15, dueCards: 2, preferredSkills: [], completedIds: [],
  catalog: [lesson('actual-a', 6, 1), lesson('actual-b', 5, 2), lesson('actual-c', 5, 3)],
  ...overrides,
});
const keys = (name: string) => name === 'GEMINI_API_KEY' ? 'fixture-secret' : undefined;
const approved = { enabled: true, permitProviderCall: true, env: keys };
const reply = (payload: unknown, reason = 'STOP') => Response.json({
  candidates: [{ finishReason: reason, content: { parts: [{ text: JSON.stringify(payload) }] } }],
});
function mock(payload: unknown, reason = 'STOP') {
  let calls = 0;
  let body: unknown;
  const fetcher: typeof fetch = async (input, init) => {
    calls++;
    assert(String(input) === 'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent');
    assert(new Headers(init?.headers).get('x-goog-api-key') === 'fixture-secret');
    assert(init?.redirect === 'error' && init?.method === 'POST');
    const request = JSON.parse(String(init?.body));
    body = JSON.parse(request.contents[0].parts[0].text);
    assert(!JSON.stringify(request).includes('private-catalog-title'));
    assert(!JSON.stringify(request).includes('actual-'));
    assert(!JSON.stringify(request).includes('fixture-secret'));
    return reply(payload, reason);
  };
  return { fetcher, count: () => calls, body: () => body };
}
const ids = (a: readonly string[]) => a.join(',');

Deno.test('default-off and missing trusted provider permission never call Gemini', async () => {
  const m = mock({ lesson_slots: ['s1', 's2'] });
  for (const [options, expected] of [[{}, 'disabled'], [{ enabled: true }, 'provider_not_authorized']] as const) {
    const p = await proposePlan(snapshot(), { ...options, env: keys, fetcher: m.fetcher });
    assert(p.source === 'rule' && p.reason === expected && ids(p.lessonIds) === 'actual-a');
    assert(p.reviewMinutes === 5 && p.usedMinutes === 11 && p.remainingMinutes === 4);
  }
  assert(m.count() === 0);
});

Deno.test('valid alternative Gemini subset materializes real trusted IDs and budget', async () => {
  const m = mock({ lesson_slots: ['s1', 's2'] });
  const p = await proposePlan(snapshot(), { ...approved, fetcher: m.fetcher });
  assert(m.count() === 1 && p.source === 'gemini' && p.reason === 'model_selected');
  assert(ids(p.lessonIds) === 'actual-b,actual-c' && p.usedMinutes === 15 && p.remainingMinutes === 0);
  assert(Object.isFrozen(p) && Object.isFrozen(p.lessonIds));
  assert(JSON.stringify(m.body()) === JSON.stringify({
    remaining_minutes: 10,
    candidates: [{ slot: 's0', skill: 'grammar', minutes: 6 }, { slot: 's1', skill: 'grammar', minutes: 5 }, { slot: 's2', skill: 'grammar', minutes: 5 }],
  }));
});

Deno.test('unknown IDs, direct real IDs, duplicate, reversed order and overbudget are rejected whole', async () => {
  for (const slots of [['s9'], ['actual-a'], ['s1', 's1'], ['s2', 's1'], ['s0', 's1'], ['s01'], ['s-1'], [], [1]]) {
    const m = mock({ lesson_slots: slots });
    const p = await proposePlan(snapshot(), { ...approved, fetcher: m.fetcher });
    assert(m.count() === 1 && p.source === 'rule' && p.reason === 'invalid_response', JSON.stringify(slots));
    assert(ids(p.lessonIds) === 'actual-a' && p.remainingMinutes === 4);
  }
});

Deno.test('provider cannot set title, durations, scores, account or write actions', async () => {
  for (const extra of [{ duration: 1 }, { mastery: 100 }, { user_id: 'forge' }, { action: 'save' }, { title: 'forged' }]) {
    const m = mock({ lesson_slots: ['s1'], ...extra });
    const p = await proposePlan(snapshot(), { ...approved, fetcher: m.fetcher });
    assert(p.reason === 'invalid_response' && ids(p.lessonIds) === 'actual-a');
  }
});

Deno.test('completed, preferred skill, conflicting duplicates and invalid duration filtered before model', async () => {
  const m = mock({ lesson_slots: ['s0'] });
  const approvedRow = lesson('actual-a', 5, 3);
  const p = await proposePlan(snapshot({
    preferredSkills: ['grammar'], completedIds: ['actual-done'],
    catalog: [lesson('actual-conflict', 5, 0), lesson('actual-conflict', 10, 0, 'reading'),
      lesson('actual-done', 1, 1), lesson('actual-other', 1, 2, 'reading'),
      approvedRow, approvedRow, lesson('actual-zero', 0, 4), lesson('actual-decimal', 2.5, 5), lesson('actual-big', 120, 6)],
  }), { ...approved, fetcher: m.fetcher });
  assert(p.source === 'gemini' && ids(p.lessonIds) === 'actual-a');
  assert(JSON.stringify(m.body()) === JSON.stringify({ remaining_minutes: 10, candidates: [{ slot: 's0', skill: 'grammar', minutes: 5 }] }));
});

Deno.test('no_data distinct from rule fallback: no eligible or no fitting; review timebox retained', async () => {
  const m = mock({ lesson_slots: ['s0'] });
  const noRows = await proposePlan(snapshot({ catalog: [] }), { ...approved, fetcher: m.fetcher });
  assert(noRows.source === 'no_data' && noRows.reason === 'no_eligible_lesson' && noRows.reviewMinutes === 5 && noRows.lessonIds.length === 0);
  const tooLong = await proposePlan(snapshot({ catalog: [lesson('actual-long', 120, 1)] }), { ...approved, fetcher: m.fetcher });
  assert(tooLong.source === 'no_data' && tooLong.reason === 'no_fitting_lesson' && tooLong.remainingMinutes === 10);
  const reviewOnly = await proposePlan(snapshot({ budgetMinutes: 5 }), { ...approved, fetcher: m.fetcher });
  assert(reviewOnly.source === 'no_data' && reviewOnly.reason === 'no_fitting_lesson' && reviewOnly.usedMinutes === 5);
  assert(m.count() === 0);
});

Deno.test('unversioned Roadmap skill labels stay outside the isolated transport contract', async () => {
  // These are distinct learner-facing priorities, not aliases for the six
  // closed transport categories. Future mapping needs an explicit contract.
  const roadmapOnly = ['cefr', 'ielts', 'ipa'];
  const unsupported = [...roadmapOnly, 'VOCABULARY', 'custom-private-label'];
  const recognized = ['grammar', 'vocabulary', 'reading', 'listening', 'speaking', 'writing'];
  const supportedRows = recognized.map((skill, i) => lesson('actual-' + skill, 1, i, skill));
  const unsupportedRows = unsupported.map((skill, i) => lesson('actual-unsupported-' + i, 1, i + 10, skill));
  const m = mock({ lesson_slots: ['s0'] });

  // Default rule behavior for existing categories does not change.
  const rule = await proposePlan(snapshot({
    budgetMinutes: 10, dueCards: 0, catalog: [...unsupportedRows, ...supportedRows],
  }), { env: keys, fetcher: m.fetcher });
  assert(rule.source === 'rule' && rule.reason === 'disabled');
  assert(ids(rule.lessonIds) === ids(supportedRows.map(row => row.id)));
  assert(rule.usedMinutes === 6 && rule.remainingMinutes === 4);

  // Even with provider authorization in this synthetic fixture, a catalog
  // of unsupported labels cannot enter transport or get an inferred alias.
  const unsupportedOnly = await proposePlan(snapshot({
    catalog: unsupportedRows,
  }), { ...approved, fetcher: m.fetcher });
  assert(unsupportedOnly.source === 'no_data' && unsupportedOnly.reason === 'no_eligible_lesson');
  assert(unsupportedOnly.reviewMinutes === 5 && unsupportedOnly.lessonIds.length === 0);

  // A Roadmap priority cannot be silently translated to broad vocabulary or
  // listening when mixed with presently recognized catalog categories.
  for (const skill of unsupported) {
    const plan = await proposePlan(snapshot({
      preferredSkills: [skill], catalog: [...supportedRows, ...unsupportedRows],
    }), { ...approved, fetcher: m.fetcher });
    assert(plan.source === 'no_data' && plan.reason === 'no_eligible_lesson', skill);
    assert(plan.lessonIds.length === 0 && plan.usedMinutes === 5);
  }
  assert(m.count() === 0);
});

Deno.test('missing or unsafe configuration and candidate cap use rules without provider', async () => {
  const m = mock({ lesson_slots: ['s0'] });
  for (const env of [() => undefined, (name: string) => name === 'GEMINI_MODEL' ? '../other' : keys(name)]) {
    const p = await proposePlan(snapshot(), { ...approved, env, fetcher: m.fetcher });
    assert(p.reason === 'configuration_unavailable' && p.source === 'rule');
  }
  const large = await proposePlan(snapshot({ catalog: Array.from({ length: 61 }, (_, i) => lesson('actual-'+i, 1, i)) }), { ...approved, fetcher: m.fetcher });
  assert(large.reason === 'candidate_limit' && large.lessonIds.length === 10);
  assert(m.count() === 0);
});

Deno.test('provider HTTP failure, thrown transport and precancel return typed safe fallback', async () => {
  for (const fetcher of [async () => Response.json({ secret: 'private' }, { status: 429 }), async () => { throw new Error('private'); }]) {
    const p = await proposePlan(snapshot(), { ...approved, fetcher });
    assert(p.reason === 'provider_unavailable' && ids(p.lessonIds) === 'actual-a');
    assert(!JSON.stringify(p).includes('private'));
  }
  const m = mock({ lesson_slots: ['s1'] });
  const p = await proposePlan(snapshot(), { ...approved, fetcher: m.fetcher, signal: AbortSignal.abort() });
  assert(p.reason === 'provider_unavailable' && m.count() === 0);
});

Deno.test('truncated, malformed, oversized and unstructured provider data cannot reach caller', async () => {
  const truncated = mock({ lesson_slots: ['s1'] }, 'MAX_TOKENS');
  assert((await proposePlan(snapshot(), { ...approved, fetcher: truncated.fetcher })).reason === 'invalid_response');
  for (const fetcher of [async () => new Response('non-json'), async () => new Response('x'.repeat(17000)),
    async () => Response.json({ candidates: [{finishReason:'STOP',content:{parts:[{text:'{}'},{functionCall:{name:'save'}}]}}] }),
    async () => Response.json({ candidates: [] })]) {
    assert((await proposePlan(snapshot(), { ...approved, fetcher })).reason === 'invalid_response');
  }
});

Deno.test('candidate order stays stable on reversed input and equal published order', async () => {
  const catalog = [lesson('actual-c', 3, 2), lesson('actual-b', 2, 1), lesson('actual-a', 2, 1)];
  const m = mock({ lesson_slots: ['s0', 's1', 's2'] });
  for (const list of [catalog, [...catalog].reverse()]) {
    const p = await proposePlan(snapshot({ catalog: list }), { ...approved, fetcher: m.fetcher });
    assert(ids(p.lessonIds) === 'actual-a,actual-b,actual-c' && p.usedMinutes === 12);
  }
});

Deno.test('trusted snapshot captured before asynchronous model completion', async () => {
  const mutable = { ...lesson('actual-a', 5, 1) };
  const p = await proposePlan(snapshot({ catalog: [mutable] }), {
    ...approved, fetcher: async () => { mutable.minutes = 100; mutable.id = 'forged'; return reply({ lesson_slots: ['s0'] }); },
  });
  assert(p.source === 'gemini' && ids(p.lessonIds) === 'actual-a' && p.usedMinutes === 10);
});

Deno.test('invalid trusted budget or due count raises typed local error without provider', async () => {
  const m = mock({ lesson_slots: ['s0'] });
  for (const input of [snapshot({ budgetMinutes: 60 }), snapshot({ dueCards: -1 }), snapshot({ dueCards: NaN })]) {
    let caught = false;
    try { await proposePlan(input, { ...approved, fetcher: m.fetcher }); }
    catch (e) { caught = e instanceof RangeError && e.message === 'invalid_plan_snapshot'; }
    assert(caught);
  }
  assert(m.count() === 0);
});

for (const scenario of parity) {
  Deno.test('shared Dart validation parity: ' + scenario.name, async () => {
    const input: PlanSnapshot = scenario;
    const rule = await proposePlan(input);
    assert(ids(rule.lessonIds) === ids(scenario.ruleIds));
    const plan = await proposePlan(input, {
      ...approved, fetcher: async () => reply({ lesson_slots: scenario.slots }),
    });
    assert(ids(plan.lessonIds) === ids(scenario.modelIds));
    assert(plan.reviewMinutes === scenario.reviewMinutes && plan.usedMinutes === scenario.modelUsedMinutes);
    assert(plan.source === (scenario.slots.length ? 'gemini' : 'no_data'));
  });
}
