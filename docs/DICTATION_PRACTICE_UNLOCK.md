# Dictation self-practice unlock — 2026-12-18

Owner explicitly requested full content access and removal of the Dictation lock after the server list audit. This bounded change opens existing public study material for self-practice. It does not implement or certify trusted assessment, change RLS/grants, write learner history, deploy a backend or advance a phase.

## Changed behavior

- Removed the unconditional false availability flag and its unavailable exception/catch. `ListeningService.fetchDictationDetail` now reads the existing public `dictation_sentences` catalog on selection, using ordered pagination and the current client/session permissions. Loading fails visibly if access is denied, text is empty or the received sentence count disagrees with the catalog summary; no fixture fallback.
- The list exposes all existing category groups, derives band filters from downloaded metadata, implements ascending/descending band sorting and sorts a copy so changing sort does not mutate cached catalog order. The expanded filter sheet scrolls. List/detail loads have a 30-second UI deadline and preserve retry handling.
- Existing sentence playback and local answer comparison are available again. The practice screen labels audio from a lesson versus system TTS; the result screen labels device self-practice rather than an official assessment. The last-sentence CTA says “Hoàn tất”. No provider request was made; existing optional AI explanation behavior was not exercised or expanded.
- Content is loaded lazily per selected exercise; all 220 public catalog entries remain accessible. The application does not eagerly retain all 8,018 sentence texts or download every audio file on opening the list.

The earlier audit's statement that practice remains gated is historical and superseded by this owner-requested change. This is an explicit self-study use of currently readable source text, not an answer-withholding exam mode. Server-trusted scoring remains a separate unfinished integration; no local result is submitted as a trusted score.

## Files

- `lib/services/listening_service.dart`
- `lib/features/skills/listening/screens/dictation_library_screen.dart`
- `lib/features/skills/listening/screens/listening_dictation_screen.dart`
- `test/unit/listening_service_test.dart`
- `test/features/dictation_unlock_test.dart`

## Verification

- Before implementation, the new self-practice test failed with `ListeningAssessmentUnavailable`; band-filter and sorting regressions also failed against the old behavior. An initial fixture response lacked its HTTP request association and was corrected before accepting the red UI assertions. A later duplicate-text finder was narrowed to `ChoiceChip`; neither test harness correction was an app fix.
- `dart format` on the five changed Dart files: completed.
- `flutter analyze --no-pub`: **No issues found**, 65.7 seconds. A peer independently reported a later clean analyzer run during concurrent auth work; that is peer evidence, not a second execution by this task.
- Focused `flutter test --no-pub` across `dictation_unlock_test`, `listening_service_test`, `listening_cloud_screens_test`, `listening_audio_test`: **14 PASS**, 16 seconds. Includes public sentence loading, real-band filtering, band order, denied/empty content failing without fixture fallback, paginated transport and existing Listening/IPA screens. Log: `scratch/dictation-unlock-green.log`.
- `flutter test --no-pub --dart-define=LIVE_CATALOG_READ=true test/unit/listening_cloud_live_test.dart --reporter expanded`: **1 PASS**, 5 seconds. Actual Cloud/app reader: 42 Listening tests, 220 Dictation summaries, sample 15 Dictation sentences, 43 IPA categories/408 questions. Log: `scratch/dictation-unlock-cloud.log`.
- Additional read-only public catalog scan in ordered 500-row pages: **220 exercises / 8,018 sentences / 8,018 unique sentence IDs / 0 blank texts / 0 per-exercise count mismatches**. **7,290** sentence rows have an audio URL; **728** have none and use the existing TTS playback path. This verifies URL presence, not URL availability or playback quality. Only aggregate evidence retained in `scratch/dictation-unlock-live-counts.json`.
- `python tool/scan_secrets.py`: **0 findings** in the working-tree scan. Scoped `git diff --check`: PASS.

## Coordination and limits

Concurrent owner auth/logout edits and shared documentation claims were preserved. The auth peer claimed the combined APK build/install slot after this source became analyzer-clean; this task kept production source frozen and did not run a competing build/install. Build/install and native traversal evidence must be appended only after actual completion. Native Dictation interaction/audio playback, every external audio URL, authenticated ownership/RLS matrices and full regression suite remain unverified by this task.

Installed follow-up: independently read Android package metadata showing `lastUpdateTime=2026-12-18 16:27:38`. Installed `base.apk` SHA256 exactly matches the new local APK: `1e3cd079136f2bc5571c1c2f519e0acc0e0e6912b2e116310bee39837cb5896f`. All three owned production Dart hashes still match the frozen source marker. The combined APK containing this change is installed; this is not a claim of native Dictation interaction/audio playback. Evidence: `scratch/dictation-unlock-installed.json`. Build/installation actions were performed by the peer; this task only verified the installed artifact read-only. Peer retains the device slot until its own release.

`CURRENT_STATE.md`, `TASKS.md` and `CHANGELOG.md` remain peer-owned during that batch; this standalone receipt and the ignored coordination state provide the handoff. No commit/push or Cloud administration was performed by this task.
