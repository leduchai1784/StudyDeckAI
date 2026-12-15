# Four-step onboarding restore — 2026-12-15

Owner explicitly selected the four-step flow after restoring Welcome to the presentation in `a52a987`. This supersedes the prior six-question UI direction for this bounded task; it does not accept or advance any phase.

## Result

- Four real questions: goal → self-reported current level → daily duration → referral channel, then summary. Original labels, descriptions, radio-style choice rows, branded header and in-content Continue button restored from the same revision as Welcome.
- Reused `SurveyQuestionScreen` and its existing controller for loading/error/retry, persisted selections, validation and edit/back navigation. No default answer is silently saved. Summary retains submission guards, session-based ownership and confirmed server read-back through the existing setup service.
- Former target/skills/preferences URLs resume the restored survey. The ordinary four-question route guards still prevent skipping unanswered steps.
- Draft schema 3 reads schema 1/2/3, keeps identity/account scope and retains original schema 1/2 raw answers under `legacyAnswers`. Unsupported older labels remain visible in the draft/summary and require a real selection; no inferred mapping from CEFR labels or old goals. Removed six-question fields stay locally archived and do not enter the four-field `responses` payload.
- Existing completed server profiles and account-conflict/claim rules are unchanged. No Cloud migration, deployment, deliberate learner write, storage clear, real OAuth, provider request or Git publication.

## Verification

- Focused survey/draft/auth/login/responsive suite: **231 PASS**. Includes four-step traversal, Back/restart persistence, schema-2 raw-answer preservation across editing/reload, schema-1 parsing, unsupported duration repair, duplicate-submit guards and summary accessibility at large text sizes.
- Additional retired-route guard: **1 PASS**. Account-switching regression: **1 PASS** after updating stale expectations to the existing Cloud Reading route and restored Welcome button label; no Reading source change in this task.
- Widget raster captures: **7 PASS**, Welcome/login/four questions/summary. Inspected goal, referral and summary captures; artifacts under `scratch/entry-four-step-*.png` are fixtures, not device evidence.
- Whole analyzer: **no issues** (23.1s). Changed Dart formatted; scoped diff check PASS.
- Initial wider run had stale six-step summary expectations and a pre-existing Reading assertion mismatch. Those expectations were updated and the affected checks rerun as above; do not count the initial failed run as PASS.
- Native APK/install result follows in CURRENT_STATE. No native guest traversal, actual Google sign-in or real Cloud onboarding save was exercised. The former six-field/four-field mismatch is no longer the client payload shape, but this is not proof of live RPC acceptance.

## Files

Presentation: `survey_question_screen.dart`, `survey_summary_screen.dart`, `survey_referral_screen.dart`, shared `survey_step_layout.dart` / `survey_progress_header.dart`. Contracts/storage: `survey_step.dart`, `onboarding_questions.dart`, `survey_service.dart`. Routing: `app_router.dart`, onboarding blocks in `user_routes.dart`. Existing onboarding, auth, login, account and visual tests updated for this flow. Welcome and unrelated content features preserved.

APK follow-up: debug build PASS25.2s; adb install-r Success; cold launch Status ok/Complete4170ms on emulator-5554, preserving storage/session. Native launch is verified; full guest traversal and real save remain unverified.
