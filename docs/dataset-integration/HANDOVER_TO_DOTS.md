# Handover to Dots — owner decision required before Phase 4

## Phase 3.6 authoritative handover

Repository https://github.com/leduchai1784/StudyDeckAI; application main commit 42a49eee9dd1ef161309becd42a515420d25dbc1 plus preserved uncommitted work. Dataset branch dataset / 0e5c097e5785f6e5c0ac24d3e1e5744f37ffb951 unchanged, clean. No dataset edits/merge/push/import. Review status: remediation LOCAL_VERIFIED where reported, overall PARTIAL awaiting owner acceptance; STAGING_SECURITY_NOT_VERIFIED.

Decision: Offline Pilot Authoring CONDITIONAL GO; Staging Integration NO GO; Production Publishing NO GO. Allowed technical authoring scope is exactly these **two units / ten existing IDs**, with owner acceptance before starting Dots Phase 4:

| Unit | Existing lesson IDs |
|---|---|
| unit.a1.first-meeting | lesson.a1.first-meeting.foundation; lesson.a1.first-meeting.listening; lesson.a1.first-meeting.reading; lesson.a1.first-meeting.speaking; lesson.a1.first-meeting.writing |
| unit.if.campus-registration | lesson.if.campus-registration.foundation; lesson.if.campus-registration.listening; lesson.if.campus-registration.reading; lesson.if.campus-registration.speaking; lesson.if.campus-registration.writing |

Schema approval boundary: reviewed v1.0.0 schema/dataset/curriculum/source-registry for conditional offline shared/practice drafts only. No new version is approved automatically. Original curriculum catalogs/graph/IDs stay unchanged. Recommended validator-only patch proposal 1.0.1, and negotiated Agent contract extension proposal 1.1; publish neither as accepted before review. Never silently add fields to closed v1 schemas.

Required validator changes: top-level RAG review_status/content_version/language/license equal metadata; known topic in knowledge_tags; all tags/source/license references valid; chunk points to matching document source/license/version/review/language/topic and allowed tag subset; ACTIVE requires active eligible parent; production rejects draft/restricted/withdrawn/synthetic/no-rights/unreviewed data; private scoring fields/source lineage never enter RAG. Preserve all original 102 fixtures/5 methods and add the provided [three full mismatch bundles](contract-proposals/rag-semantic-fixtures.json) plus parent/source/license/rights/key negatives. Recompute record checksum using unchanged Python v1 canonicalizer and regenerate manifest honestly. Pinned original validator STILL FAILS these three extra requirements; application guard does not close Dots work.

Required schema proposals: exact missing tools **get_knowledge_mastery** and **get_assessment_results**, not guessed names. Inputs, outputs, authorization/database/errors/side effects/idempotency/fixtures specified in [Agent compatibility](AGENT_TOOL_COMPATIBILITY.md) and four JSON proposals under contract-proposals. Both read-only; session derives owner, no client user_id authority, no synthetic evidence promoted to real. Unknown mastery stays null; absent dependency returns safe error, not fabricated assessment. Eight proposal fixtures currently pass structurally, not runtime authorization. Preserve old nine tool variants and negotiate version adapters; do not implement tools or include unrecognized tool_name in v1 scenarios. Event/confirmation/update-idempotency and case-origin proposals from earlier handover remain outstanding.

Assessment rules: real placement authoring/answer keys/private rubrics/transcripts remain outside public repo/client/assets/RAG. Public practice synthetic fixtures clearly labelled. Safe question DTO contains only question_id/question_type/question_text/question_options/display_metadata; no hidden answer flags. New pending app migration isolates keys/grants; it is NOT deployed. Reading trusted scorer accepts answers only, owner from auth.uid, no client score/band/accuracy/mastery. Legacy local/cloud scores retain unverified provenance. Do not use migrated legacy practice keys as a real confidential exam.

Stable identity: new pending typed bridge/parameter adapter supports course/lesson/vocabulary UUID and EduWord int targets with real FKs, unique namespace/entity/external IDs and immutable targets; no title/order-derived keys. Dots preserves exact external IDs; Codex owns future DB binding/import. No progress/favorites/SRS/quiz/history/lastStudiedIndex overwrite or reinterpretation. Text/bigint aliases require explicit future typed extension; never coerce to UUID/int 0.

Hash/asset/license requirements: unchanged Python-v1 canonical JSON is the authority. All three runtimes hash identical bytes identically, but native Dart/PostgreSQL serializers have five number-format mismatches; do not recompute record hashes natively. File/asset SHA uses original bytes including UTF-8 BOM/newlines. AVAILABLE requires actual HTTPS media, correct bytes/MIME/duration/provenance/license; missing audio stays NOT_PRODUCED without URL. Per-field/example/translation/asset rights and human review evidence required; source approval is not blanket redistribution permission. No TID crawl/copy/new embeddings. Preserve DRAFT/VALIDATED/NEEDS_REVIEW/APPROVED/REJECTED/ARCHIVED and readiness OUTLINE_ONLY/CONTENT_DRAFT/CONTENT_VALIDATED/CONTENT_APPROVED/PUBLISHED; VALIDATED never grants publish rights.

Acceptance: new pinned release/manifest with exact inventory/checksums; unchanged curriculum IDs/graph; baseline + added semantic/Agent fixtures all pass; complete lessons, real source/rights/reviewer/version evidence; explicit absent media; no real users/secrets/private placement keys; report versions/counts/timings/errors. Windows validation must document tzdata and UTF-8 mode. Dots returns proposed changes/new commit for review; no app migration/import/publish. Actual staging security and importer concurrency/progress tests remain Codex/operator work only after authorization.

Owner decisions: accept Phase 3.6 findings/local scope; approve Dots offline scope/version proposals or defer them; separately authorize isolated integration runtime and migration review in the appropriate main phase. No Cloud apply, production publishing, provider quota/cost, deployment or next-phase execution follows automatically.

---

Historical Phase 3.5 findings below are retained; the Phase 3.6 update above supersedes their current remediation status.


Repository: https://github.com/leduchai1784/StudyDeckAI. Dataset branch `dataset` only; baseline `0e5c097e5785f6e5c0ac24d3e1e5744f37ffb951`. Application `main` at `42a49eee9dd1ef161309becd42a515420d25dbc1`, plus large preserved uncommitted app changes inspected locally. No merge of independent histories, force-push, application checkout to dataset or automatic commit/push. Old data/studydeck-dataset branch must not be used.

Review status: **REVIEW_EXECUTED / LOCAL_VERIFIED with blockers; owner acceptance pending**. Not INTEGRATION_READY/PRODUCTION_READY. Offline authoring CONDITIONAL GO only as technical recommendation; staging integration NO GO; production publishing NO GO. No Phase 4 content was produced by Codex.

Schema versions: 68 schemas v1.0.0 reviewed for **conditional offline shared/practice authoring**, dataset/curriculum/registry 1.0.0 pinned. No schema globally approved for production. Pilot scope is proposed 2 units/10 contents first, not yet owner-approved. Keep all baseline catalogs/graph bytes and IDs unchanged; author content records linked to them. Foundation unit actually present: `unit.if.campus-registration` / `Campus registration`. A1 unit: `unit.a1.first-meeting`.

Exact first-slice existing lesson IDs:

- `lesson.a1.first-meeting.foundation`
- `lesson.a1.first-meeting.listening`
- `lesson.a1.first-meeting.reading`
- `lesson.a1.first-meeting.speaking`
- `lesson.a1.first-meeting.writing`
- `lesson.if.campus-registration.foundation`
- `lesson.if.campus-registration.listening`
- `lesson.if.campus-registration.reading`
- `lesson.if.campus-registration.speaking`
- `lesson.if.campus-registration.writing`

Proposed quantities and expansion conditions: [pilot review](PHASE_4_READINESS.md). User's 4-unit/20-lesson target remains an expansion option, not permission to generate bulk content. Do not infer new unit IDs from display labels.

Required Dots changes/proposals:

1. Document Windows venv commands with `python -B -X utf8`, pin tzdata (review tested 2026.6), use explicit UTF-8 in temporary test file I/O. Preserve original failed-run evidence; rerun on Windows and usual development platform.
2. Enforce top-level RAG vs metadata review_status/content_version/language/license consistency, known topic, parent document/chunk version lineage and citation revision. Add reviewer-probe equivalents as negative fixtures. Do not just copy current checksum to silence mismatches.
3. Correct DATABASE_MAPPING.csv POS row: existing `vocabulary.part_of_speech TEXT` is reusable; do not map POS to word/grammar enum.
4. Restrict RAG v1 to shared authored corpus; private notes/documents/history need a separate explicit backend-owned ownership contract in later phase. Do not add arbitrary user_id to current closed shared schemas.
5. Recommendation event extension proposal for recommendation shown/accepted/skipped and question answered/outcome with request/recommendation/question/attempt IDs; server-derived correctness/owner. Current VIEW/START/COMPLETE/SCORE/REVIEW/SKIP cannot silently change semantics.
6. Nine tool variants exist. Defer `get_knowledge_mastery`/`get_assessment_results` in executable expectations until typed inputs/results/errors are versioned; propose explicit confirmation references and update idempotency for future plan mutation contracts. Do not implement tools.
7. Separate case origin (synthetic/AI-assisted/human-authored) from human/expert review. Add evidence-bound reviewer semantics through a reviewed schema version change, not unsupported extra JSON fields.

Schema evolution must follow SCHEMA_VERSIONING: do not overwrite the reviewed pinned baseline, change required fields/enums silently, or claim patch compatibility for a breaking change. Submit a separate versioned proposal, fixture changes, migration/adapter implications and new manifest/commit for Codex review. This handover does not authorize dataset branch modification by Codex.

Required fields: use schema required lists and oneOf branches, not a guessed universal flat shape. Metadata: id/external_id, schema_version, content_version, language, source_ids/license/attribution, origin/review/timestamps/reviewer/checksum/is_active; include dataset_version for release tracking even where optional. Sources per field/example/translation/asset, objective/tag references, lesson IDs, real durations/skill/difficulty and readiness are mandatory where schema declares. [Full property/required inventory](evidence/schema-inventory.json) and original DATA_DICTIONARY remain authoritative for wire formats.

Required enums: review DRAFT/VALIDATED/NEEDS_REVIEW/APPROVED/REJECTED/ARCHIVED; readiness OUTLINE_ONLY/CONTENT_DRAFT/CONTENT_VALIDATED/CONTENT_APPROVED/PUBLISHED. Do not equate VALIDATED with APPROVED. CEFR nullable where declared A1–C2; IELTS target numeric nullable, not mapped automatically from CEFR/Foundation. Shared RAG rights ALLOWED/REFERENCE_ONLY/UNVERIFIED/RESTRICTED/REJECTED; state DRAFT/ACTIVE/WITHDRAWN. Asset AVAILABLE/NOT_PRODUCED/UNAVAILABLE/WITHDRAWN branches must follow original schema; no made-up enums. Use explicit adapters for existing SQL lower-case review values.

Identity decision: persisted typed namespace/entity/external→existing internal ID mapping. External strings and curriculum IDs immutable; content versions do not create new identity. Codex later implements DB mapping; Dots must never generate replacement UUIDs/int IDs or merge distinct senses. [Detailed invariants](ID_MAPPING_DESIGN.md).

Content delivery: draft/validated offline files only until human rights/content approval. Original/licensed content; no TID crawl/copy or inherited Cambridge rights. Source Registry APPROVED_SOURCE alone is insufficient; each meaning/example/translation/audio/image requires provenance and permitted use. No public real placement keys. Public practice examples clearly labelled; real placement authoring/key store must be private outside repository. Public client question projection has only approved display fields; scorer DTO/answer evidence/private rubric/transcript are server-only. Never seed learner records or scores.

Assets: AVAILABLE requires real HTTPS bytes, MIME, SHA-256, source/license and duration for audio; missing audio stays NOT_PRODUCED without URL. Pin immutable assets/checksums; don't create fake audio URLs. Listening authoring transcript is not a pre-test client payload. Python record canonicalization remains v1 authority; no assumed Dart/PostgreSQL parity. [Asset rules](ASSET_INTEGRITY_REVIEW.md).

Recommendation: only eligible ready real lesson IDs and prerequisites/time, no synthetic users as data or training. RAG: shared approved rights/current hashes/citations only, no private placement keys; no embeddings/model selection. Agent: scenarios only, existing typed tools/real IDs, no goal changes or writes; unknown evidence stays unknown. Evaluation: freeze development/validation/held-out groups, label synthetic vs human/expert evidence, no fabricated quality scores.

Validation acceptance: manifest inventory+byte hashes and baseline unchanged; schema registry/versions, duplicate IDs/JSON keys, all FK/source/license/review/asset gates, DAG/direction/mastery thresholds, content/metadata/citation consistency, enums, public/private leak negatives, canonical vectors, plan/time/prerequisites, split leakage and adversarial probe regression. Record Python/dependency versions, timings, PASS/FAIL/SKIPPED/BLOCKED. No changing tests merely for PASS. Deliver complete lessons, not outlines relabelled as complete; missing audio explicitly blocks listening publish.

Outstanding blockers: OPEN-01 key/score security; OPEN-03 ACL/semantic gaps; actual staging/REST RLS; absent migrations/adapters/importer; legacy rights/runtime gating; main Phase 2 acceptance and Phase 3 dependencies. [Blocker register](BLOCKERS.md). Codex owns application remediation in separately authorized phases, not Dots.

Owner decisions still required: accept review, approve proposed offline scope (or original larger scope), approve Dots schema extension strategy, choose authorized isolated integration environment later, and accept main-roadmap phase gates. No production migration/import/deployment/provider quota/cost action is approved by this handover. Stop after review; wait for owner.

Current application update: the separately approved [login repair](../AUTH_LOGIN_REPAIR.md) reports onboarding/profile migrations applied and one real account/emulator survey/Home/session path verified; catalog migration remains pending. Do not replay applied files or describe missing onboarding as a current blocker. Full A/B assessment/RAG security and dataset integration are still unverified. This review made no Cloud change.
