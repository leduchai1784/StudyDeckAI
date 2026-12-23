import assert from "node:assert/strict";
import test from "node:test";
import { readFileSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { prepareRecommendationCandidates } from "../supabase/functions/_shared/recommendation_evidence.ts";
import { rank } from "../supabase/functions/_shared/recommendation.ts";

const read = (name) => JSON.parse(readFileSync(new URL(name, import.meta.url), "utf8"));
const id = "00000000-0000-4000-8000-000000000001";
const prerequisite = "00000000-0000-4000-8000-000000000002";
const payloadHash = "a".repeat(64);
const namespace = "studydeck.catalog.v1.cefr";
const now = "2026-12-23T00:00:00Z";

// Inline fixture-only values exercise the trusted adapter contract. They are
// not registry entries, approved content, real identities or user data.
const candidate = {
  content_id: id, content_type: "deck", title: "TEST ONLY",
  level: "A1", minutes: 5, prerequisites: [],
  skills: ["vocabulary"], goals: ["travel"], topics: ["transport"],
  review_status: "unknown", synthetic: false,
  rights_verified: true, usable: true, app_ready: true,
  expert_approved: true, access_allowed: true,
};
const source = {
  content_id: id, source_id: "test-only",
  namespace, source_payload_sha256: payloadHash,
  release_state: "ready", review_status: "unknown",
};
const binding = {
  content_id: id, content_type: "deck",
  source_payload_sha256: payloadHash,
};
const proof = (value) => ({
  status: "verified", value, reference: "TEST-ONLY-evidence",
});
const evidence = {
  ...binding, review_status: proof("approved"), rights_verified: proof(true),
  usable: proof(true), app_ready: proof(true), expert_approved: proof(true),
  level: proof("A2"), minutes: proof(15), prerequisites: proof([prerequisite]),
};
const access = {
  ...binding, checked_for_request: true, access_allowed: proof(true),
};
const prepare = (rows = [candidate], sources = [source], proofs = [evidence],
  accesses = [access]) => prepareRecommendationCandidates(rows, sources, proofs, accesses);
const denied = (result, ...codes) => {
  assert.equal(result.admitted.length, 0);
  assert.equal(result.blocked.length, 1);
  for (const code of codes) assert.ok(result.blocked[0].reasons.includes(code), code);
};

test("ready and raw positive flags never substitute for verified evidence", () => {
  const result = prepare([candidate], [source], [], []);
  denied(result, "curator_record_missing", "request_access_record_missing",
    "review_approval_unverified", "rights_unverified", "expert_approval_unverified",
    "cefr_unverified", "duration_unverified", "prerequisites_unverified_or_invalid",
    "current_request_access_unverified");
  assert.equal(result.bySource[namespace].declared_cefr, 1);
  assert.equal(result.bySource[namespace].declared_positive_minutes, 1);
  assert.equal(result.bySource[namespace].admitted, 0);
});

test("matching verified fields are the only admission path; Ranker retains dynamic gates", () => {
  const result = prepare();
  assert.equal(result.blocked.length, 0);
  const admitted = result.admitted[0];
  assert.equal(admitted.level, "A2");
  assert.equal(admitted.minutes, 15);
  assert.deepEqual(admitted.prerequisites, [prerequisite]);
  assert.equal(admitted.review_status, "approved");
  assert.equal(admitted.rights_verified, true);
  assert.equal(admitted.access_allowed, true);
  const profile = {profile_id: "test-only", level: "A2", max_minutes: 30, completed: [prerequisite]};
  assert.equal(rank(result.admitted, profile, "hybrid", 3, now).length, 1);
  assert.deepEqual(rank(result.admitted, {...profile, max_minutes: 5}, "hybrid", 3, now), []);
  assert.deepEqual(rank(result.admitted, {...profile, completed: []}, "hybrid", 3, now), []);
  assert.deepEqual(rank(result.admitted, {...profile, level: null}, "hybrid", 3, now), []);
});

test("pending, rejected, draft, non-ready, synthetic and unknown-source records remain blocked", () => {
  for (const review of ["pending", "pending_review", "rejected", "DRAFT"]) {
    denied(prepare([{...candidate, review_status: review}],
      [{...source, review_status: review}]), "source_review_pending_or_rejected");
  }
  denied(prepare([candidate], [{...source, release_state: "pending_review"}]),
    "source_release_not_ready");
  denied(prepare([{...candidate, synthetic: true}]), "synthetic_or_unknown_origin");
  denied(prepare([{...candidate, synthetic: undefined}]), "synthetic_or_unknown_origin");
  denied(prepare([candidate], [{...source, namespace: "unverified"}]), "unsupported_source");
  denied(prepare([candidate], [{...source, source_payload_sha256: "bad"}]),
    "invalid_payload_hash", "curator_binding_mismatch");
});

test("evidence must match content identity, type, payload revision and current-request access", () => {
  denied(prepare([candidate], [source],
    [{...evidence, source_payload_sha256: "b".repeat(64)}]), "curator_binding_mismatch",
    "cefr_unverified");
  denied(prepare([candidate], [source],
    [{...evidence, content_type: "lesson"}]), "curator_binding_mismatch");
  denied(prepare([candidate], [source], [evidence],
    [{...access, checked_for_request: false}]), "request_access_binding_or_scope_mismatch",
    "current_request_access_unverified");
  denied(prepare([candidate], [source], [evidence],
    [{...access, source_payload_sha256: "b".repeat(64)}]),
    "request_access_binding_or_scope_mismatch");
  denied(prepare([candidate], [source], [evidence],
    [{...access, access_allowed: proof(false)}]), "current_request_access_unverified");
});

test("only verified valid field values with evidence refs pass; no estimates/defaults", () => {
  for (const [patch, reason] of [
    [{review_status: proof("unknown")}, "review_approval_unverified"],
    [{rights_verified: proof(false)}, "rights_unverified"],
    [{app_ready: {status: "verified", value: true, reference: " "}}, "app_route_unverified"],
    [{level: {...proof("A2"), status: "estimated"}}, "cefr_unverified"],
    [{level: proof("IELTS")}, "cefr_unverified"],
    [{minutes: proof(null)}, "duration_unverified"],
    [{minutes: proof(0)}, "duration_unverified"],
    [{minutes: proof(Infinity)}, "duration_unverified"],
    [{prerequisites: undefined}, "prerequisites_unverified_or_invalid"],
    [{prerequisites: proof([id])}, "prerequisites_unverified_or_invalid"],
    [{prerequisites: proof([prerequisite, prerequisite])}, "prerequisites_unverified_or_invalid"],
  ]) {
    denied(prepare([candidate], [source], [{...evidence, ...patch}]), reason);
  }
  assert.deepEqual(prepare([candidate], [source],
    [{...evidence, prerequisites: proof([])}]).admitted[0].prerequisites, []);
  denied(prepare([{...candidate, duplicate_group: "unverified-group"}]),
    "duplicate_group_unverified_or_conflict");
  assert.equal(prepare([{...candidate, duplicate_group: "group"}], [source],
    [{...evidence, duplicate_group: proof("group")}]).admitted[0].duplicate_group, "group");
});

test("duplicate and mismatched snapshot identities are rejected rather than remapped", () => {
  assert.throws(() => prepare([candidate, candidate]), /duplicate catalog/);
  assert.throws(() => prepare([candidate], [source, source]), /duplicate inventory/);
  assert.throws(() => prepare([candidate], []), /identity sets differ/);
  assert.throws(() => prepare([candidate], [source],
    [evidence, evidence]), /duplicate curator evidence/);
  assert.throws(() => prepare([candidate], [source],
    [{...evidence, content_id: prerequisite}]), /unknown content/);
});

test("historical real snapshot has no trusted evidence; by-source totals reconcile", () => {
  const catalog = read("../offline_recommendation/fixtures/catalog.real.json");
  const inventory = read("../offline_recommendation/fixtures/inventory.json").items;
  const result = prepareRecommendationCandidates(catalog, inventory);
  assert.equal(result.admitted.length, 0);
  assert.equal(result.blocked.length, 94);
  assert.equal(Object.values(result.bySource).reduce((n, s) => n + s.items, 0), 94);
  assert.equal(result.reasonCounts.curator_record_missing, 94);
  assert.equal(result.reasonCounts.current_request_access_unverified, 94);
  assert.equal(result.bySource[namespace].items, 6);
  assert.equal(result.bySource["studydeck.catalog.v1.grammar"].items, 31);
  assert.equal(result.bySource["studydeck.catalog.v1.grammar"].declared_positive_minutes, 31);
  assert.equal(result.bySource["studydeck.catalog.v1.cefr"].declared_positive_minutes, 0);
});

test("audit CLI emits reconciled aggregate diagnostics without an evidence record", () => {
  const script = fileURLToPath(new URL("./audit_recommendation_evidence.mjs", import.meta.url));
  const report = JSON.parse(execFileSync(process.execPath, [script], {encoding: "utf8"}));
  assert.equal(report.evaluated_items, 94);
  assert.equal(report.admitted, 0);
  assert.equal(report.blocked, 94);
  assert.equal(Object.values(report.by_source).reduce((n, s) => n + s.items, 0), 94);
  assert.match(report.observation, /Historical/);
});
