/** Local preparation only. Direct port of offline_recommendation/engine.py.
 * Inputs are server-authorized snapshots, never request JSON. No IO/provider.
 * Synthetic opt-in is exclusively for local tests, never an HTTP parameter.
 */
export const VERSION = "rec-offline-v1.0.0";
const LEVELS = ["A1", "A2", "B1", "B2", "C1", "C2"];
const WEIGHTS = {
  content_similarity: .30,
  weakness: .25,
  goal_matching: .20,
  learning_history: .15,
  review_urgency: .10,
};
type Feature = keyof typeof WEIGHTS;
export type Method = "knowledge" | "content" | "hybrid";
export type Candidate = {
  content_id: string;
  content_type: string;
  title: string;
  level?: string | null;
  skills?: string[];
  topics?: string[];
  goals?: string[];
  minutes?: number | null;
  prerequisites?: string[] | null;
  review_status?: string;
  rights_verified?: boolean;
  usable?: boolean;
  app_ready?: boolean;
  expert_approved?: boolean;
  access_allowed?: boolean;
  independent_unit?: boolean;
  duplicate_group?: string | null;
  synthetic?: boolean;
};
export type Profile = {
  profile_id: string;
  level?: string | null;
  skills?: string[];
  topics?: string[];
  goals?: string[];
  max_minutes?: number | null;
  weaknesses?: Record<string, number>;
  completed?: string[];
  in_progress?: Record<string, number> | null;
  due_at?: Record<string, string> | null;
  synthetic?: boolean;
};
const time = (s: string): number => {
  if (!/(?:Z|[+-]\d{2}:\d{2})$/.test(s) || !Number.isFinite(Date.parse(s))) {
    throw new Error("Timezone-aware timestamp required");
  }
  return Date.parse(s);
};
const unit = (x: number) => {
  if (typeof x !== "number" || !Number.isFinite(x) || x < 0 || x > 1) {
    throw new Error("Invalid feature");
  }
  return x;
};
export function eligibility(
  c: Candidate,
  p: Profile,
  now: string,
  allowSynthetic = false,
): string[] {
  const timestamp = time(now), reasons: string[] = [];
  if (c.synthetic && !allowSynthetic) reasons.push("synthetic_excluded");
  if (c.review_status !== "approved") reasons.push("not_approved");
  for (
    const [flag, reason] of Object.entries({
      rights_verified: "rights_unverified",
      usable: "not_usable",
      app_ready: "app_not_ready",
      expert_approved: "expert_not_approved",
      access_allowed: "access_not_authorized",
    })
  ) {
    if (c[flag as keyof Candidate] !== true) reasons.push(reason);
  }
  if (!["deck", "lesson", "subtopic"].includes(c.content_type)) {
    reasons.push("unsupported_type");
  }
  if (c.content_type === "subtopic" && !c.independent_unit) {
    reasons.push("subtopic_not_independent");
  }
  const target = p.level || "A1";
  if (c.level == null) reasons.push("level_unknown");
  else if (Math.abs(LEVELS.indexOf(c.level) - LEVELS.indexOf(target)) > 1) {
    reasons.push("level_out_of_range");
  } else if (!p.level && c.level !== "A1") {
    reasons.push("cold_start_requires_a1");
  }
  if (c.minutes == null) reasons.push("duration_unknown");
  else if (p.max_minutes != null && c.minutes > p.max_minutes) {
    reasons.push("over_time_budget");
  }
  if (c.prerequisites == null) reasons.push("prerequisites_unknown");
  else if (!c.prerequisites.every((id) => (p.completed ?? []).includes(id))) {
    reasons.push("prerequisite_missing");
  }
  const due = p.due_at?.[c.content_id];
  if (
    (p.completed ?? []).includes(c.content_id) &&
    !(due && time(due) <= timestamp)
  ) reasons.push("completed_without_due_review");
  return reasons;
}
function tokens(value: Candidate | Profile): Set<string> {
  const result = new Set<string>();
  if (value.level) result.add(`level=${value.level}`);
  for (
    const [field, namespace] of [["skills", "skill"], ["topics", "topic"], [
      "goals",
      "goal",
    ]] as const
  ) {
    for (const token of value[field] ?? []) result.add(`${namespace}=${token}`);
  }
  return result;
}
// Python string comparison uses Unicode scalar values, not JS UTF-16 order.
const compare = (a: string, b: string): number => {
  const x = Array.from(a, (c) => c.codePointAt(0)!),
    y = Array.from(b, (c) => c.codePointAt(0)!);
  for (let i = 0; i < Math.min(x.length, y.length); i++) {
    if (x[i] !== y[i]) return x[i] - y[i];
  }
  return x.length - y.length;
};
const MESSAGES: Record<string, string> = {
  CONTENT_SIMILARITY: "Encoded metadata overlaps your stated profile.",
  WEAKNESS: "Targets a supplied weak skill (self-report or measured input).",
  GOAL_MATCHING: "Matches a supplied learning goal.",
  LEARNING_HISTORY: "Continues a supplied in-progress learning unit.",
  REVIEW_URGENCY: "A supplied SRS review timestamp is due.",
  COLD_START: "No mapped learning history; uses available profile metadata.",
  NO_SCORING_EVIDENCE:
    "No scoring evidence; stable identity order is the fallback.",
};
export function rank(
  catalog: Candidate[],
  profile: Profile,
  method: Method = "hybrid",
  k = 5,
  now: string,
  allowSynthetic = false,
) {
  if (
    !["knowledge", "content", "hybrid"].includes(method) ||
    !Number.isInteger(k) || k < 0
  ) throw new Error("Invalid ranking options");
  if (
    !profile.profile_id ||
    (profile.level != null && !LEVELS.includes(profile.level))
  ) throw new Error("Invalid profile");
  if (
    profile.max_minutes != null &&
    (typeof profile.max_minutes !== "number" ||
      !Number.isFinite(profile.max_minutes) || profile.max_minutes <= 0)
  ) throw new Error("Invalid time budget");
  for (const map of [profile.weaknesses, profile.in_progress]) {
    for (const value of Object.values(map ?? {})) {
      unit(value);
    }
  }
  for (const due of Object.values(profile.due_at ?? {})) time(due);
  const timestamp = time(now), unique = new Map<string, Candidate>();
  const canonical = (value: unknown): string =>
    JSON.stringify(
      value,
      (_key, v) =>
        v && typeof v === "object" && !Array.isArray(v)
          ? Object.fromEntries(
            Object.entries(v).sort(([a], [b]) => compare(a, b)),
          )
          : v,
    );
  for (const c of catalog) {
    if (
      !c.content_id || !c.title ||
      (c.level != null && !LEVELS.includes(c.level))
    ) throw new Error("Invalid candidate");
    if (
      c.minutes != null &&
      (typeof c.minutes !== "number" || !Number.isFinite(c.minutes) ||
        c.minutes <= 0)
    ) throw new Error("Invalid duration");
    const key = JSON.stringify([c.content_type, c.content_id]);
    if (unique.has(key) && canonical(unique.get(key)) !== canonical(c)) {
      throw new Error("Conflicting duplicate identity");
    }
    unique.set(key, c);
  }
  const candidates = [...unique.values()].filter((c) =>
    !eligibility(c, profile, now, allowSynthetic).length
  )
    .sort((a, b) =>
      compare(a.content_type, b.content_type) ||
      compare(a.content_id, b.content_id)
    );
  if (!candidates.length || !k) return [];
  const query = tokens(profile);
  const cold = !(profile.completed?.length ||
    Object.keys(profile.in_progress ?? {}).length ||
    Object.keys(profile.due_at ?? {}).length);
  const results = candidates.map((c) => {
    const encoded = tokens(c);
    const overlap = [...encoded].filter((t) => query.has(t)).length;
    const similarity = query.size && encoded.size
      ? overlap / Math.sqrt(encoded.size * query.size)
      : 0;
    const weakness = (c.skills ?? []).filter((s) =>
      Object.hasOwn(profile.weaknesses ?? {}, s)
    ).map((s) => profile.weaknesses![s]);
    const due = profile.due_at?.[c.content_id];
    let urgency: number | null = profile.due_at == null ? null : 0;
    if (due != null) {
      const overdue = (timestamp - time(due)) / 86400000;
      urgency = overdue < 0 ? 0 : Math.min(1, .5 + overdue / 14);
    }
    const goals = new Set(profile.goals ?? []);
    const values: Record<Feature, number | null> = {
      content_similarity: query.size ? similarity : null,
      weakness: weakness.length ? Math.max(...weakness) : null,
      goal_matching: goals.size && c.goals?.length
        ? [...goals].filter((g) => c.goals!.includes(g)).length / goals.size
        : null,
      learning_history: profile.in_progress == null
        ? null
        : (profile.in_progress[c.content_id] ?? 0),
      review_urgency: urgency,
    };
    const features = Object.keys(WEIGHTS) as Feature[];
    const allowed = (f: Feature) =>
      method === "content"
        ? f === "content_similarity"
        : method === "knowledge"
        ? f !== "content_similarity"
        : true;
    const denominator = features.reduce(
      (sum, f) => sum + (allowed(f) && values[f] != null ? WEIGHTS[f] : 0),
      0,
    );
    const breakdown = Object.fromEntries(features.map((f) => {
      const value = values[f] == null
        ? null
        : unit(Math.min(1, Math.max(0, values[f]!)));
      const effective_weight = denominator && allowed(f) && value != null
        ? WEIGHTS[f] / denominator
        : 0;
      return [f, {
        value,
        effective_weight,
        contribution: effective_weight * (value ?? 0),
      }];
    }));
    const reasons = features.filter((f) => breakdown[f].contribution > 0).map(
      (f) => f.toUpperCase(),
    );
    if (cold) reasons.push("COLD_START");
    if (!denominator) reasons.push("NO_SCORING_EVIDENCE");
    return {
      content_id: c.content_id,
      content_type: c.content_type,
      recommendation_score: features.reduce(
        (sum, f) => sum + breakdown[f].contribution,
        0,
      ),
      score_breakdown: breakdown,
      reason_codes: reasons,
      explanation: reasons.map((r) => MESSAGES[r]).join(" "),
      algorithm_version: `${VERSION}/${method}`,
      generated_at: new Date(timestamp).toISOString().replace(
        ".000Z",
        "+00:00",
      ),
      estimated_minutes: c.minutes!,
    };
  });
  results.sort((a, b) =>
    b.recommendation_score - a.recommendation_score ||
    compare(a.content_type, b.content_type) ||
    compare(a.content_id, b.content_id)
  );
  const groups = new Map(
    candidates.map(
      (
        c,
      ) => [JSON.stringify([c.content_type, c.content_id]), c.duplicate_group],
    ),
  );
  const seen = new Set<string>();
  return results.filter((r) => {
    const group = groups.get(JSON.stringify([r.content_type, r.content_id]));
    if (group != null && seen.has(group)) return false;
    if (group != null) seen.add(group);
    return true;
  }).slice(0, k);
}
