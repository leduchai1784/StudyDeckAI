/**
 * Pure, read-only REC-01 candidate preparation. Never invoke this on HTTP
 * request JSON. A trusted catalog/curator adapter supplies evidence bound to
 * the exact persisted payload; the authenticated server separately supplies
 * the access decision for this request. This module does not verify evidence
 * signatures, query RLS, authenticate an account or enable a runtime route.
 */
import type { Candidate } from "./recommendation.ts";

const LEVELS = ["A1", "A2", "B1", "B2", "C1", "C2"] as const;
type Cefr = typeof LEVELS[number];
const NAMESPACES = [
  "studydeck.catalog.v1.cefr",
  "studydeck.catalog.v1.ielts_legacy",
  "studydeck.catalog.v1.ielts_open",
  "studydeck.catalog.v1.grammar",
  "studydeck.catalog.v1.expanded_cefr",
  "studydeck.catalog.v1.expanded_topic",
] as const;
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const hash = /^[0-9a-f]{64}$/;

export type CatalogInventoryItem = {
  content_id: string;
  source_id: string;
  namespace: string;
  source_payload_sha256: string;
  release_state?: string | null;
  review_status?: string | null;
};

export type VerifiedField<T> = {
  status: "verified";
  value: T;
  reference: string;
};

type Binding = {
  content_id: string;
  content_type: string;
  source_payload_sha256: string;
};

// Missing fields mean unknown. Source-ready or owner/demo approval alone is
// not interchangeable with these distinct verified decisions.
export type CuratorEvidence = Binding & {
  review_status?: VerifiedField<"approved">;
  rights_verified?: VerifiedField<boolean>;
  usable?: VerifiedField<boolean>;
  app_ready?: VerifiedField<boolean>;
  expert_approved?: VerifiedField<boolean>;
  level?: VerifiedField<Cefr>;
  minutes?: VerifiedField<number>;
  prerequisites?: VerifiedField<string[]>;
  duplicate_group?: VerifiedField<string>;
};

// Never cache or persist this as catalog metadata. The caller must have
// established it for the current authenticated request and exact revision.
export type RequestAccessEvidence = Binding & {
  checked_for_request: true;
  access_allowed?: VerifiedField<boolean>;
};

type SourceSummary = {
  items: number;
  admitted: number;
  blocked: number;
  declared_cefr: number;
  declared_positive_minutes: number;
  declared_prerequisites: number;
  review_status: Record<string, number>;
  release_state: Record<string, number>;
  reasons: Record<string, number>;
};
type Blocked = {
  content_id: string;
  namespace: string;
  source_payload_sha256: string;
  reasons: string[];
};

const nonblank = (value: unknown): value is string =>
  typeof value === "string" && value.trim().length > 0;
const cefr = (value: unknown): value is Cefr =>
  typeof value === "string" && LEVELS.includes(value as Cefr);
const positive = (value: unknown): value is number =>
  typeof value === "number" && Number.isFinite(value) && value > 0;
const strings = (value: unknown): value is string[] =>
  Array.isArray(value) && value.every(nonblank);
const approved = (value: unknown): value is "approved" => value === "approved";
const yes = (value: unknown): value is true => value === true;
const denied = (status: unknown) =>
  ["pending", "pending_review", "rejected", "draft"].includes(
    String(status ?? "").toLowerCase(),
  );

function read<T>(
  field: unknown,
  validate: (value: unknown) => value is T,
): T | undefined {
  if (!field || typeof field !== "object" || Array.isArray(field)) {
    return undefined;
  }
  const record = field as Record<string, unknown>;
  return record.status === "verified" && nonblank(record.reference) &&
      validate(record.value)
    ? record.value
    : undefined;
}

function indexed<T extends { content_id: string }>(
  rows: readonly T[],
  label: string,
): Map<string, T> {
  const result = new Map<string, T>();
  for (const row of rows) {
    if (!row || !nonblank(row.content_id) || result.has(row.content_id)) {
      throw new Error("Missing or duplicate " + label + " identity");
    }
    result.set(row.content_id, row);
  }
  return result;
}

function sameBinding(
  proof: Binding,
  candidate: Candidate,
  source: CatalogInventoryItem,
): boolean {
  return proof.content_id === candidate.content_id &&
    proof.content_type === candidate.content_type &&
    hash.test(source.source_payload_sha256) &&
    proof.source_payload_sha256 === source.source_payload_sha256;
}

function count(map: Record<string, number>, value: string) {
  map[value] = (map[value] ?? 0) + 1;
}

export function prepareRecommendationCandidates(
  catalog: readonly Candidate[],
  inventory: readonly CatalogInventoryItem[],
  evidence: readonly CuratorEvidence[] = [],
  requestAccess: readonly RequestAccessEvidence[] = [],
) {
  const candidatesById = indexed(catalog, "catalog");
  const sourceById = indexed(inventory, "inventory");
  const evidenceById = indexed(evidence, "curator evidence");
  const accessById = indexed(requestAccess, "request access");
  if (sourceById.size !== candidatesById.size ||
      [...sourceById.keys()].some((id) => !candidatesById.has(id))) {
    throw new Error("Catalog and inventory identity sets differ");
  }
  if ([...evidenceById.keys(), ...accessById.keys()].some(
      (id) => !candidatesById.has(id))) {
    throw new Error("Evidence references unknown content");
  }
  const admitted: Candidate[] = [];
  const blocked: Blocked[] = [];
  const reasonCounts: Record<string, number> = Object.create(null);
  const bySource: Record<string, SourceSummary> = Object.create(null);
  for (const candidate of catalog) {
    const source = sourceById.get(candidate.content_id)!;
    const reasons: string[] = [];
    const namespace = NAMESPACES.includes(
      source.namespace as typeof NAMESPACES[number],
    ) ? source.namespace : "unsupported";
    const bucket = bySource[namespace] ??= {
      items: 0, admitted: 0, blocked: 0, declared_cefr: 0,
      declared_positive_minutes: 0, declared_prerequisites: 0,
      review_status: Object.create(null), release_state: Object.create(null),
      reasons: Object.create(null),
    };
    bucket.items++;
    bucket.declared_cefr += Number(cefr(candidate.level));
    bucket.declared_positive_minutes += Number(positive(candidate.minutes));
    bucket.declared_prerequisites += Number(strings(candidate.prerequisites));
    count(bucket.review_status, String(source.review_status ?? "unknown"));
    count(bucket.release_state, String(source.release_state ?? "unknown"));

    // This mapper deliberately covers only the six existing deck/lesson
    // namespaces. Proposed subtopics need a separately verified real ID and
    // standalone route before a future adapter can admit them.
    if (namespace === "unsupported") reasons.push("unsupported_source");
    const grammar = namespace === "studydeck.catalog.v1.grammar";
    if (candidate.content_type !== (grammar ? "lesson" : "deck")) {
      reasons.push("unsupported_source_content_type");
    }
    if (!uuid.test(candidate.content_id) || !nonblank(source.source_id) ||
        !nonblank(candidate.title)) reasons.push("invalid_source_identity");
    if (!hash.test(source.source_payload_sha256)) reasons.push("invalid_payload_hash");
    if (candidate.synthetic !== false) reasons.push("synthetic_or_unknown_origin");
    if (source.release_state !== "ready") reasons.push("source_release_not_ready");
    if (source.review_status !== candidate.review_status) {
      reasons.push("source_review_status_conflict");
    }
    if (denied(source.review_status) || denied(candidate.review_status)) {
      reasons.push("source_review_pending_or_rejected");
    }
    if (![candidate.skills, candidate.topics, candidate.goals].every(
      (value) => value == null || strings(value),
    )) reasons.push("invalid_source_features");

    const raw = evidenceById.get(candidate.content_id);
    const access = accessById.get(candidate.content_id);
    const curator = raw && sameBinding(raw, candidate, source) ? raw : undefined;
    const current = access && sameBinding(access, candidate, source) &&
        access.checked_for_request === true ? access : undefined;
    if (!raw) reasons.push("curator_record_missing");
    else if (!curator) reasons.push("curator_binding_mismatch");
    if (!access) reasons.push("request_access_record_missing");
    else if (!current) reasons.push("request_access_binding_or_scope_mismatch");

    const review = read(curator?.review_status, approved);
    const rights = read(curator?.rights_verified, yes);
    const usable = read(curator?.usable, yes);
    const app = read(curator?.app_ready, yes);
    const expert = read(curator?.expert_approved, yes);
    const level = read(curator?.level, cefr);
    const minutes = read(curator?.minutes, positive);
    const prerequisites = read(curator?.prerequisites, strings);
    const accessAllowed = read(current?.access_allowed, yes);
    const duplicateGroup = read(curator?.duplicate_group, nonblank);
    if (!review) reasons.push("review_approval_unverified");
    if (!rights) reasons.push("rights_unverified");
    if (!usable) reasons.push("usability_unverified");
    if (!app) reasons.push("app_route_unverified");
    if (!expert) reasons.push("expert_approval_unverified");
    if (!level) reasons.push("cefr_unverified");
    if (minutes == null) reasons.push("duration_unverified");
    if (!prerequisites || new Set(prerequisites).size !== prerequisites.length ||
        prerequisites.includes(candidate.content_id)) {
      reasons.push("prerequisites_unverified_or_invalid");
    }
    if (!accessAllowed) reasons.push("current_request_access_unverified");
    if (candidate.duplicate_group != null && duplicateGroup !== candidate.duplicate_group) {
      reasons.push("duplicate_group_unverified_or_conflict");
    }

    if (reasons.length) {
      bucket.blocked++;
      for (const reason of reasons) {
        count(reasonCounts, reason);
        count(bucket.reasons, reason);
      }
      blocked.push({
        content_id: candidate.content_id,
        namespace,
        source_payload_sha256: source.source_payload_sha256,
        reasons,
      });
      continue;
    }
    bucket.admitted++;
    // Only explicit, revision-bound evidence supplies these fields. Never
    // spread raw candidate gate flags or declared duration/level into output.
    // The existing Ranker still enforces profile/time/prerequisite/due gates.
    admitted.push({
      content_id: candidate.content_id,
      content_type: candidate.content_type,
      title: candidate.title,
      skills: [...(candidate.skills ?? [])],
      topics: [...(candidate.topics ?? [])],
      goals: [...(candidate.goals ?? [])],
      level: level!,
      minutes: minutes!,
      prerequisites: [...prerequisites!],
      review_status: "approved",
      rights_verified: true,
      usable: true,
      app_ready: true,
      expert_approved: true,
      access_allowed: true,
      synthetic: false,
      // Preserve only a curator-verified group, never infer from titles.
      duplicate_group: duplicateGroup ?? null,
    });
  }
  return { admitted, blocked, reasonCounts, bySource };
}
