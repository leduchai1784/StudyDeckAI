# Shared onboarding question style — 2026-12-15

Owner selected the existing third question (daily study time) as the visual reference for the other onboarding questions. This is a bounded UI-01 / QA-01 presentation update, not phase acceptance.

## Result

`lib/shared/widgets/survey_step_layout.dart` now uses the reference step's headline, body and 16px choice typography across all four questions, with the existing purple selected state, rounded cards, icons, radio controls and 12px gaps. Ordinary choice rows have an 80px minimum, grow naturally for their own wrapped text, and no longer stretch every row to match the longest subtitle. Single-line choices without subtitles are vertically centered.

The goal screen keeps its prior fit requirement: full 16px choice labels, natural row heights with a 56px minimum, slightly denser padding, and a smaller gap before Continue. Secondary goal subtitles remain accessible hints in the compact presentation. The first three answers, four-step flow, no-default priority choice, no-60-minute options, Google auth, draft persistence, viewed-step Back progress and Cloud priority contract are unchanged. Longer question-4 lists and large-text/small-screen contexts remain scrollable.

Only the shared layout and `test/features/onboarding_goal_layout_test.dart` changed in application/test source. The viewport test now loads the real Be Vietnam Pro font shipped with the app, matching the font-loaded raster checks instead of measuring with the test runner's fallback font.

## Verification

- Final focused suite **190 PASS** (10s): goal options + Continue fit 360×800, 390×844 and 412×915 with safe areas/light/dark, Back state/progress, large text and existing survey/Google draft regressions.
- Font-loaded visual captures **7 PASS** (3s). Inspected all four question screens under `scratch/entry-step-style-*.png`; fixture captures are not device evidence.
- Scoped `git diff --check` PASS; changed Dart formatted.
- Final analyzer and APK/device results are recorded in CURRENT_STATE.

This supersedes the 14px compact-goal typography described in `ONBOARDING_GOAL_LAYOUT.md`; the supported fit requirement is retained with the shared 16px choice style. Earlier fit checks identified an 8px button overflow at 360px with the real font; the compact pre-button gap was reduced and all final fit checks passed.

No Cloud migration, user-data write, new font/dependency, AI/provider call, Git commit/push or application deployment. Native manual survey traversal remains unverified.

Final artifact/device: analyzer clean24.2s, APK buildPASS24.1s, adb install-rSuccess. am start-W timeout11331ms; follow-up process/foreground checks confirmed StudyDeckAI MainActivity resumed on emulator-5554. Preserve this timeout limitation; no timed-launch success claim. Native manual question traversal unverified.
