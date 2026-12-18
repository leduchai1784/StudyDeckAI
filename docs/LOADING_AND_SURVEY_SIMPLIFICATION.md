# Loading and survey simplification — 2026-12-18

Owner requests spinner-only loading throughout the app, plus removal of
per-question skip and the short introductory survey descriptions.

Existing CustomLoading is the shared 32dp, theme-aware circular indicator with
an accessibility label and no visible text/card. Existing tight button/icon
constraints keep smaller action spinners usable. All directly constructed
indeterminate circular loaders now use it. Shared LoadingState and loading /
refreshing LearningStatePanel delegate to it; error/empty/retry panels retain
their existing behavior. Tutor pending response, speech-analysis waiting panels,
IPA history, profile saving and busy action labels use the same presentation.
Actual lesson/audio/assessment progress remains determinate progress data.

Survey screens keep title, choices, Back, Continue and whole-survey skip.
Per-question skip and the description below the title are removed. Choice
labels/subtitles, legacy answer/skip parsing, consent and server contracts stay
intact. Continue keeps answers in memory; final completion or whole-survey skip
records the account's final status.

Final verification: 362 tests PASS across 15 files (75s), analyzer clean (4.8s),
changed Dart format and diff checks PASS. Coverage includes shared spinner-only
centering/accessibility, error retry, Google login, survey navigation and whole
skip, small-screen/2x text/keyboard, Tutor, catalog, profile, and skill fixtures.
Initial run had one test tapping a partly occluded card at 320dp/2x/keyboard;
centering the target in the scroll helper fixed it, and the final run passed.
Only the central loader directly constructs CircularProgressIndicator in lib.
Existing peer listening presentation-only handoff accepted;
its uncommitted unlock/filter/self-practice logic is preserved. No Cloud/Git
actions, phase acceptance or native coverage implied.

Debug APK build PASS (24.1s), adb install -r Success on emulator-5554, cold launch
Status ok (6444ms), preserving app storage. This is launch/install evidence;
full native traversal of every loader/skill remains unverified.
