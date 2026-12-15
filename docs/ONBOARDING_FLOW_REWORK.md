# Onboarding flow rework — 2026-12-15

Base SHA: `c0b2ba675628f770dfab19daea741a6e58cf1cbc`. Branch: `fix/onboarding-consistent-flow`. Initial working tree was clean. Owner explicitly authorized this bounded Flutter onboarding task; no schema/API/OAuth/RLS/catalog/AI changes or Cloud writes are authorized.

## Audit before implementation

```mermaid
flowchart TD
  Entry[/entry] --> Load[/setup-loading: LearnerSetup.refresh]
  Load --> Guest[/onboarding: Welcome]
  Guest --> Login[/login: Google + consent]
  Guest --> Resume[SurveyService.resumePath]
  Resume --> Goal[/survey-goal]
  Goal --> Level[/survey-level]
  Level --> Target[/survey-target]
  Target --> Skills[/survey-skills]
  Skills --> Time[/survey-time]
  Time --> Preferences[/survey-preferences]
  Preferences --> Summary[/survey-summary]
  Summary --> Login
  Login --> Profile[Read learner_onboarding]
  Profile --> Consent[/consent if required]
  Profile --> Claim[/setup-conflict: explicitly claim guest draft]
  Claim --> Sync[complete_learner_onboarding + read-back]
  Profile --> Resume
  Sync --> Home[/ only after confirmed save]
  Profile --> Home
  Load --> Error[/setup-error: retry]
```

`SurveyService` persists versioned drafts in SharedPreferences (`studydeck_onboarding_drafts_v1`), keyed by guest or authenticated account ID, with archived conflicts. `OnboardingController` reads/writes this service; survey routes share `SurveyQuestionScreen`. Goal/level/time wrapper screens remain route-compatible. `/survey-referral` aliases preferences; `/survey-start` is a legacy unavailable-test screen, blocked by setup guards until ready. No guest survey Cloud writes exist. `LearnerSetup` owns consent, claim/conflict confirmation, idempotent submit, server read-back and routing status. Errors have their own route; they are not interpreted as incomplete profiles.

Audit gaps: Welcome prioritizes Google; summary uses a fixed CTA and inline action; time permits 60 despite server accepting 5/10/15/30; editing goal can invalidate target and lose the return-to-summary path; incomplete server responses are not restored; completed accounts can be interrupted by pending guest intent. Existing account-scoped drafts, conflict handling and server-confirmed completion will be preserved.

## Implemented journey

```mermaid
flowchart TD
  Welcome[Welcome: Bắt đầu / Đăng nhập] --> Resume[Restore local owner-scoped draft]
  Resume --> Six[6 existing questions: goal, level, target, skills, time, preferences]
  Six --> Summary[Review every answer; tap to edit]
  Summary --> Edit[Edit one question; keep other answers]
  Edit --> Summary
  Summary --> Session{Valid authenticated session?}
  Session -->|No| Google[Google + existing consent rules]
  Google --> Cancel[Cancel/error: preserve draft, retry]
  Cancel --> Summary
  Google --> Profile[Load server onboarding]
  Profile -->|Already complete| Home[Home]
  Profile -->|Incomplete guest transfer| Claim[Explicit account claim confirmation]
  Profile -->|Incomplete account| Resume
  Claim --> Save[Existing RPC + confirming read-back]
  Session -->|Yes: Hoàn tất thiết lập| Save
  Save -->|Confirmed| Home
  Save -->|Failure| Retry[Error/retry; keep owner draft]
  Retry --> Save
  Profile -->|Read error| ProfileError[Separate loading/error route; retry profile]
```

- Welcome prioritizes `Bắt đầu`, with the returning-account login link. Guest answers remain only in SharedPreferences until authenticated, consented and explicitly claimed for an identified account.
- All six required questions use shared option validation for UI, draft completeness, resume and pre-submit. Multi-select requires supported distinct values. An incompatible target remains visible after a goal edit, with `Cần chọn lại`; it is not silently removed. Original restored server response fields are retained as legacy metadata. `SurveyStep` moved to a dependency-free domain file and is re-exported from the existing service, preserving existing imports/routes.
- Summary supports incomplete repair, preserves selection state, shows `Đăng nhập để lưu` or `Hoàn tất thiết lập`, and uses a SafeArea bottom CTA. Navigation to login is guarded; authenticated submit is locked in both UI and setup service. Loading/profile failure/unfinished state remain distinct.
- Only 5/10/15/30 minutes are selectable/valid. An unfinished 60-minute draft resumes time, displays the exact requested message and retains all original answers until the user chooses. Completed server profiles, including historic 60-minute values, are untouched.
- Unfinished server answers seed only the same authenticated account when it has no local draft. Local edits, cleared choices and pending-submit idempotency are not overwritten. Completed accounts bypass pending guest intent and onboarding deep links. The referral alias still reaches the same guarded preferences route; no existing route was deleted.

## Existing backend integration blocker

**BLOCKED for live six-question completion, not integration-accepted.** The existing read-only evidence in [Phase 3 acceptance review](phase3/ACCEPTANCE_REVIEW_20261215.md) records that Cloud has not applied the six-question finalization migration. The deployed `20261212160000` onboarding validator expects the earlier four-field `goal/level/time/referral` response shape; the local `20261214160822` package introduces the six-question contract. Removing 60 fixes the time mismatch but does not fix that deployed response-shape mismatch. This task preserves all six fields and existing RPC/API; no migration, schema/RLS/OAuth/API change or Cloud test write was performed. The production save error keeps the draft and offers retry; it must not be reported as a successful live journey. Any backend rollout requires a separate owner decision.

## Verification

**Owner pause checkpoint:** owner requested saving progress and stopping after APK installation/launch. Work remains uncommitted on `fix/onboarding-consistent-flow`; no further work is running. Independent [source/contract review](ONBOARDING_FLOW_REVIEW.md) completed on the recorded 17-file manifest: restored-answer validation resolved, no additional blocking app defect identified; the deployed RPC incompatibility remains BLOCKED. Resume only when requested; no phase acceptance is implied.

| Actual command/check | Result and limits |
|---|---|
| `dart format` on changed Dart files | Completed. |
| `flutter test --no-pub test/unit/authentication_state_test.dart test/unit/onboarding_draft_test.dart test/features/login_screen_test.dart test/features/onboarding_six_steps_test.dart test/features/entry_sizing_test.dart test/features/ui_sizing_test.dart test/features/google_consent_sheet_test.dart test/features/account_switching_test.dart --reporter expanded` | 299 PASS / 2 FAIL, both enlarged-text 320dp summary header overflow. Log: ignored scratch/onboarding-final-tests.log. |
| `flutter test --no-pub test/unit/authentication_state_test.dart --plain-name "Summary Size" --reporter expanded` after header Wrap fix | All 4 PASS (320/390, light/dark, text scale 2, keyboard inset). Final full regression was not repeated at owner's request to speed completion; earlier full-run result is not relabeled PASS. |
| Focused authenticated-summary test | PASS after fixing test fake/real async coordination and session/timer cleanup; verifies single save and Home only after confirmation. No production behavior was weakened to pass it. |
| `flutter analyze --no-pub` | No issues found. |
| `python -B tool/scan_secrets.py`, `git diff --check` | Zero findings / PASS. |
| `flutter build apk --debug --no-pub` | Gradle produced fresh build/app/outputs/flutter-apk/app-debug.apk. Android SDK XML-version warning caused the PowerShell wrapper to report exit 1 despite the Built message; independent install/launch succeeded. |
| `adb -s emulator-5554 install -r build/app/outputs/flutter-apk/app-debug.apk` | Success; no application data reset. |
| `adb -s emulator-5554 shell am start -n com.example.studydeck_ai/.MainActivity`, UI dump/screenshot | Actual app visibly opened Home with the existing completed account and preserved 30-minute profile. Native returning-account restore observed. Initial UI dump ran before root was ready; retry succeeded. No logout, OAuth or deliberate Cloud write. |

APK SHA256: `8617d991b01eafab244fb00138611431f2c66fbb1c0b7ad36bf7cb6484daf155`. Source/test bundle marker: `ddd9e6418d59cf7a3fcadfe5da08fb6a5a1c151a3013645cba4c963dd28d3e7f`; exact local manifest scratch/onboarding-review-manifest.json. Changes remain uncommitted; no push/merge/deploy.

The earlier +286 regression was intentionally interrupted during owner-authorized [sandbox maintenance](WINDOWS_SANDBOX_REPAIR.md), never PASS. Its log remains separate. Native complete guest survey, process-kill/reopen of a guest draft, real OAuth, real Cloud save and the new integration fixture harness remain UNVERIFIED. Widget/unit fixtures cover disk restoration, Back/review edits, invalid legacy duration/options, submit cancellation/error/retry, duplicate submit, ownership and route guards. Fixture success does not establish compatibility with the old deployed RPC. Live completion remains BLOCKED; no phase DONE/owner acceptance is claimed.

## Changed files

Application: `lib/app/routes/app_router.dart`; `lib/features/onboarding/domain/onboarding_questions.dart`; new `lib/features/onboarding/domain/survey_step.dart`; `lib/features/onboarding/screens/onboarding_screen.dart`; `lib/features/onboarding/screens/survey_question_screen.dart`; `lib/features/placement_test/screens/survey_summary_screen.dart`; `lib/services/learner_setup.dart`; `lib/services/survey_service.dart`; `lib/shared/widgets/survey_progress_header.dart`.

Tests: `test/features/account_switching_test.dart`; `test/features/login_screen_test.dart`; `test/features/onboarding_six_steps_test.dart`; `test/features/ui_sizing_test.dart`; `test/unit/authentication_state_test.dart`; `test/unit/onboarding_draft_test.dart`; `test/visual_review/entry_visual_review_test.dart`; new `integration_test/onboarding_flow_test.dart` (not executed).

Reporting: this document and additive entries in `docs/CURRENT_STATE.md`, `docs/TASKS.md`, `docs/CHANGELOG.md`. Coordination/maintenance reports and reviewer report belong to the respective agents; their edits are preserved. No schema/migration/RLS/OAuth/API/catalog/AI changes.
