# Entry visual QA (synthetic Flutter fixtures)

Production source snapshot: `6dd2bd4371cb5386274e728f019f143ee9e9d8d7`. Flutter 3.47.0 (`4cf24164269a5ebf0c16a028a00727d0e77bbb05`), locked dependencies. These PNG files are widget-test renders, not Android, real browser, signed-in, or live OAuth evidence. The Supabase client uses a mock HTTP transport at `visual.invalid`; the Google action is never pressed. Survey screens use the existing preselected fixture independently, not a complete live onboarding session.

Order: welcome → login sheet (actual pointer tap on the welcome CTA) → goal → level → time → priority → summary. The `320-level-bottom` image additionally verifies the fourth level choice is reachable by scrolling; the fixed Continue button remains available.

```sh
flutter test --no-pub --dart-define=CAPTURE_ENTRY_UI=true --dart-define=REVIEW=night-390 test/visual_review/entry_visual_review_test.dart
flutter test --no-pub --dart-define=CAPTURE_ENTRY_UI=true --dart-define=REVIEW=night-320 --dart-define=REVIEW_WIDTH=320 test/visual_review/entry_visual_review_test.dart
```

- Original 390dp harness: 6 pass, 1 fail (`capture login`, stale `Đăng nhập` selector, `Bad state: No element`). With selector aligned to actual `Bắt đầu ngay` and asserted welcome sheet: 7/7 at 390dp, 7/7 at 320dp, 15 PNGs including the separate scroll state.
- Default test remains opt-in only: 7 skipped. Targeted login/onboarding/default capture tests: 54 pass, 7 skipped. `flutter analyze --no-pub`: no issues. No production code, authentication action, app theme, or CI flags changed.
