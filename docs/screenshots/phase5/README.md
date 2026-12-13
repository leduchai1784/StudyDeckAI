# Phase 5 visual review

Actual Flutter-rendered screenshots, not image generation or mockups. Images are unedited. Before: the existing production debug app's Welcome on Pixel 7 Pro emulator. After: real production UI widgets running on that emulator through the test-only [integration harness](../../../integration_test/phase5_visual_test.dart), with synthetic identity, in-memory preference fixtures and local MockClient responses. No real email, user profile, JWT or secret is displayed. Test counters are zero from the empty test namespace; no fake result was inserted into production code.

Device screenshot resolution: 1440x3120. Widget responsive matrix is separate (320x568, 360x800, 390x844, 412x915, 800x1280, text 1x/2x). No physical-device or real OAuth/JWT acceptance inferred.

| State | Screenshot |
|---|---|
| Before Welcome (only available before-image) | [before](before/welcome.png) |
| Welcome | [after](after/welcome.png) |
| Onboarding | [goal survey](after/onboarding.png) |
| Survey result | [result](after/onboarding_result.png) |
| New-user auth sheet | [save context](after/auth_new_user.png) |
| Returning-user auth sheet | [returning context](after/auth_returning_user.png) |
| Home | [today](after/home.png) |
| Learning Hub foundation | [directory](after/learning_hub.png) |
| AI Center / unavailable | [AI](after/ai_center.png) |
| Profile | [profile](after/profile.png) |
| Empty learning history | [empty](after/empty.png) |
| Real loading UI with held mock profile request | [loading](after/loading.png) |
| Real error UI with failed mock profile request | [error](after/error.png) |

After visual inspection, compact statistic tiles were made two-column on phones (one-column at enlarged text), and selected navigation icons/labels were corrected to brand primary. Final images were recaptured after those changes. One before-image does not imply a full before/after comparison for every screen.

Reproduce on a disposable development emulator:

```powershell
flutter test --no-pub integration_test/phase5_visual_test.dart -d emulator-5554 --no-uninstall
```

The installed Flutter runner defaults to uninstalling its test application after integration tests. The first successful run cleaned up its sandbox before images could be extracted; reruns explicitly use --no-uninstall. This test runner behavior is not evidence of native user-data retention across installation/uninstallation. No production database or real account is involved. Native retention/process-kill acceptance from Phase 4 remains unverified.

The harness writes only screenshot artifacts to `app_flutter/phase5_screenshots/` in the test app sandbox; copy them via `adb exec-out run-as` into this directory. A normal production debug APK is rebuilt from lib/main.dart after the integration test, so the final distributed local artifact does not contain this test harness.
