# Runtime UI sizing captures

Every PNG has a sibling JSON recording physical/logical viewport, devicePixelRatio and text scale. Runtime widgets were captured by [the integration harness](../../../integration_test/phase5_visual_test.dart) using synthetic test identity/local transport; no real account session or backend/provider verification is implied.

| Set | Device / actual metrics | Scope |
|---|---|---|
| before / after root | Pixel 7 Pro, 1440×3120 physical, DPR 3.5, 411.43×891.43 logical, text scale 1.0 | 29 matched pairs |
| after/pixel9-scale15 | Pixel 9 Pro, 1280×2856 physical, DPR 3, 426.67×952 logical, text scale 1.5 | 29 additional-device captures; no matching baseline |
| after/symmetry | Pixel 7 Pro, 1440×3120 physical, DPR 3.5, 411.43×891.43 logical, text scale 1.0 | 29 follow-up captures after equal-height sibling rows and grid-gap repair, 2026-12-14 |

Latest sibling alignment evidence: [Home](after/symmetry/home.png), [Profile](after/symmetry/profile.png), [Learning](after/symmetry/learning.png). Runtime harness PASS; normal APK restored afterward. Older root after images are retained as history of the first sizing pass.

Examples: [Welcome before](before/welcome.png) / [after](after/welcome.png), [Grammar before](before/grammar_lesson.png) / [after](after/grammar_lesson.png), [Home before](before/home.png) / [after](after/home.png), [Settings before](before/settings.png) / [after](after/settings.png). Enlarged-text examples: [Pixel 9 Welcome](after/pixel9-scale15/welcome.png), [Pixel 9 Home](after/pixel9-scale15/home.png).

The DeckList progress-label spacing correction passed the 32-case affected matrix and both device capture sets were refreshed afterward. Text-field hints may ellipsize as normal input affordances; actual content cards grow/scroll. Screenshots show only the captured scroll position, not every element at once.

```powershell
flutter test --no-pub integration_test/phase5_visual_test.dart -d emulator-5554 --dart-define=UI_CAPTURE_SERIES=ui-sizing --dart-define=UI_CAPTURE_PHASE=after --dart-define=UI_CAPTURE_TEXT_SCALE=1.0 --no-uninstall
python tool/collect_ui_screenshots.py after --series ui-sizing
flutter test --no-pub integration_test/phase5_visual_test.dart -d emulator-5556 --dart-define=UI_CAPTURE_SERIES=ui-sizing --dart-define=UI_CAPTURE_PHASE=after --dart-define=UI_CAPTURE_TEXT_SCALE=1.5 --no-uninstall
python tool/collect_ui_screenshots.py after --series ui-sizing --device emulator-5556 --label pixel9-scale15
```

Run device builds sequentially. Preserve the before folder. Restore the normal `lib/main.dart` APK after the synthetic test harness. [Report](../../UI_SIZING_REPORT.md) · [Matched-pair validation](../../ui_sizing_summary.json).
