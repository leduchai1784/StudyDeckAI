# Onboarding practice priority — 2026-12-15

IMPLEMENTED / LOCAL_VERIFIED. Owner explicitly requested the Flutter change and then authorized changing Cloud at the same time. The bounded Cloud migration was APPLIED and its eight postflight checks passed. This does not accept a whole phase or establish a real Google/user-save device acceptance.

## Behavior and data

The first three questions, four-step count, current card/scroll style and Google-only sign-in remain. Question 4 is “Bạn muốn luyện phần nào trước?” with the requested description, seven single choices and no initial selection. The choices use `vocabulary`, `grammar`, `listening`, `speaking`, `reading`, `writing`, `no_preference`, separately from their Vietnamese labels. Continue requires a valid persisted choice.

The summary shows “Ưu tiên luyện tập” and the Vietnamese label. Editing opens question 4 with its saved choice and returns to the summary; Back and cancelled Google sign-in preserve answers. A pending-sync notice is shown until the setup is confirmed saved.

Draft schema 4 reads schemas 1–4. A real old `referral` answer is archived in `legacyAnswers`; the first three answers remain and the fourth must be selected again. Referral is never interpreted as a skill. Server responses use `practice_priority`; the existing `preferred_skills` array holds a single selected skill, or an explicit empty array for `no_preference`. The server response distinguishes no preference from an unanswered question. Completed/legacy server accounts keep their existing completion status and are not forced through onboarding again.

After a confirmed Cloud write, the client checks draft ID, all responses, duration, completed timestamp and the `preferred_skills` projection before clearing the account's draft. Home restores the saved priority from the authenticated account's server record. Before confirmation, the existing account-scoped draft retains the choice for retry; there is no false “synced” state or referral-field fallback.

## Cloud change and safety

Preflight queried the actual linked project `sxrbxlsuuqidjrpgzxwb`, confirmed `preferred_skills` exists, and reviewed the existing RPC, validator, constraints, grants and RLS. An initial public metadata probe returned 401; it was not used as schema evidence. Authenticated CLI metadata supplied the verified schema.

Only migration `20261215142040_onboarding_practice_priority.sql` was applied, pinned to SHA256 `73bb92dc98baf63ae43398052e3d0eccd7547beee337294d6516f80e74cb0fdf`. It reuses existing columns, expands validation for the new four-field response, and adds `complete_learner_onboarding_priority`. The old referral RPC/records remain compatible. The new RPC derives ownership from `auth.uid()`, rejects anonymous users and owner mismatch, and retains the existing consent, row-lock, idempotency and explicit profile-replacement checks. No bulk row update or new paid service.

All eight Cloud postflight checks were true: seven valid codes, invalid-code rejection, 60-minute rejection, old-referral acceptance, anon denied, authenticated execute granted, RLS enabled, migration ledger recorded. Existing learner row count and full row hash, table columns/constraints, existing table grants and RLS were unchanged. The exact migration was recorded in the ledger in the same transaction. Other pending migrations were not applied. No real learner response was deliberately changed.

## Home

The existing Start action keeps its order: continue the existing deck → due flashcard review → first real content for the saved priority → existing default catalog. `no_preference`, no saved choice, empty catalogs, malformed results, timeout and read errors use the default. No learning events, scores, synthetic content, skill restrictions or AI request are introduced.

The resolver reads only the selected existing source: ready CEFR vocabulary or sanitized grammar catalog, published Listening tests, public Reading catalog, existing Speaking topics, or Writing prompts. Vocabulary/Grammar/Speaking/Writing use existing content routes; Reading opens the selected catalog item, and Listening opens the existing list containing the suggested test. Existing content and assessment gates remain.

## Verification

- `flutter analyze --no-pub`: **no issues**, final run 4.8s.
- Final combined Flutter suite: **268 PASS** (41s). Includes old-draft repair, stable codes, no default/disabled Continue, summary edits, Back/restart persistence, cancelled Google retaining answers, completed-account routing, account switching, server read-back and retry, Home precedence/default and real catalog adapter checks, Reading initial-item navigation, light/dark and small-screen/large-text layouts.
- Raster review: **7 PASS** using `CAPTURE_ENTRY_UI=true`, `REVIEW=practice-priority`. Inspected question 4 and summary images in `scratch/entry-practice-priority-*.png`; these use labelled test fixtures and are not native/device evidence.
- `node tool/test_onboarding_priority.mjs`: **4 groups PASS**, actual migrations on disposable PostgreSQL. Checks legacy compatibility, seven codes, malformed/mixed/60-minute rejection, RLS, cross-owner/anonymous rejection, consent, idempotency, completed-profile protection, no-preference persistence and migration replay preservation.
- Cloud migration/postflight: **8 checks PASS**, existing learner hashes and table security unchanged.
- Scoped `git diff --check`: PASS. Dart files formatted. `analysis_options.yaml` excludes temporary `scratch/**` worktrees to keep archived snapshots from resolving against the current package; application/test sources remain analyzed.

Earlier runs exposed stale test expectations and scratch-worktree enum references; those were addressed, and the final combined checks above passed. Initial failures are not counted as PASS.

Native APK build/install result is recorded in CURRENT_STATE. Not verified: a new real Google OAuth callback followed by a successful user save against Cloud, real-device end-to-end traversal, and live catalog first-lesson routing across all six skills. Cloud verification checks the deployed contract/security, not an actual signed-in user mutation. No Git commit/push or application/Edge deployment.

## Changed files for this task

- Contracts/state: `lib/features/onboarding/domain/practice_priority.dart`, `survey_step.dart`, `onboarding_questions.dart`; `lib/services/survey_service.dart`, `learner_setup.dart`; `lib/models/learner_onboarding.dart`.
- UI/routes: `lib/features/onboarding/screens/survey_question_screen.dart`; `lib/features/placement_test/screens/survey_referral_screen.dart` (legacy wrapper now renders priority), `survey_summary_screen.dart`; `lib/app/routes/app_router.dart`, `user_routes.dart`. `/survey-priority` is the active fourth screen; `/survey-referral` remains a compatibility redirect.
- Home/content: `lib/services/first_lesson_service.dart`; `lib/features/home/screens/home_screen.dart`; `lib/features/skills/reading/screens/cloud_reading_screen.dart` (selected-item handoff only).
- Cloud/tooling: the migration above; `supabase/tests/onboarding_priority_preflight.sql`, `onboarding_priority_verify.sql`; `tool/onboarding_priority_cloud.py`, `test_onboarding_priority.mjs`; `analysis_options.yaml`.
- Existing tests updated: `test/unit/onboarding_draft_test.dart`, `authentication_state_test.dart`; `test/features/onboarding_six_steps_test.dart` (historical filename; tests the current four steps), `login_screen_test.dart`, `cloud_reading_screen_test.dart`; `test/visual_review/entry_visual_review_test.dart`.
- New tests: `test/unit/practice_priority_test.dart`; `test/features/first_lesson_home_test.dart`, `first_lesson_catalog_test.dart`.
- Documentation: this report and bounded entries in `CURRENT_STATE.md`, `TASKS.md`, `CHANGELOG.md`. Pre-existing uncommitted content, Welcome and other application work were preserved.

Artifact/device follow-up: debug APK build PASS34.7s; adb install-r Success on emulator-5554; cold launch Status ok/Complete5223ms. Existing storage/session retained. Full native guest/Google/save traversal was not run.
