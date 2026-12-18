# Database decisions — design only

## Approved handover status - 2026-12-13

The owner acknowledged Phase 3.6 local testing and approved handing the remediation to Dots for offline Phase 4, limited to two units and ten existing lesson IDs. Offline Pilot Authoring remains **CONDITIONAL GO**; Staging Integration **NO GO**; Production Publishing **NO GO**. [Authoritative scope and acceptance](HANDOVER_TO_DOTS.md).

Publication branch: `review/phase-3-6`, based on application commit `63fb01d917ebffe8a2bda7c8a0613ad3c6618cb9` already pushed by the owner. Local execution results below were recorded before that packaging commit; this documentation publication does not claim a new runtime test. Earlier pending-owner wording is historical and superseded only for this handover/offline scope. Staging, upstream dataset fixes and all production restrictions remain unchanged. No Phase 4.5 execution is authorized.

---

## Phase 3.6 reconciliation of the 41 rows

Original row dispositions remain historical; no bulk creation of all target tables. [Row-by-row remediation ledger](MAPPING_REMEDIATION_STATUS.md) covers all 41 unchanged ordinals.

- Row 27 SECURITY_BLOCKER: locally mitigated by private keys/column grants/public DTO in [security migration](../../supabase/migrations/20261213120638_assessment_security_remediation.sql); actual runtime BLOCKED until authorized deployment/security verification.
- Row 35 CONFLICT: design resolved by keeping existing owner-only documents/chunks private and reserving separate shared corpus later; no fake shared owner, no corpus tables/retriever added here. Integration remains deferred.
- Row 41 BLOCKED: unchanged runtime compatibility gate; no staging credentials, no fresh Cloud schema query or migration permitted in this task.
- Identity-bearing supported UUID/int rows now have [typed bridge draft](../../supabase/migrations/20261213120639_typed_content_identity.sql); hierarchy/content/RAG/agent additions remain their later main-roadmap work. POS correction remains existing part_of_speech TEXT; no duplicate POS column.

Security migration preserves original column data but changes grants; raw question SELECT * callers must use safe view/column projection. reading_results gains score_origin, old rows remain unverified. DB upgrade tests compare every legacy field and exercise pending policies; no deployed schema compatibility claim. No destructive schema rollback; on failure transaction rolls back, after future apply use reviewed forward fixes rather than reopening key grants or deleting history.

---

Historical Phase 3.5 findings below are retained; the Phase 3.6 update above supersedes their current remediation status.


No SQL migration was added/applied. Initial migration: 32 tables; pending onboarding adds one. Inventory of initial constraints/indexes/RLS in [supabase/migrations/20261212044447_studydeck_initial_schema.sql:488](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L488), [supabase/migrations/20261212044447_studydeck_initial_schema.sql:28](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L28), [supabase/migrations/20261212044447_studydeck_initial_schema.sql:514](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L514). Initial has no application views or retrieval/scoring RPCs. Pending functions implement consent/onboarding/profile only. Storage policy creation is absent across all four migrations. Historical snapshots cannot certify current Cloud state. The current [separate login repair](../AUTH_LOGIN_REPAIR.md) records onboarding/profile already applied and catalog still pending; do not replay those two files. This review did not independently query Cloud.

| Entity | Decision and future requirement |
|---|---|
| Course | REUSE title/description; TRANSFORM ID; governance/version/locale ADD_COLUMN |
| Level / Unit | ADD_TABLE; course→level→unit FKs; lessons.unit_id ADD_COLUMN |
| Lesson | TRANSFORM body blocks/locale; typed published body; preserve UUID; unit-local sequence conflict with UNIQUE(course_id,order_index) |
| Objective / Knowledge Tag | ADD_TABLE and join tables; scoped mastery stored separately |
| Vocabulary | TRANSFORM sense IDs/bilingual definitions/examples; existing POS TEXT reusable; source enum is not license |
| Grammar | TRANSFORM richer content; separate concept/theory relations proposed; do not force every grammar concept into vocabulary.term |
| Flashcard | REUSE decks/flashcards and private RLS, TRANSFORM sense aliases; never import SRS/user state |
| Learning Activity | ADD_TABLE typed content with objective links; authoring answers remain private |
| Assessment | TRANSFORM quizzes; ADD_TABLE immutable assessment versions, attempt sessions, private scoring/rubrics |
| Reading / Listening | TRANSFORM text/HTML, segmented transcript/audio and stable text IDs; SECURITY_BLOCKER keys/transcripts |
| Writing / Speaking | Existing submissions/records are private outcomes; ADD_TABLE reviewed prompts/rubrics; never seed attempts |
| User Progress | Reuse local scoped stores read-only via future adapter; ADD_TABLE server events/progress with auth ownership |
| Skill / Knowledge Mastery | ADD_TABLE evidence/version/as_of; not inferred from survey labels or logs.reference_id |
| Recommendation | ADD_COLUMN lesson FK/version/reason/rank/features provenance and event tables; existing optional vocab FK insufficient |
| RAG Document / Chunk | CONFLICT shared vs mandatory user owner; ADD_TABLE shared corpus; keep existing private tables/ACL |
| Study Plan / Agent Task | ADD_TABLE versioned owner-only plans/tasks/runs/confirmation/idempotency; no current implementation |
| Evaluation | Offline versioned files first; optional restricted ADD_TABLE runs later |

Migration sequence for later owner-approved work: (1) verify separately applied onboarding/profile history and resolve only remaining catalog/test acceptance dependencies, (2) mapping/release/import governance, (3) level/unit/objective/tag/content relations, (4) assessment public/private separation and server scorer, (5) progress/events/mastery, (6) recommendation/plan/shared RAG/agent tables only in their own application phases. No parallel phase IDs. Each is additive with preflight duplicate/orphan checks and upgrade rollback rehearsal.

ADD_CONSTRAINT: unique external identity and internal target; FKs to typed targets; CHECK readiness/review/positive durations; unique unit+sequence scoped by content version. Reject sequence collisions; do not replace legacy course-order constraint blindly. ADD_INDEX: reverse graph `(to_id,relation)`, outgoing `(from_id,relation)`, catalog `(unit_id,sequence)`, eligibility and owner+event timestamp, owner+due review, shared source/version/status; vector index only after workload/model evaluation. Avoid duplicate indexes on existing PK/unique/FK indexes.

Map uppercase dataset lifecycle to canonical new governance fields; existing lower-case pending/approved/rejected is a lossy projection only. DRAFT/VALIDATED/NEEDS_REVIEW→pending; APPROVED→approved only with complete publish gates; REJECTED/ARCHIVED→rejected plus inactive. Never infer APPROVED from schema validation.

[41 row decisions](SCHEMA_COMPATIBILITY_MATRIX.md). Important correction to Dots CSV row 18: `vocabulary.part_of_speech` already exists; do not map POS into `vocab_type`. Baseline CSV evidence refers to the committed initial migration and omits current uncommitted governance work.
