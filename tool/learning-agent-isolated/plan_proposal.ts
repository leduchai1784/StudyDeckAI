// Isolated, read-only proposal adapter. No HTTP route, storage or mutation.
// The caller MUST supply session-scoped, already approved/openable catalog
// and validated consent/entitlements. This is not an authentication boundary.
export type PlanLesson = Readonly<{
  id: string; title: string; skill: string; minutes: number; order: number;
}>;
export type PlanSnapshot = Readonly<{
  budgetMinutes: number; catalog: readonly PlanLesson[];
  preferredSkills: readonly string[]; completedIds: readonly string[];
  dueCards: number;
}>;
export type Proposal = Readonly<{
  source: 'gemini' | 'rule' | 'no_data';
  reason: 'model_selected' | 'disabled' | 'provider_not_authorized' |
    'configuration_unavailable' | 'provider_unavailable' | 'invalid_response' |
    'candidate_limit' | 'no_eligible_lesson' | 'no_fitting_lesson';
  budgetMinutes: number; reviewMinutes: number; lessonIds: readonly string[];
  usedMinutes: number; remainingMinutes: number;
}>;
type Options = {
  enabled?: boolean;
  // An already authorized trusted caller must separately opt into one call.
  // Never bind these options or env directly to HTTP request JSON.
  permitProviderCall?: boolean;
  env?: (name: string) => string | undefined;
  fetcher?: typeof fetch;
  signal?: AbortSignal;
};
const budgets = new Set([5, 10, 15, 30]);
const skills = new Set(['grammar', 'vocabulary', 'reading', 'listening', 'speaking', 'writing']);
const maxLessons = 30;
const maxModelCandidates = 60;
const record = (v: unknown): v is Record<string, unknown> =>
  !!v && typeof v === 'object' && !Array.isArray(v);

// Equivalent constraints to StudyPlanService.validateDraft (#91). There is
// no new eligibility inference. In particular, do not turn a timebox into
// an estimated lesson duration or a planned prerequisite into completion.
function eligible(snapshot: PlanSnapshot): PlanLesson[] {
  const unique = new Map<string, PlanLesson>();
  const conflicts = new Set<string>();
  const preferred = new Set(snapshot.preferredSkills);
  const completed = new Set(snapshot.completedIds);
  for (const row of snapshot.catalog) {
    const lesson = { ...row }; // Stable values across the asynchronous call.
    const prior = unique.get(lesson.id);
    if (!prior) unique.set(lesson.id, lesson);
    else if (prior.title !== lesson.title || prior.skill !== lesson.skill ||
      prior.minutes !== lesson.minutes || prior.order !== lesson.order) conflicts.add(lesson.id);
  }
  return [...unique.values()].filter(lesson =>
    !conflicts.has(lesson.id) && lesson.id.length > 0 && lesson.id === lesson.id.trim() &&
    lesson.title.trim().length > 0 && skills.has(lesson.skill) &&
    Number.isInteger(lesson.minutes) && lesson.minutes > 0 &&
    Number.isSafeInteger(lesson.order) && !completed.has(lesson.id) &&
    (!preferred.size || preferred.has(lesson.skill))
  ).sort((a, b) => a.order - b.order || (a.id < b.id ? -1 : a.id > b.id ? 1 : 0));
}
function materialize(
  candidates: readonly PlanLesson[], indexes: readonly number[], budget: number, review: number,
  source: Proposal['source'], reason: Proposal['reason'],
): Proposal | undefined {
  let used = review;
  let previous = -1;
  const ids: string[] = [];
  if (indexes.length > maxLessons) return;
  for (const index of indexes) {
    // Strict increasing order also rules out duplicate IDs.
    if (!Number.isInteger(index) || index <= previous || !candidates[index]) return;
    const row = candidates[index];
    used += row.minutes;
    if (used > budget) return;
    ids.push(row.id);
    previous = index;
  }
  return Object.freeze({
    source, reason, budgetMinutes: budget, reviewMinutes: review,
    lessonIds: Object.freeze(ids), usedMinutes: used, remainingMinutes: budget - used,
  });
}
async function readBounded(body: ReadableStream<Uint8Array> | null, signal: AbortSignal): Promise<unknown> {
  if (!body) throw new Error('missing_body');
  const reader = body.getReader();
  const cancel = () => { void reader.cancel().catch(() => {}); };
  signal.addEventListener('abort', cancel, { once: true });
  let size = 0;
  const decoder = new TextDecoder('utf-8', { fatal: true });
  let text = '';
  try {
    while (true) {
      if (signal.aborted) throw new Error('aborted');
      const part = await reader.read();
      if (signal.aborted) throw new Error('aborted');
      if (part.done) break;
      size += part.value.length;
      if (size > 16384) { cancel(); throw new Error('oversized'); }
      text += decoder.decode(part.value, { stream: true });
    }
    text += decoder.decode();
    return JSON.parse(text);
  } finally {
    signal.removeEventListener('abort', cancel);
    reader.releaseLock();
  }
}
function parseSelection(result: unknown, count: number): number[] | undefined {
  if (!record(result) || !Array.isArray(result.candidates) || result.candidates.length !== 1) return;
  const candidate = result.candidates[0];
  if (!record(candidate) || candidate.finishReason !== 'STOP' ||
    !record(candidate.content) || !Array.isArray(candidate.content.parts)) return;
  const parts = candidate.content.parts.filter(p => record(p) && p.thought !== true);
  if (parts.length !== 1 || !record(parts[0]) || typeof parts[0].text !== 'string' ||
    parts[0].text.length > 1024 || Object.keys(parts[0]).some(k => k !== 'text' && k !== 'thoughtSignature')) return;
  const answer = JSON.parse(parts[0].text);
  if (!record(answer) || Object.keys(answer).length !== 1 ||
    !Array.isArray(answer.lesson_slots) || answer.lesson_slots.length < 1 ||
    answer.lesson_slots.length > maxLessons) return;
  const indexes: number[] = [];
  for (const alias of answer.lesson_slots) {
    if (typeof alias !== 'string' || !/^s(?:0|[1-9][0-9]?)$/.test(alias)) return;
    const index = Number(alias.slice(1));
    if (index >= count) return;
    indexes.push(index);
  }
  return indexes;
}
export async function proposePlan(snapshot: PlanSnapshot, {
  enabled = false, permitProviderCall = false, env = () => undefined,
  fetcher = fetch, signal: callerSignal,
}: Options = {}): Promise<Proposal> {
  const budget = snapshot.budgetMinutes;
  if (!budgets.has(budget) || !Number.isSafeInteger(snapshot.dueCards) || snapshot.dueCards < 0)
    throw new RangeError('invalid_plan_snapshot');
  const review = snapshot.dueCards > 0 ? 5 : 0;
  const all = eligible(snapshot);
  // Only individually fitting candidates are even transmitted to the model.
  const candidates = all.filter(row => row.minutes <= budget - review);
  const chosen: number[] = [];
  let remaining = budget - review;
  for (const [index, row] of candidates.entries()) {
    if (row.minutes <= remaining) { chosen.push(index); remaining -= row.minutes; }
  }
  const fallback = (reason: Proposal['reason']): Proposal =>
    materialize(candidates, chosen, budget, review, candidates.length ? 'rule' : 'no_data', reason)!;
  if (!all.length) return fallback('no_eligible_lesson');
  if (!candidates.length) return fallback('no_fitting_lesson');
  if (!enabled) return fallback('disabled');
  if (!permitProviderCall) return fallback('provider_not_authorized');
  if (candidates.length > maxModelCandidates) return fallback('candidate_limit');
  if (callerSignal?.aborted) return fallback('provider_unavailable');
  const key = env('GEMINI_API_KEY')?.trim();
  const model = env('GEMINI_MODEL') ?? 'gemini-3.5-flash-lite';
  if (!key || !/^gemini-[a-z0-9.-]{1,64}$/.test(model)) return fallback('configuration_unavailable');
  // Slot aliases are ephemeral and internal real IDs, titles, progress records,
  // free-form learner input, consent and account details never leave the app.
  const promptInput = {
    remaining_minutes: budget - review,
    candidates: candidates.map((row, index) => ({ slot: 's' + index, skill: row.skill, minutes: row.minutes })),
  };
  const timeout = AbortSignal.timeout(4500);
  const signal = callerSignal ? AbortSignal.any([callerSignal, timeout]) : timeout;
  try {
    const response = await fetcher(`https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`, {
      method: 'POST', redirect: 'error', signal,
      headers: { 'Content-Type': 'application/json', 'x-goog-api-key': key },
      body: JSON.stringify({
        systemInstruction: { parts: [{ text: 'Choose a useful study-plan subset from the supplied slots and skills. Preserve listed order; never exceed remaining_minutes or repeat a slot. Do not invent durations, scores, content or write actions. Return only one JSON object with lesson_slots array of selected slot strings. Choose at least one slot if possible.' }] },
        contents: [{ role: 'user', parts: [{ text: JSON.stringify(promptInput) }] }],
        generationConfig: { temperature: 0, maxOutputTokens: 512, responseMimeType: 'application/json' },
      }),
    });
    if (!response.ok) { await response.body?.cancel(); return fallback('provider_unavailable'); }
    let selection: number[] | undefined;
    try { selection = parseSelection(await readBounded(response.body, signal), candidates.length); }
    catch { return fallback(signal.aborted ? 'provider_unavailable' : 'invalid_response'); }
    if (signal.aborted) return fallback('provider_unavailable');
    const result = selection && materialize(candidates, selection, budget, review, 'gemini', 'model_selected');
    return result || fallback('invalid_response');
  } catch { return fallback('provider_unavailable'); }
}
