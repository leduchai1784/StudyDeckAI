# Goal viewport and Back progress — 2026-12-15

Owner requested all goal choices fit the screen and explicitly selected visual progress following the currently viewed step when going Back.

IMPLEMENTED / LOCAL_VERIFIED for this bounded UI change. The four questions, stable answers, Google flow, Cloud preference RPC and account isolation remain unchanged. No phase acceptance or new Cloud action.

## Changes

- `lib/shared/widgets/survey_step_layout.dart`: compact presentation for question 1 below a 900 logical-pixel viewport height. Uses central typography/spacing, full choice titles, natural individual row heights, reduced gaps and padding. Goal subtitles become accessibility hints in this compact view rather than stretching every card. Touch targets remain at least 48 logical pixels. Normal-size goal options and Continue fit the tested phone viewports without scrolling. Very small screens, landscape and large system text retain scrolling without clipping or disabling text scaling. Other question layouts retain their existing presentation.
- `lib/shared/widgets/onboarding_progress_bar.dart`: visual fill follows `currentStep`. Returning from step 4 to 3/2/1 reduces the highlighted segments. Persisted completed-answer data remains intact and still supplies the accessible answer count.
- `test/features/onboarding_six_steps_test.dart`: existing four-step traversal/Back/restart assertions now check visual fill against the viewed step.
- `test/features/onboarding_goal_layout_test.dart`: checks all five choices and Continue initially fit at 360×800, 390×844 and 412×915 with safe areas, in light/dark themes; minimum target size and no default selection; visual Back progress with retained answer-completion state.
- Shared CURRENT_STATE/TASKS/CHANGELOG entries and this report.

## Verification

- Final focused Flutter suite: **190 PASS** (8s), including new goal/progress cases and existing survey, responsive and Google/cancel/draft regressions.
- `flutter analyze --no-pub`: **no issues** (4.5s).
- `dart format` on four changed Dart files: no further changes.
- Font-loaded raster capture of the real goal screen: **1 PASS**. Inspected `scratch/entry-compact-goal-goal.png`; all five full labels and Continue are visible at 390×844. Fixture selection is test data, not device evidence.
- Initial 360px fit tests exposed stretching from uniform row height; the compact rows now use their own natural height, and the final tests pass.
- APK/install/launch evidence follows in CURRENT_STATE. Whole native traversal, manual Back on the actual APK and a real Google/Cloud save are not established by these widget checks.

The owner also asked whether practice priority was synchronized. The prior authorized Cloud migration and client contract are active and verified as documented in `ONBOARDING_PRACTICE_PRIORITY.md`. A specific user's selection is only confirmed synchronized after Google/authenticated completion and matching server read-back; no new real-account save was performed or claimed here.

APK follow-up: debug build PASS30.0s, adb install-r Success, cold am start-W Status ok/Complete5537ms on emulator-5554. Storage/session retained; no reset/logout or Cloud mutation.
