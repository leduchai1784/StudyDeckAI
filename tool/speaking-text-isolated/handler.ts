// Default-off, in-process boundary for formative feedback on typed text.
// No listener, network, secrets, storage, or audio assessment in this module.
export const version = "speaking-typed-content-v2";
export const criteria = ["relevance", "organization", "vocabulary", "grammar"] as const;
export type Criterion = typeof criteria[number];
export type Fields = Record<string, unknown>;
export type Part = "part1" | "part2" | "part3";

export type Binding = Readonly<{
  version: typeof version;
  requestId: string;
  promptId: string;
  part: Part;
  digest: string;
  sourceDigest: string;
}>;
export type Grant = Readonly<{
  owner: string;
  generation: string;
  enabled: boolean;
  approved: boolean;
  authenticated: boolean;
  expiresAt: number;
  model: string;
  // The fixture grant is scoped to one exact reviewed prompt snapshot.
  promptId: string;
  part: Part;
  sourceDigest: string;
}>;
export type Attempt = Binding & Readonly<{
  owner: string;
  generation: string;
  model: string;
  consentVersion: "typed-review-local-fixture-v2";
}>;
export type Prompt = Readonly<{
  id: string;
  part: Part;
  question: string;
  cuePoints: readonly string[];
  approved: boolean;
}>;
export type ReviewInput = Binding & Readonly<{
  model: string;
  prompt: Prompt;
  typedAnswer: string;
}>;
export type ReviewRow = Readonly<{
  criterion: Criterion;
  score: number;
  excerpt: string;
  feedback: string;
}>;
export type Review = Binding & Readonly<{
  modality: "typed_text";
  kind: "formative_content";
  criteria: readonly ReviewRow[];
}>;
export interface Dependencies {
  enabled?: boolean;
  current(): Grant | null;
  consented(attempt: Attempt): boolean;
  // Trusted, reviewed catalogue lookup; never accept prompt/cue text from caller.
  resolvePrompt(promptId: string, part: Part, signal: AbortSignal): Promise<Prompt | null>;
  // Atomic owner+global quota, consent and grant recheck, request/digest replay guard.
  reserve(attempt: Attempt, signal: AbortSignal):
    Promise<"reserved" | "denied" | "replay" | "quota">;
  review(input: ReviewInput, signal: AbortSignal): Promise<Uint8Array>;
  // Independent, calibrated check of criterion/score/quote and actual prompt.
  // Echoing the provider's claim or merely matching quoted strings is not enough.
  corroborate(input: ReviewInput, result: Review, signal: AbortSignal): Promise<boolean>;
}

export function exact(value: unknown, keys: readonly string[]): value is Fields {
  return !!value && typeof value === "object" && !Array.isArray(value) &&
    Object.keys(value).length === keys.length &&
    keys.every((key) => Object.hasOwn(value, key));
}

export async function sha256(value: string): Promise<string> {
  const bytes = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return [...new Uint8Array(bytes)].map((v) => v.toString(16).padStart(2, "0")).join("");
}
// The client submits only this source digest, never the question/cue text.
// Hash the immutable source projection, not mutable UI hints or sample answers.
export function sourceDigest(prompt: Pick<Prompt, "id" | "part" | "question" | "cuePoints">): Promise<string> {
  return sha256(JSON.stringify([prompt.id, prompt.part, prompt.question, [...prompt.cuePoints]]));
}

function canonical(value: unknown, min: number, max: number): value is string {
  return typeof value === "string" && value.length >= min &&
    value.length <= max && value.trim() === value && [...value].every((character) => {
      const u = character.charCodeAt(0);
      return u >= 32 || u === 9 || u === 10 || u === 13;
    });
}
function part(value: unknown): value is Part {
  return value === "part1" || value === "part2" || value === "part3";
}
function parse(bytes: Uint8Array, cap: number): unknown {
  if (!(bytes instanceof Uint8Array) || !bytes.length || bytes.length > cap) throw Error();
  return JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(bytes));
}

function validReview(value: unknown, binding: Binding, answer: string): value is Review {
  if (!exact(value, [...Object.keys(binding), "modality", "kind", "criteria"]) ||
    Object.entries(binding).some(([key, val]) => value[key] !== val) ||
    value.modality !== "typed_text" || value.kind !== "formative_content" ||
    !Array.isArray(value.criteria) || value.criteria.length !== criteria.length) return false;
  for (const [index, criterion] of criteria.entries()) {
    const row = value.criteria[index];
    if (!exact(row, ["criterion", "score", "excerpt", "feedback"]) ||
      row.criterion !== criterion ||
      typeof row.score !== "number" || !Number.isInteger(row.score) ||
      row.score < 0 || row.score > 2 ||
      !canonical(row.excerpt, 8, 300) || !answer.includes(row.excerpt) ||
      !canonical(row.feedback, 8, 500)) return false;
  }
  return true;
}

const missing = Object.freeze({ status: 200, body: Object.freeze({ status: "unassessed" }) });
const denied = Object.freeze({ status: 403, body: Object.freeze({ status: "unavailable" }) });
const quota = Object.freeze({ status: 429, body: Object.freeze({ status: "quota" }) });

export function createSpeakingTextHandler(dep?: Dependencies) {
  return async function handle(bytes: Uint8Array, cancelled: AbortSignal): Promise<{
    status: number;
    body: Fields;
  }> {
    if (dep?.enabled !== true || cancelled.aborted) return denied;
    const signal = AbortSignal.any([cancelled, AbortSignal.timeout(15000)]);
    const stop = Promise.withResolvers<typeof denied>();
    const abort = () => stop.resolve(denied);
    signal.addEventListener("abort", abort, { once: true });
    async function run(d: Dependencies) {
      const original = d.current();
      if (!original) return denied;
      const { owner, generation, model, expiresAt, promptId: approvedPromptId,
        part: approvedPart, sourceDigest: approvedSourceDigest } = original;
      function live(attempt?: Attempt) {
        const now = Date.now();
        const grant = d.current();
        return !signal.aborted && d.enabled === true &&
          grant?.enabled === true && grant.authenticated === true &&
          grant.approved === true && grant.owner === owner &&
          canonical(owner, 1, 160) && grant.generation === generation &&
          canonical(generation, 1, 160) && grant.model === model &&
          /^gemini-[a-z0-9.-]{1,64}$/.test(model) &&
          grant.promptId === approvedPromptId && canonical(approvedPromptId, 1, 160) &&
          grant.part === approvedPart && part(approvedPart) &&
          grant.sourceDigest === approvedSourceDigest && /^[a-f0-9]{64}$/.test(approvedSourceDigest) &&
          grant.expiresAt === expiresAt && Number.isSafeInteger(expiresAt) &&
          expiresAt > now && expiresAt - now <= 24 * 60 * 60 * 1000 &&
          (!attempt || (attempt.promptId === approvedPromptId && attempt.part === approvedPart &&
            attempt.sourceDigest === approvedSourceDigest && d.consented(attempt) === true));
      }
      if (!live() || typeof d.corroborate !== "function") return denied;
      const input = parse(bytes, 32768);
      if (!exact(input, ["version", "requestId", "promptId", "part", "digest",
        "sourceDigest", "typedAnswer", "consent", "consentVersion"]) ||
        input.version !== version ||
        typeof input.requestId !== "string" || !/^[a-f0-9]{32}$/.test(input.requestId) ||
        !canonical(input.promptId, 1, 160) || !part(input.part) ||
        typeof input.digest !== "string" || !/^[a-f0-9]{64}$/.test(input.digest) ||
        typeof input.sourceDigest !== "string" || !/^[a-f0-9]{64}$/.test(input.sourceDigest) ||
        !canonical(input.typedAnswer, 24, 4000) ||
        (input.typedAnswer.match(/[A-Za-z]+(?:['’][A-Za-z]+)*/g) ?? []).length < 8 ||
        input.consent !== true || input.consentVersion !== "typed-review-local-fixture-v2") return missing;
      const binding: Binding = Object.freeze({
        version, requestId: input.requestId, promptId: input.promptId,
        part: input.part, digest: input.digest, sourceDigest: input.sourceDigest,
      });
      const attempt: Attempt = Object.freeze({
        ...binding, owner, generation, model,
        consentVersion: "typed-review-local-fixture-v2",
      });
      if (!live(attempt)) return denied;
      const answer = input.typedAnswer;
      if (await sha256(answer) !== binding.digest) return missing;
      if (!live(attempt)) return denied;
      const prompt = await d.resolvePrompt(binding.promptId, binding.part, signal);
      if (!live(attempt)) return denied;
      if (!prompt || prompt.approved !== true ||
        prompt.id !== binding.promptId || prompt.part !== binding.part ||
        !canonical(prompt.question, 1, 2000) ||
        !Array.isArray(prompt.cuePoints) || prompt.cuePoints.length > 12 ||
        !prompt.cuePoints.every((point) => canonical(point, 1, 500)) ||
        (prompt.part === "part2" && prompt.cuePoints.length === 0)) return missing;
      const trustedPrompt = Object.freeze({
        id: prompt.id, part: prompt.part, approved: true,
        question: prompt.question, cuePoints: Object.freeze([...prompt.cuePoints]),
      });
      // A reused ID or edited cue cannot assess an old answer, even if the
      // current resolver says approved. Freeze before awaiting the hash.
      if (await sourceDigest(trustedPrompt) !== binding.sourceDigest) return missing;
      if (!live(attempt)) return denied;
      const reviewInput: ReviewInput = Object.freeze({
        ...binding, typedAnswer: answer, prompt: trustedPrompt, model,
      });
      const reserved = await d.reserve(attempt, signal);
      if (!live(attempt)) return denied;
      if (reserved === "quota") return quota;
      if (reserved !== "reserved") return denied;
      const raw = await d.review(reviewInput, signal);
      if (!live(attempt)) return denied;
      const result = parse(raw, 16384);
      if (!validReview(result, binding, answer)) return missing;
      const checked = await d.corroborate(reviewInput, structuredClone(result), signal);
      if (!live(attempt)) return denied;
      return checked === true ? { status: 200, body: { output: result } } : missing;
    }
    try {
      return await Promise.race([run(dep), stop.promise]);
    } catch {
      return missing;
    } finally {
      signal.removeEventListener("abort", abort);
    }
  };
}
