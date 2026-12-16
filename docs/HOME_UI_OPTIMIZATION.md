# Home UI optimization — 2026-12-16

Owner requested a clearer Home interface. Bounded presentation changes in `lib/features/home/screens/home_screen.dart` preserve existing data loading, account isolation and the start-action priority: continuing deck → due review → suggested lesson → Learning catalog.

The greeting is shorter. One purple next-action card contains the current learning destination, goal/time labels and primary button. Daily completion and streak share a quieter progress panel; review and catalog cards follow. A pending entry check remains reachable. The AI shortcut explicitly states that personalized recommendations are unavailable. Removed repeated activity sections and the extra empty continuing-deck message. No new daily-plan/recommendation logic, invented scores or activity records.

Uses existing semantic light/dark colors (primary `#5145E5`, container `#EEEBFF`, background `#F8F9FC`, text `#191936`, surface `#FFFFFF`) and BeVietnamPro heading/body/label roles. Wrapping labels, content-sized cards and shared responsive grids support narrow screens and enlarged type. No new dependency or shared-component change.

Validation:

- `dart format lib/features/home/screens/home_screen.dart`: PASS.
- `flutter test --no-pub test/features/first_lesson_home_test.dart test/features/main_tab_presentation_test.dart --reporter expanded`: **22 PASS**, including all four start-action destinations and presentation at 320/390/800dp and 1x/2x text. This run also includes unchanged Learning/AI presentation fixtures; it does not certify the peer's later Learning edits.
- Temporary ignored `scratch/home_ui_preview_test.dart`: **4 PASS**, light/dark at 390dp and 320dp with 2x text. Font-loaded preview PNGs visually inspected. Preview learner/name/lesson values are synthetic fixtures, never production data. Initial screenshot-export attempt was interrupted and corrected in the temporary harness; the final four-case run passed.
- Whole `flutter analyze --no-pub`: **No issues found, 9.5s**. Diff check PASS. Logs/previews remain in ignored scratch.

Status: **IMPLEMENTED / LOCAL_VERIFIED**. No fresh APK build/install/native Home acceptance, real-account journey, Cloud write, provider request, Git publication or phase DONE. Existing installed APK predates this UI change. Learning UI is independently owned by the existing peer; its report and checks are pending and are not covered by this result.

Later owner run-app follow-up supersedes the artifact limitation above: combined Home/Learning/AI debug build PASS33.8s; install-r Success on emulator-5554. New Home visibly loaded the preserved account and real lesson/time/progress values; screenshot inspected. App returned to Home after bounded AI smoke. This is limited native layout evidence, not full Home interaction acceptance. [APK hash and launch-timeout caveat](AI_UI_OPTIMIZATION.md). Peer [Learning report](LEARNING_UI_OPTIMIZATION.md) is now available.
