# OPEN-01 — P0 placement / assessment security

## Approved handover status - 2026-12-13

The owner acknowledged Phase 3.6 local testing and approved handing the remediation to Dots for offline Phase 4, limited to two units and ten existing lesson IDs. Offline Pilot Authoring remains **CONDITIONAL GO**; Staging Integration **NO GO**; Production Publishing **NO GO**. [Authoritative scope and acceptance](HANDOVER_TO_DOTS.md).

Publication branch: `review/phase-3-6`, based on application commit `63fb01d917ebffe8a2bda7c8a0613ad3c6618cb9` already pushed by the owner. Local execution results below were recorded before that packaging commit; this documentation publication does not claim a new runtime test. Earlier pending-owner wording is historical and superseded only for this handover/offline scope. Staging, upstream dataset fixes and all production restrictions remain unchanged. No Phase 4.5 execution is authorized.

---

## Phase 3.6 current update

Original three exploits reproduced before edits. Additive [migration](../../supabase/migrations/20261213120638_assessment_security_remediation.sql) and public DTO now LOCAL_VERIFIED by 49 SQL checks plus Flutter regressions; original anon/auth key reads and direct own Reading score INSERT denied. Private key tables/scorer permission, raw/star/composite queries, column grants and nested JSON guarded; existing history retained. [Fix report](SECURITY_FIX_REPORT.md), [Reading flow](READING_SCORE_INTEGRITY.md).

STAGING_SECURITY_NOT_VERIFIED remains; no Cloud apply. Legacy source columns remain quarantined, and legacy practice assets/caches are not confidential placement content. No real placement test was enabled. Current security implementation does not certify natural-language/HTML content review or deployed PostgREST/Storage. Owner acceptance and actual runtime denial matrix still required.

---

Historical Phase 3.5 findings below are retained; the Phase 3.6 update above supersedes their current remediation status.


**SECURITY_BLOCKER. STAGING_SECURITY_NOT_VERIFIED.** Placement is unavailable in current UI, but generic question/catalog infrastructure is unsafe for real confidential exams. No real placement answers identified in enabled placement flow; this does not certify every legacy exercise as safe/private.

| Surface | Evidence / finding |
|---|---|
| Question table | [supabase/migrations/20261212044447_studydeck_initial_schema.sql:111](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L111): correct_answer in same row as public content |
| Grants/RLS | [supabase/migrations/20261212044447_studydeck_initial_schema.sql:550](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L550): whole-row SELECT for anon/authenticated; parent visibility exposes questions |
| Pending catalog gate | [supabase/migrations/20261212161000_approved_catalog_access.sql:31](../../supabase/migrations/20261212161000_approved_catalog_access.sql#L31): restricts rows to approved, not columns. An approved answer remains exposed |
| Reading | [supabase/migrations/20261212044447_studydeck_initial_schema.sql:399](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L399): correct_answer/explanation stored with questions |
| Listening | [supabase/migrations/20261212044447_studydeck_initial_schema.sql:227](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L227): correct_answer, alternative_answers, transcript_evidence; sections.full_transcript readable when visible |
| DTO | [lib/models/question.dart:8](../../lib/models/question.dart#L8): required key and toJson serialize it |
| Practice scoring/cache | [lib/features/skills/reading/models/reading_test_model.dart:40](../../lib/features/skills/reading/models/reading_test_model.dart#L40); [lib/features/skills/reading/screens/reading_result_screen.dart:307](../../lib/features/skills/reading/screens/reading_result_screen.dart#L307): local answer comparison and stored result answer data |
| Placement UI | [lib/features/placement_test/screens/ai_assessment_screen.dart:1](../../lib/features/placement_test/screens/ai_assessment_screen.dart#L1): unavailable, no real test/scoring request |
| Own results | [supabase/migrations/20261212044447_studydeck_initial_schema.sql:566](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L566): authenticated may INSERT own reading/listening/dictation results including score; ownership is not score authenticity |
| Cross-user outcomes | [supabase/migrations/20261212044447_studydeck_initial_schema.sql:560](../../supabase/migrations/20261212044447_studydeck_initial_schema.sql#L560): ownership predicate + pending consent; quiz_results no client INSERT/UPDATE grant |
| RPC / storage | Existing consent RPCs check session identity; no scorer RPC or app Storage policy in migrations; no deployed assessment endpoints established |
| Logs / analytics | No enabled placement scoring/logging/analytics pipeline found. Existing result cache includes answers; never reuse for confidential placement. No real logs/tokens inspected |

Local reconstruction applies all four migrations and uses disposable synthetic users/claims; 8 security assertions: 5 pass, 3 fail. Anon and A read SYNTHETIC_SENTINEL answer; A can self-award own Reading score. A cannot read B's quiz result, forge B's Reading owner, update quiz results, or call anon consent RPC; service role can read scoring sentinel. [Reproducer](placement_probe.mjs), [actual results](evidence/local-placement-probe.json). This is not HTTP/PostgREST/GoTrue or Cloud RLS verification. Service role used as a synthetic DB role only, no key.

Proposed Public Question DTO: question_id, question_type, question_text, question_options, display_metadata only. Normalize schema question_payload to this DTO; exclude metadata/source/evidence/private rubric, answer keys, alternative/accepted answers and transcript. Validate strict allowlist recursively; question options never embed key flags.

Private Scoring DTO: question/version, correct_answer or accepted_answers, scoring_rules, answer_evidence, scorer-only rubric; unexposed schema with revoked anon/authenticated schema/table/function access. A safe view alone is insufficient while raw table grants remain. Public RPC/view must obey caller authorization (security invoker where suitable); any security-definer scorer has fixed search_path, explicit grants and authenticated attempt ownership. [Supabase column permissions](https://supabase.com/docs/guides/database/postgres/column-level-security), [view/RLS behavior](https://supabase.com/docs/guides/database/postgres/row-level-security).

Future scorer authenticates JWT and consent; derives owner server-side; checks immutable question/assessment version, attempt state/deadline, idempotency/replay and allowed reveal time. Store raw submissions as user input, trusted scores as server-only output. Reveal only policy-approved feedback after submission. Do not trust request-body user_id, client is_correct/score, or profile placement_result. No service-role key in Flutter; preserve disabled gateway. Real placement keys must be authored/stored privately outside this public repository; fixtures can remain synthetic and clearly labelled.

Future authorized local Supabase/staging HTTP matrix: anon/A/B/scorer × raw SELECT `correct_answer`, `select=*`, embedded relationships, views/RPC direct invoke, private Storage object, forged owner, result INSERT/UPDATE, early transcript/key reveal, stale/replayed attempt. Expected 401/403 or no row for cross-user SELECT, never absent-table 404 counted as denial. Compare body field allowlist and verify B unchanged. Test signed URL expiry/revocation. All these HTTP cases BLOCKED here: no authorized staging credentials. Do not use the single production project as staging.

Owner/manual action now: keep placement disabled and import prohibited. In Dashboard read-only, later verify API exposed schemas, Data API grants, policies, function privileges and private bucket settings. Changes require separate action-specific approval in the proper main-roadmap phase. Remediation acceptance requires local negative assertions plus actual authorized HTTP A/B/scorer tests before trusted assessment integration.
