# Handover to Dots - approved offline Phase 4 scope

Owner approval: Phase 3.6 local testing is acknowledged; handover to Dots for offline Phase 4 is approved for exactly two units and ten lessons below. This approval does not approve staging, production, Phase 4.5 execution or an expanded pilot.

| Decision | Status |
|---|---|
| Offline Pilot Authoring | **CONDITIONAL GO** |
| Staging Integration | **NO GO** |
| Production Publishing | **NO GO** |

## Repository and pinned versions

- Repository: https://github.com/leduchai1784/StudyDeckAI
- Handover branch: `review/phase-3-6`.
- Application packaging baseline already pushed by owner: `63fb01d917ebffe8a2bda7c8a0613ad3c6618cb9` on `main`. The earlier audit/local-test baseline was `42a49eee9dd1ef161309becd42a515420d25dbc1` plus then-uncommitted remediation, now included in the packaging baseline. Source is not redeveloped by this handover commit.
- Dataset branch: `dataset`, pinned commit `0e5c097e5785f6e5c0ac24d3e1e5744f37ffb951`. [Dataset root](https://github.com/leduchai1784/StudyDeckAI/tree/0e5c097e5785f6e5c0ac24d3e1e5744f37ffb951/studydeck-data).
- Reviewed schema, dataset, curriculum and source-registry versions: **1.0.0**, usable for conditional offline shared/practice drafts only. No schema is production-approved by this handover.
- Validator-only patch **1.0.1** and Agent extension **1.1.0** are proposals for review, not approved replacement schema versions. Submit explicit versioned changes/new commit and compatibility notes. Do not silently change required fields, enum meanings or closed v1 payloads.

Do not merge orphan histories, revive the old data/studydeck-dataset branch, change curriculum IDs/graph, or treat this document as permission for application migrations/imports/publishing. Dots works offline on dataset content and required validator/contract proposals; Codex has not modified dataset branch.

## Exact pilot content scope

| Unit ID | Lesson IDs |
|---|---|
| `unit.a1.first-meeting` | `lesson.a1.first-meeting.foundation`<br>`lesson.a1.first-meeting.listening`<br>`lesson.a1.first-meeting.reading`<br>`lesson.a1.first-meeting.speaking`<br>`lesson.a1.first-meeting.writing` |
| `unit.if.campus-registration` | `lesson.if.campus-registration.foundation`<br>`lesson.if.campus-registration.listening`<br>`lesson.if.campus-registration.reading`<br>`lesson.if.campus-registration.speaking`<br>`lesson.if.campus-registration.writing` |

These IDs resolve to the pinned curriculum and must be preserved verbatim. Author ten complete lesson-content drafts, not outlines relabelled as complete. The existing 350 outlines remain a curriculum baseline, not released lesson bodies. No expansion to four units/twenty lessons is authorized. Supporting vocabulary, examples, grammar, questions and shared RAG/evaluation drafts must serve these units, remain explicitly reviewed and stay within this pilot.

## Three mandatory RAG semantic fixes

| Rule | Required validation | Regression fixture |
|---|---|---|
| Review status | Document/chunk top-level review_status equals metadata.review_status and is consistent with parent lifecycle; ACTIVE chunk cannot use draft/withdrawn parent | `reviewer-rag-review_status` |
| Content version | Top-level content_version equals metadata.content_version; chunk document/version lineage matches the referenced document, source and license | `reviewer-rag-content_version` |
| Topic | topic is a registered tag and belongs to knowledge_tags; all tags are registered; chunk topic and tag subset agree with parent | `reviewer-rag-topic` |

Full synthetic bundles with recomputed valid record checksums: [rag-semantic-fixtures.json](contract-proposals/rag-semantic-fixtures.json). Reproduce using the pinned validator before changing it; each bundle must become REJECTED for the intended semantic reason, not an unrelated structural/checksum error. Add further negatives for unknown parent, parent/version/source/license mismatch, withdrawal, unapproved rights and scorer-only content. Metadata language/license parity must also hold.

The application guard rejects these three cases locally, but the pinned dataset validator still accepts all three: **PENDING_DOTS** until verified on a new dataset commit. Preserve baseline 102 fixture cases and five unit-test methods and report added totals honestly. Production admission must reject draft/restricted/withdrawn/synthetic/unreviewed or unlicensed content and all private assessment source material. No RAG engine or embeddings are authorized.

## Two missing Agent contracts - change requests, no runtime tools

Confirmed missing names from eleven required tools minus the actual nine variants: **get_knowledge_mastery**, **get_assessment_results**.

| Tool | Input / output proposals | Boundaries |
|---|---|---|
| get_knowledge_mastery | [Input](contract-proposals/get_knowledge_mastery.input.schema.json), [output](contract-proposals/get_knowledge_mastery.output.schema.json): objective/tag IDs + as_of; nullable mastery with evidence IDs/count, method/version and timestamp | Verified session owner/current consent; future mastery/trusted-attempt dependencies; no evidence means unknown/null, never invented mastery |
| get_assessment_results | [Input](contract-proposals/get_assessment_results.input.schema.json), [output](contract-proposals/get_assessment_results.output.schema.json): assessment IDs, limit/cursor; actual released attempt outcomes, content version, score provenance and local score scope | Owner-scoped results, authorized release of feedback; no keys/private rubric/raw answers; legacy score remains unverified |

Both tools are read-only and idempotent reads; owner and cursor/cache scope derive from verified session, never caller user_id. Typed safe errors include UNAUTHENTICATED, FORBIDDEN, CONSENT_REQUIRED, INVALID_ARGUMENT, NOT_FOUND, DEPENDENCY_UNAVAILABLE, VERSION_CONFLICT and RATE_LIMITED. Missing implementations return unavailable/unknown, not fake evidence. Database dependencies, error behavior, side effects and idempotency: [Agent contract review](AGENT_TOOL_COMPATIBILITY.md).

[Eight proposal fixtures](contract-proposals/agent-fixtures.json) cover valid inputs, owner-forgery fields, unknown mastery, fabricated evidence, dependency errors and answer leakage. They pass structurally; runtime ownership is not verified. Preserve old nine variants. Negotiate a versioned extension before using either new tool_name in v1 scenarios. Event semantics, case-origin metadata and future plan confirmation/update-idempotency proposals remain review work, not permission to implement an Agent.

## Typed ID mapping contract

Dataset external IDs remain exact opaque strings. Persist namespace/entity/external -> existing typed internal key. Course/lesson/vocabulary use existing UUIDs; EduWord uses existing integer IDs. Enforce a unique external key and unique target per namespace/entity, exactly one typed target, real FK, immutable mapping, same-version/same-hash idempotency, conflict on changed target/hash or version downgrade, and transactional rollback on invalid references/conflicts. Do not derive IDs from title/order or coerce unsupported IDs to zero.

Pending local-only bridge: [typed identity migration](../../supabase/migrations/20261213120639_typed_content_identity.sql), [design](ID_MAPPING_DESIGN.md). Dots must not generate new internal UUIDs or apply it. Text/bigint and future entity bridges require explicit design. Importers must not overwrite progress, favorites, SRS, assessment/quiz history, completed lessons, plan state or lastStudiedIndex; existing deck order/version semantics remain intact.

## Public/private assessment rules

Public question DTO contains only question_id, question_type, question_text, question_options and display_metadata. No correct_answer, accepted_answers, answer key flags, private rubric, scoring evidence or private transcript in public client payload/cache/log/assets/RAG. Real confidential placement authoring/keys must stay outside the public repository. Synthetic practice fixtures must be clearly labelled.

The pending [security migration](../../supabase/migrations/20261213120638_assessment_security_remediation.sql) isolates scorer keys/permissions and server Reading scoring. It was verified locally, not applied to production. Identity comes from auth.uid; client submits answers only, never trusted user_id/score/accuracy/mastery/band. Immutable attempt/version, consent, ownership, replay/idempotency, expiry/revocation and one-result checks apply. Preserve existing history with legacy-unverified provenance. Legacy practice assets/local scores are not confidential placement or trusted assessment evidence. See [security report](SECURITY_FIX_REPORT.md) and [Reading integrity](READING_SCORE_INTEGRITY.md).

## Hash, asset, license and lifecycle requirements

Use unchanged Python-v1 canonical record hashing: remove metadata.checksum only; UTF-8 JSON, sorted keys, compact separators, ensure_ascii=False, reject NaN/Infinity. No record Unicode normalization. File/asset SHA-256 uses original bytes including BOM/newlines. Dart/PostgreSQL agree on identical bytes but native number serialization differs in five measured comparisons; never substitute native jsonEncode/jsonb::text for authoritative record hashing. [Parity report](HASH_PARITY_REPORT.md).

AVAILABLE assets require actual HTTPS media, verified byte checksum, MIME/decoder, duration where relevant, provenance, license and availability. Missing audio stays NOT_PRODUCED without a fabricated URL; draft listening may be authored but cannot publish until real approved audio exists. No invented audio, scores or user progress. Original/licensed media only; source approval is not blanket reuse permission. Record per-field meaning/example/translation/asset rights, attribution, source revision and human review evidence. TID crawl/copy is excluded from new content, RAG and evaluation.

Keep review DRAFT/VALIDATED/NEEDS_REVIEW/APPROVED/REJECTED/ARCHIVED separate from readiness OUTLINE_ONLY/CONTENT_DRAFT/CONTENT_VALIDATED/CONTENT_APPROVED/PUBLISHED. VALIDATED is technical validation only. AI-assisted text is labelled and human-reviewed; synthetic learners/cases never become real user data or objective AI-quality results.

## Pilot handback acceptance

1. Exactly the two units/ten existing IDs; complete lesson drafts with valid body/activity/objective/tag references, unchanged curriculum graph/prerequisites and explicit content versions.
2. A new pinned dataset commit, exact manifest inventory and byte checksums, documented schema/dataset/curriculum/registry versions, no duplicate IDs/dangling references/hard cycles.
3. Original validation baselines plus all three new RAG semantic negatives and approved/deferred Agent contract fixtures. Report PASS/FAIL/SKIPPED/BLOCKED, commands, Python/dependency versions and times; no weakening tests to force PASS. Windows requires documented UTF-8 mode and tzdata setup.
4. Provenance/license/reviewer evidence per content/asset/version; honest missing-media state. No real learner data, secrets or confidential placement keys. No synthetic fixtures promoted to released learner content.
5. Recommendation features reference real eligible ready lesson IDs, fit prerequisites/time, and never treat scheduled prerequisites as passed. RAG is shared authored content only; private ownership contracts remain deferred. Agent/evaluation work is labelled offline schema/scenario authoring, not engine execution or quality claims.
6. Dots returns its versioned changes/new dataset commit for review. Offline authoring approval does not authorize imports, publishing, Cloud changes, provider calls/costs or Phase 4.5. Staging must satisfy actual REST/RPC/GoTrue/RLS/Storage and importer/concurrency/progress acceptance separately.

## Evidence and stop boundary

Recorded local results: 178 Flutter, 61 backend, 41 tool tests, 49 SQL checks, 102 dataset fixtures and five unit tests PASS; analyze clean. Three RAG guard regressions/eight Agent proposal fixtures pass locally, while three upstream semantic requirements remain pending. [Regression report](REGRESSION_TEST_RESULTS.md), [blockers](BLOCKERS.md), [runtime checklist](STAGING_SECURITY_CHECKLIST.md).

Owner approval is granted for this handover and conditional offline authoring only. No additional owner confirmation is needed to read/use this scope; unresolved schema extensions, integration, migration and production decisions are separate. Codex stops after publishing this documentation branch. No main merge, dataset edit, production migration/import or Phase 4.5 implementation is part of this handover.
