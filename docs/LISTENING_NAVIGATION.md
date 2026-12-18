# Listening navigation cleanup — 2026-12-18

Owner requested removing the duplicate “Luyện tập bổ trợ” block inside Listening
because both tools already appear on the main Learning page.

`ListeningHubScreen` now shows the accent controls followed by the Cambridge
catalog. The duplicate Dictation/IPA cards, unused card builders, imports and
extra gap were removed. Main Learning entries and the tools themselves remain.

| Main Learning entry | Route | Destination |
|---|---|---|
| Listening | `/listening` | `ListeningHubScreen` |
| Chép chính tả | `/dictation` | `DictationLibraryScreen` |
| Phân biệt âm IPA | `/listening/ipa` | `ListeningIpaScreen` |

Route audit: `LearningOverview.modules` points to the registered routes in
`lib/app/routes/user_routes.dart`. Tool entries use `context.push`, retaining
the Learning page behind the destination; the existing Back button pops it.
The legacy `/dictation/practice` redirect still returns to `/dictation`.
IPA query parameters `pair` and `attempt` remain supported. No route repair
was needed. No content, practice logic, account data or Cloud change.

Local verification: `flutter test --no-pub` across
`learning_overview_layout_test.dart`, `listening_cloud_screens_test.dart`,
`catalog_layout_test.dart` and `route_recovery_test.dart`: **233 PASS**, 49s.
Includes main Learning tile taps to their expected route paths, Listening
Cambridge/detail loading, Dictation/IPA destination loading, route recovery and
responsive layouts. These tests use fixtures, not live Cloud/device traversal.
`flutter analyze --no-pub`: no issues, 14.3s. Changed Dart format: 0 changes;
secret scan: 0 findings; diff whitespace check passed. Logs remain ignored as
`scratch/listening-dedup-*`. Full-suite/phase acceptance is not implied.

Installed update: `flutter run --no-pub --no-resident -d emulator-5554` exited 0;
debug build 59.2s, installation 6.8s, file sync completed. MainActivity confirmed
foreground (PID 15520). Existing app storage/session retained. This confirms
build/install/launch, not native traversal of the Learning/Listening routes;
that coverage above is from fixture tests and source audit. No Cloud mutation.
