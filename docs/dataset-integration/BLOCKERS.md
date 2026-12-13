# Blockers and required decisions

## Approved handover status - 2026-12-13

The owner acknowledged Phase 3.6 local testing and approved handing the remediation to Dots for offline Phase 4, limited to two units and ten existing lesson IDs. Offline Pilot Authoring remains **CONDITIONAL GO**; Staging Integration **NO GO**; Production Publishing **NO GO**. [Authoritative scope and acceptance](HANDOVER_TO_DOTS.md).

Publication branch: `review/phase-3-6`, based on application commit `63fb01d917ebffe8a2bda7c8a0613ad3c6618cb9` already pushed by the owner. Local execution results below were recorded before that packaging commit; this documentation publication does not claim a new runtime test. Earlier pending-owner wording is historical and superseded only for this handover/offline scope. Staging, upstream dataset fixes and all production restrictions remain unchanged. No Phase 4.5 execution is authorized.

---

## Phase 3.6 current blocker status

| Issue | Current state | Remaining gate |
|---|---|---|
| OPEN-01 key/score security | IMPLEMENTED / LOCAL_VERIFIED; original 3 local negatives now denied, 49 SQL checks PASS | Not applied to production; STAGING_SECURITY_NOT_VERIFIED; no real placement enablement |
| OPEN-02 typed identity | Draft migration/adapter LOCAL_VERIFIED | Actual importer/text-bigint aliases/concurrency/device-state reconciliation not accepted |
| OPEN-03 RAG semantics | Application guard LOCAL_VERIFIED; 3 originals rejected there | **PENDING_DOTS**: pinned upstream validator still accepts all 3; shared/private runtime remains future work |
| OPEN-04 SHA | Canonical byte/file SHA equality verified in 3 runtimes | 5 native serializer mismatches; Python authority mandatory; independent canonicalizer parity not established |
| Agent missing tools | Exact 2 proposals / 8 structural fixtures | Dots versioned contract acceptance and actual owner-scoped runtime/evidence implementations absent |
| Mapping runtime | Design decisions documented for all 41 rows | Shared corpus and live compatibility remain deferred; no fake owner or bulk schema rollout |
| Content/assets/license | Offline rules retained | No actual complete approved pilot/media; legacy practice content not certified for confidential placement or RAG |
| Main phase acceptance | Unchanged | Phase 2 and subsequent main-roadmap gates are not closed by this remediation |

Staging Integration NO GO; Production Publishing NO GO. No authorized staging supplied, no additional Cloud project required/created, no production substitution. [Checklist](STAGING_SECURITY_CHECKLIST.md). Offline conditional authoring scope remains separate and requires owner review of this handover.

---

Historical Phase 3.5 findings below are retained; the Phase 3.6 update above supersedes their current remediation status.


| Existing issue / scope | Priority / state | Evidence / next acceptance |
|---|---|---|
| OPEN-01 answer exposure | P0 SECURITY_BLOCKER | Whole-row catalog grants; two local key-read negatives fail. Separate scorer store/public DTO and remove bypass routes; actual REST roles tests before integration |
| OPEN-01 trusted score integrity | P0 SECURITY_BLOCKER | User can INSERT own Reading score. Mark legacy client score untrusted; server-only trusted outcomes before placement/mastery use |
| OPEN-02 identity | Design LOCAL_VERIFIED narrowly, integration BLOCKED | Persisted typed mapping selected; SQLite 8 invariants, no PostgreSQL/importer/device alias migration |
| OPEN-03 shared/private RAG | P0 integration BLOCKED | Shared dataset schema lacks private ACL; preserve private tables, separate shared corpus; scoped queries and actual A/B tests |
| OPEN-03 RAG semantic parity | Required before RAG pilot validation acceptance | Three extra negatives accepted; Dots add metadata/version/topic/parent checks and fixtures |
| OPEN-04 hash/assets | Decision documented; assets integration BLOCKED | Python canonical authority; no Dart/SQL parity; no available pilot audio/asset runtime proofs |
| DB-01 / DB-02 / AUTH-01 | Existing Phase 3 dependency, BLOCKED | Missing onboarding/RPC blocker superseded by separately approved [login repair](../AUTH_LOGIN_REPAIR.md); catalog still pending, full real-JWT cross-user/assessment acceptance unverified; no dataset rollout credentials/approval here |
| SEC-01 / phase acceptance | Existing PARTIAL | Main roadmap Phase 2 owner acceptance unchanged; review is not approval to open later implementation |
| Content governance / CONTENT-01 | BLOCKED for publish | All outlines DRAFT, synthetic fixtures, old runtime content rights/unified gating unverified |
| Agent/event contracts | PARTIAL | Nine tool variants, missing knowledge mastery/results; missing exposure/accept/question event semantics; confirmation/idempotency extensions needed |
| Windows portability | Nominal validation LOCAL_VERIFIED after setup | Pin tzdata and explicit UTF-8 test file I/O/documentation; original instructions fail on Windows |
| Evaluation | Offline schema only | No validated expert golden set/engines/quality metrics; separate case origin from ground-truth quality |

No staging was supplied; no new Cloud project is required or authorized. Later owner-approved local Supabase is acceptable if feasible; PGlite proves only SQL behavior, not PostgREST/Storage/GoTrue security. Keep the one Cloud Free project unchanged. Dashboard actions must be separately approved if mutating; no credentials or private session tokens should be pasted into handover/Git.

Decisions for owner: accept review findings and conditional offline scope; assign Dots the schema clarification/proposals; decide authorized isolated runtime in the proper main-roadmap phase; preserve current application phase acceptance gates. No action-specific migration/import/publish/paid-provider approval is implied.
