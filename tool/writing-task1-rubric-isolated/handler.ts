// Isolated Task 1 original bar-chart contract. No listener, live flag,
// environment, persistence, external calls, or ordinary chat fallback.
export const version = "studydeck-writing-task1-bar-v1";
export const promptId = "studydeck-original-task1-community-visits-v1";
// Canonical prompt/chart projection from the authored #398 candidate; source
// changes require a reviewed new version rather than silently scoring a chart.
export const originalChartDigest = "09254c0902d71b4c71e3bde1a76d6b17dd71595e3f52933f20582a235f249230";
export const criteria = ["task_achievement", "coherence", "lexical", "grammar"] as const;
export type Fields = Record<string, unknown>;
type Criterion = typeof criteria[number];
export type Chart = Readonly<{
  promptId: string;
  promptText: string;
  title: string;
  unit: string;
  maximum: number;
  points: readonly Readonly<{ label: string; value: number }>[];
}>;
type Binding = Readonly<{
  version: typeof version;
  requestId: string;
  promptId: string;
  chartDigest: string;
  essayDigest: string;
}>;
export type Grant = Readonly<{
  owner: string;
  generation: string;
  enabled: boolean;
  approved: boolean;
  authenticated: boolean;
  expiresAt: number;
  model: string;
}>;
type Attempt = Binding & Readonly<{
  owner: string;
  generation: string;
  model: string;
  consentVersion: "task1-local-fixture-v1";
}>;
export type ReviewInput = Binding & Readonly<{
  model: string;
  essay: string;
  chart: Chart;
}>;
type CriterionRow = Readonly<{
  criterion: Criterion;
  score: number;
  excerpt: string;
  feedback: string;
}>;
export type Claim = Readonly<{
  kind: "value" | "difference" | "highest" | "lowest";
  left: string;
  right: string | null;
  chartDerived: number;
  excerpt: string;
}>;
export type Review = Binding & Readonly<{
  kind: "practice_estimate";
  taskType: "task1_bar";
  criteria: readonly CriterionRow[];
  chartClaims: readonly Claim[];
}>;
export interface Dependencies {
  enabled?: boolean;
  current(): Grant | null;
  consented(attempt: Attempt): boolean;
  // Host loads approved authored exact chart from trusted manifest. A generic
  // downloaded image or user-supplied data is never accepted.
  resolveChart(id: string, signal: AbortSignal): Promise<Chart | null>;
  reserve(attempt: Attempt, signal: AbortSignal): Promise<"reserved" | "quota" | "replay" | "denied">;
  review(input: ReviewInput, signal: AbortSignal): Promise<Uint8Array>;
  // Independent calibrated assessment of chart claim semantics, overall task,
  // language, evidence and score. Arithmetic checks do not prove an essay
  // made or correctly expressed the extracted claim.
  corroborate(input: ReviewInput, review: Review, signal: AbortSignal): Promise<boolean>;
}

function exact(value: unknown, keys: readonly string[]): value is Fields {
  return !!value && typeof value === "object" && !Array.isArray(value) &&
    Object.keys(value).length === keys.length &&
    keys.every((key) => Object.hasOwn(value, key));
}
function canonical(value: unknown, min: number, max: number): value is string {
  return typeof value === "string" && value.length >= min &&
    value.length <= max && value.trim() === value && [...value].every((character) => {
      const code = character.charCodeAt(0);
      return code >= 32 || code === 9 || code === 10 || code === 13;
    });
}
export async function digest(value: string): Promise<string> {
  const bytes = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return [...new Uint8Array(bytes)].map((v) => v.toString(16).padStart(2, "0")).join("");
}
export function chartJson(chart: Chart): string {
  // Explicit key order shared with app adapter. No arbitrary chart properties.
  return JSON.stringify({
    promptId: chart.promptId, promptText: chart.promptText,
    title: chart.title, unit: chart.unit, maximum: chart.maximum,
    points: chart.points.map((point) => ({ label: point.label, value: point.value })),
  });
}
function parse(bytes: Uint8Array, cap: number): unknown {
  if (!(bytes instanceof Uint8Array) || !bytes.length || bytes.length > cap) throw Error();
  return JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(bytes));
}
function validChart(chart: unknown): chart is Chart {
  if (!exact(chart, ["promptId", "promptText", "title", "unit", "maximum", "points"]) ||
    chart.promptId !== promptId || !canonical(chart.promptText, 1, 3000) ||
    !canonical(chart.title, 1, 300) || !canonical(chart.unit, 1, 40) ||
    typeof chart.maximum !== "number" || !Number.isSafeInteger(chart.maximum) ||
    chart.maximum <= 0 || chart.maximum > 1000000 ||
    !Array.isArray(chart.points) || chart.points.length !== 6) return false;
  const labels = new Set<string>();
  for (const row of chart.points) {
    if (!exact(row, ["label", "value"]) || !canonical(row.label, 1, 40) ||
      labels.has(row.label) || typeof row.value !== "number" ||
      !Number.isSafeInteger(row.value) || row.value < 0 || row.value > chart.maximum) return false;
    labels.add(row.label);
  }
  return true;
}
function validClaim(claim: unknown, chart: Chart, essay: string): claim is Claim {
  if (!exact(claim, ["kind", "left", "right", "chartDerived", "excerpt"]) ||
    !canonical(claim.left, 1, 40) || !canonical(claim.excerpt, 8, 300) ||
    !essay.includes(claim.excerpt) || typeof claim.chartDerived !== "number" ||
    !Number.isSafeInteger(claim.chartDerived)) return false;
  const left = chart.points.find((point) => point.label === claim.left);
  if (!left) return false;
  if (claim.kind === "difference") {
    if (!canonical(claim.right, 1, 40) || claim.right === claim.left) return false;
    const right = chart.points.find((point) => point.label === claim.right);
    return !!right && left.value - right.value === claim.chartDerived;
  }
  if (claim.right !== null || claim.chartDerived !== left.value) return false;
  if (claim.kind === "value") return true;
  if (claim.kind === "highest") {
    return chart.points.every((point) => point.value <= left.value);
  }
  if (claim.kind === "lowest") {
    return chart.points.every((point) => point.value >= left.value);
  }
  return false;
}
function validReview(value: unknown, binding: Binding, chart: Chart, essay: string): value is Review {
  if (!exact(value, [...Object.keys(binding), "kind", "taskType", "criteria", "chartClaims"]) ||
    Object.entries(binding).some(([key, val]) => value[key] !== val) ||
    value.kind !== "practice_estimate" || value.taskType !== "task1_bar" ||
    !Array.isArray(value.criteria) || value.criteria.length !== criteria.length ||
    !Array.isArray(value.chartClaims) || value.chartClaims.length < 1 ||
    value.chartClaims.length > 12) return false;
  for (const [index, criterion] of criteria.entries()) {
    const row = value.criteria[index];
    if (!exact(row, ["criterion", "score", "excerpt", "feedback"]) ||
      row.criterion !== criterion || typeof row.score !== "number" ||
      !Number.isFinite(row.score) || row.score < 1 || row.score > 9 ||
      !Number.isInteger(row.score * 2) ||
      !canonical(row.excerpt, 8, 300) || !essay.includes(row.excerpt) ||
      !canonical(row.feedback, 8, 500)) return false;
  }
  const claims = new Set<string>();
  for (const claim of value.chartClaims) {
    if (!validClaim(claim, chart, essay)) return false;
    const key = JSON.stringify([claim.kind, claim.left, claim.right, claim.chartDerived, claim.excerpt]);
    if (claims.has(key)) return false;
    claims.add(key);
  }
  return true;
}

const missing = Object.freeze({ status: 200, body: Object.freeze({ status: "unassessed" }) });
const denied = Object.freeze({ status: 403, body: Object.freeze({ status: "unavailable" }) });
const quota = Object.freeze({ status: 429, body: Object.freeze({ status: "quota" }) });

export function createTask1RubricHandler(dep?: Dependencies) {
  return async function handle(bytes: Uint8Array, cancel: AbortSignal): Promise<{status: number; body: Fields}> {
    if (dep?.enabled !== true || cancel.aborted) return denied;
    const signal = AbortSignal.any([cancel, AbortSignal.timeout(30000)]);
    const stop = Promise.withResolvers<typeof denied>();
    const abort = () => stop.resolve(denied);
    signal.addEventListener("abort", abort, { once: true });
    async function run(d: Dependencies) {
      const original = d.current();
      if (!original) return denied;
      const { owner, generation, model, expiresAt } = original;
      function live(attempt?: Attempt) {
        const now = Date.now();
        const grant = d.current();
        return !signal.aborted && d.enabled === true &&
          grant?.enabled === true && grant.authenticated === true &&
          grant.approved === true && grant.owner === owner &&
          canonical(owner, 1, 160) && grant.generation === generation &&
          canonical(generation, 1, 160) && grant.model === model &&
          /^gemini-[a-z0-9.-]{1,64}$/.test(model) &&
          grant.expiresAt === expiresAt && Number.isSafeInteger(expiresAt) &&
          expiresAt > now && expiresAt - now <= 24 * 60 * 60 * 1000 &&
          (!attempt || d.consented(attempt) === true);
      }
      if (!live() || typeof d.corroborate !== "function") return denied;
      const request = parse(bytes, 65536);
      if (!exact(request, ["version", "requestId", "promptId", "chartDigest", "essayDigest", "essay", "consent", "consentVersion"]) ||
        request.version !== version || request.promptId !== promptId ||
        typeof request.requestId !== "string" || !/^[a-f0-9]{32}$/.test(request.requestId) ||
        request.chartDigest !== originalChartDigest ||
        typeof request.essayDigest !== "string" || !/^[a-f0-9]{64}$/.test(request.essayDigest) ||
        !canonical(request.essay, 150, 16000) ||
        (request.essay.match(/[A-Za-z]+(?:['’][A-Za-z]+)*/g) ?? []).length < 150 ||
        request.consent !== true || request.consentVersion !== "task1-local-fixture-v1") return missing;
      const binding: Binding = Object.freeze({
        version, requestId: request.requestId, promptId,
        chartDigest: request.chartDigest, essayDigest: request.essayDigest,
      });
      const attempt: Attempt = Object.freeze({
        ...binding, owner, generation, model, consentVersion: "task1-local-fixture-v1",
      });
      if (!live(attempt)) return denied;
      const essay = request.essay;
      if (await digest(essay) !== binding.essayDigest) return missing;
      if (!live(attempt)) return denied;
      const chart = await d.resolveChart(promptId, signal);
      if (!live(attempt)) return denied;
      if (!validChart(chart)) return missing;
      const snapshot: Chart = Object.freeze({
        promptId: chart.promptId, promptText: chart.promptText, title: chart.title,
        unit: chart.unit, maximum: chart.maximum,
        points: Object.freeze(chart.points.map((point) => Object.freeze({ ...point }))),
      });
      if (await digest(chartJson(snapshot)) !== binding.chartDigest) return missing;
      if (!live(attempt)) return denied;
      const reviewInput: ReviewInput = Object.freeze({ ...binding, model, essay, chart: snapshot });
      const reserved = await d.reserve(attempt, signal);
      if (!live(attempt)) return denied;
      if (reserved === "quota") return quota;
      if (reserved !== "reserved") return denied;
      const result = parse(await d.review(reviewInput, signal), 32768);
      if (!live(attempt)) return denied;
      if (!validReview(result, binding, snapshot, essay)) return missing;
      const confirmed = await d.corroborate(reviewInput, structuredClone(result), signal);
      if (!live(attempt)) return denied;
      return confirmed === true ? { status: 200, body: { output: result } } : missing;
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
