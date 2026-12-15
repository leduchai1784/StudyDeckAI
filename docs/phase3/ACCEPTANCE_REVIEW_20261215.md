# Phase 3 acceptance review — 2026-12-15

**PARTIAL / NOT PASS.** Read-only Cloud metadata and current local checks do not establish full integration/device acceptance. Phase 0–2 remain owner-accepted DONE; no later phase is opened by this review.

## Confirmed integration blockers

- Cloud migration ledger still contains only `20261212044447`, `20261212150900`, `20261212160000`, `20261214033009`. The prepared package in `cloud-package-manifest.json` remains proposal-only; no Cloud apply occurred.
- A live `pg_proc` lookup found none of the six public RPC names used by the current catalog/assessment path: `get_catalog_lessons`, `list_server_assessments`, `get_server_assessment`, `begin_assessment_attempt`, `submit_assessment_answers`, `get_assessment_review`. See `lib/services/cloud_learning_catalog.dart` and `lib/services/assessment_service.dart`. Local tests with mocked RPCs or migrated local databases do not close this source/Cloud mismatch.
- Live `learner_onboarding_study_minutes_check` allows only 5/10/15/30. Current six-step UI offers 60 minutes; `20261214160822_phase3_assessment_finalization.sql` prepares compatibility but is not deployed. A 60-minute onboarding submission cannot satisfy the current Cloud constraint.
- Live column privileges still allow anon/authenticated SELECT on `questions.correct_answer`, `reading_questions.correct_answer`, `listening_questions.correct_answer`, `listening_sections.full_transcript` and `listening_questions.transcript_evidence`. RLS still determines row visibility; this metadata check did not fetch answers or demonstrate an exploit. The reviewed quarantine/server-scoring boundary is not yet Cloud-verified.

## Executed local checks

- `flutter analyze --no-pub`: PASS, no issues (61.2s), completed outside sandbox. The initial stalled sandbox invocation was interrupted and is not counted as PASS.

- `flutter test --no-pub test/unit/authentication_state_test.dart test/unit/onboarding_draft_test.dart test/unit/assessment_service_test.dart test/features/account_switching_test.dart test/features/onboarding_six_steps_test.dart --reporter compact`: **118 PASS**, exit 0. Controlled dependencies, not new live OAuth/RPC acceptance.
- `node tool/test_phase3_finalization.mjs`: **52 PASS / 0 FAIL**, exit 0 on completed rerun, including local physical backup/restore verification. Initial sandbox execution reached the assertions but failed writing its report with EPERM; it was not counted as a successful command. Rerun updated `finalization-tests.json`. Local restore evidence does not certify Cloud recovery.
- `python -B tool/check_assessment_boundary.py`: PASS; 133 reachable source files, zero reachable key banks/bundled key assets. Static source/manifest scope only, not fresh APK inspection.

## Retained evidence and remaining acceptance

`real-auth.json` records two distinct Google accounts and eight real profile/onboarding RLS checks. Its `restored_sdk_session_server_validated` is false and post-restart markers are empty. This is useful existing integration evidence, not full restart/onboarding/consent-sync acceptance or live assessment authorization.

Before Phase 3 acceptance: reconcile and review the exact Cloud package and recovery plan; obtain action-specific migration authorization before applying; verify deployed catalog/assessment/consent/ownership with real sessions; finish the native session/restart/onboarding matrix and owner acceptance. No database mutation, generation, login, deployment, commit or push was performed by this review. Existing uncommitted work is preserved.
