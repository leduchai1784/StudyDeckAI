# Grammar catalog download — 2026-12-15

Status: INTEGRATION_VERIFIED for Cloud grammar download. Owner approved continuation ("duyệt làm tiếp") after reviewing the SQL. No phase acceptance or additional feature scope inferred.

## Applied result

Applied the bounded SQL successfully on the single linked project `sxrbxlsuuqidjrpgzxwb`. Existing Flutter grammar download now passes: 31 lesson payloads exactly equal the source dataset after scoring-field removal; 7,246 subtopic questions retained and question models have no local answer keys. No Flutter source edit, new APK or reinstall was necessary.

Preflight discovered that Cloud courses/lessons do not have the local proposal's `review_status` columns. The first read-only preflight failed with 42703; nothing was applied. Adapted the SQL to read optional status through `to_jsonb`, retaining rejection where status exists. Added exact source SHA256 and owner-authorization metadata checks so only the already owner-published grammar release is eligible even on the current schema. Rechecked both schema variants locally before applying. No review columns, RLS policies or content rows were added or modified.

Final applied SQL SHA256: `4d482fcc2de26573f6cea8cd1b2c89a01f971c33799157aba801b30450dfc670`.

Final checks:

- `node scratch/test_grammar_catalog_proposal.mjs`: **11 PASS**, including the original nine checks plus unknown source-hash rejection and current Cloud schema without review columns.
- Same opt-in Flutter live grammar test quoted below: **1 PASS**, real public Data API/RPC transport; all 31 sanitized payloads compared, 7,246 questions parsed. Earlier PGRST202 is resolved for this flow.
- Live pre/post metadata comparison: catalog totals unchanged at **7 courses / 95 lessons / 15,960 vocabulary**; grammar release and its 31 lessons unchanged; table SELECT grants, RLS policy definitions and columns unchanged. Exactly three target functions added. New private reader callable by anon/authenticated, sanitizer denied; existing private onboarding validator remains denied to both.
- `git diff --check`: PASS. No app source edits, formatter/analyzer/build/install repeats, learner writes, provider requests or Git publication.

Private preflight/postflight receipts and recovery SQL are ignored under `scratch/grammar-cloud/`. Existing Cloud raw lesson SELECT grants remain a separate security dependency, unchanged by this repair; this result certifies the sanitized RPC path only. Native Grammar screen rendering and authenticated SDK/device use were not observed in this task. Open Learning → Grammar or use its retry/refresh to load the now-available API.

Builder's CEFR source/tests and shared CURRENT_STATE/TASKS/CHANGELOG files remain untouched per active claims. This separate report and grammar state hold the completion evidence for later shared-summary integration.

## Original investigation and approval record

The paragraphs below record the initial blocked state and the reviewable proposal. The applied result above supersedes the former pending-approval/download blocker.

The app already calls `CloudLearningCatalog.load('grammar')` from `GrammarLessonsRepository.getAllLessons`. A fresh read-only test failed with PGRST202: Cloud has no matching `public.get_catalog_lessons(p_course_id,p_offset,p_limit)` in its Data API schema cache. No raw grammar fallback was introduced.

## Concrete proposed repair

[SQL proposal](sql/GRAMMAR_CATALOG_READ_PROPOSAL.sql) adds a recursive scoring-field sanitizer, a private bounded catalog reader and the public invoker RPC matching the existing Flutter contract. The privileged reader is limited to the owner-published `studydeck.catalog.v1.grammar` namespace with ready release metadata, approved/pending records and grammar lesson envelopes. It returns IDs, ordering and sanitized content only. No table/data writes, RLS changes, raw-content grants, onboarding changes or grading endpoints. Existing raw-content exposure, if present on Cloud, is not remediated or certified by this bounded repair. Practice scoring remains dependent on the existing assessment scope.

The proposal uses CREATE rather than REPLACE so an unexpected existing function aborts the transaction. It grants private-schema usage and execute on the bounded reader to anon/authenticated; preflight must inspect existing schema privileges/functions before this grant. Its SECURITY DEFINER boundary requires deliberate review; no arbitrary course or learner query is accepted.

## Actual verification

- `flutter test --no-pub test/unit/cloud_learning_catalog_live_test.dart --dart-define=LIVE_CATALOG_READ=true --plain-name "live grammar RPC retains 31 answer-free grammar lessons"`: FAIL, PGRST202. Read-only Cloud, no account/provider requests.
- `node scratch/test_grammar_catalog_proposal.mjs`: 9 PASS against disposable local PostgreSQL/PGlite and the real local grammar dataset. Covers all 31 lesson payloads, 7,246 subtopic questions, pagination/order, anon/authenticated equality, nested scoring-key removal, raw-table denial, unknown/other courses, invalid pages, unpublished releases and rejected lessons.
- These local tests use a minimal schema, not the current Cloud policies/grants. They do not establish Cloud/device verification. No build/install was run while Builder handles CEFR.

## Approval and execution boundary

Root AGENTS.md requires: "No ... Cloud migration ... without explicit action-specific authorization." The download request authorizes investigation and local preparation; this separate API/schema write awaits approval of the exact linked SQL.

After approval: inspect live function definitions/privileges and the grammar release without fetching answer keys; save private recovery definitions for any affected privileges; stop on unexpected dependencies. Execute only this proposal on project `sxrbxlsuuqidjrpgzxwb`, then rerun the same live Flutter test. No broad pending migration is required by this proposal. Do not apply the existing assessment-finalization migration as a shortcut.

Manual path if needed: [Supabase SQL Editor](https://supabase.com/dashboard/project/sxrbxlsuuqidjrpgzxwb/sql/new), confirm StudyDeckAI project, review and run only the linked SQL after approval. Keep query results and backups private. Refresh Learning → Grammar after successful live verification. Native content rendering remains unverified until observed; no app reinstall is required merely to make this server RPC available to the already-connected source.

Builder owns CURRENT_STATE/TASKS/CHANGELOG and shared catalog source/tests during CEFR work. This separate report supplies the grammar evidence without overwriting those claims. No commit/push, Cloud mutation, deployment or provider call performed.
