# Speaking content import and app connection — 2026-12-15

Owner requested continuing with Speaking after the explicit content-upload/display workflow and ownership confirmations in this conversation. Scope is the three existing source datasets: 2 foundational Part 1 topics, 44 Part 1 topics and 66 Part 2 cue-card/Part 3 topics. No AI evaluation, new scoring service, provider request, learner mutation or general phase acceptance.

## Imported content

**112 topics / 576 questions**: 21 foundational Part 1 questions, 196 other Part 1 questions, 66 cue cards and 293 Part 3 questions. Entire raw JSON payloads and source identities are preserved. Sources remain unchanged; their SHA256 hashes are pinned in ignored `scratch/speaking-import/manifest.json`.

Existing generic courses/lessons catalog used, as for other nested study content: one `studydeck.catalog.v1.speaking_forecast` course and 112 lesson envelopes (`speaking_forecast_topic`). The flat speaking_topics/questions schema lacks cue-card/nested source fields; no lossy mapping, duplicate table or Cloud migration introduced. Existing flat-table demo content remains untouched. Deterministic UUIDs bind to original app topic IDs (`speaking_p1_compulsory_N`, `speaking_p1_tN`, `speaking_p23_tN`). Nested source fields/part3Questions/cueCardPrompts survive exact round trip.

Ready release means transport completeness; separate review_status=pending/expert_approved=false do not certify linguistic quality or official exam forecasts. Ownership is owner-attested, not independently verified publisher provenance. Source quarter labels remain historical metadata, not a prediction guarantee.

One atomic 164,631-byte SQL transaction; SHA256 `994dd068110818bf8aff6478adccc895d138993e8d86ab0a460267e85b91624e`. Project `sxrbxlsuuqidjrpgzxwb`, course ID `8e1b951e-f951-5809-acc9-8a9041af0edc`. Explicit INSERT columns, bounded timeouts/advisory lock, exact existing-column comparison and conflict abort. No UPDATE/DELETE/DDL/grants/RLS changes or private user rows downloaded. Baseline/final counts and hashes for all preexisting courses/lessons, vocabulary and protected learner tables match; every imported public projection matches. Receipts/payloads/SQL remain Git-ignored, not recovery backups.

## Application

`SpeakingService` reads the ready course plus six ordered lesson pages using the existing public SDK/RLS; validates release, envelope kind/file/IDs/order/counts, nonempty prompts and cue cards. Concurrent reads share one future; only complete results cache, failures remain retryable. No learner/recording writes.

`SpeakingForecastRepository` now uses real Cloud source arrays by default, retaining existing Vietnamese title mappings, categories and question IDs (`_qN`, `_cue`, `_p3_qN`). Explicit USE_CLOUD_CATALOG=false is fixture-only; production errors never fall back to local/mock topics, and historical Q2 mock topics are excluded. Removed generated view counts, band targets and trend/prediction badges from these topic models; reference label and zero view count are explicit. Existing Part 1/Part 2+3/forecast screens and navigation reused with error/retry states. AI judge hub shortcut honestly says unavailable instead of opening a mock topic.

Existing Roulette/Shadowing content sources and recording/evaluation implementations remain outside this import; no claim that their catalogs or real media are newly Cloud-integrated. Speaking reference content is not trusted assessment, and no official scores, transcripts, progress or learning history are invented.

## Packaging boundary (24/12)

The three Speaking source JSON files remain in the repository but are not declared as application assets. Default Cloud loading remains unchanged. Explicit `USE_CLOUD_CATALOG=false` tests inject a source loader using `fixtureLoaderForTesting`; without this loader, fixture mode reports unavailable, not a mock result. Test source transport may read archived files directly. CI checks the compiled Web and debug APK asset file names and manifests for all three exclusions, separately from any Cloud/runtime/provenance review. No other data assets are changed.

## Actual checks

- `node tool/test_speaking_import.mjs`: **3 PASS**, disposable PostgreSQL/PGlite: all112 raw payloads/576 prompts including cue cards round trip; idempotent replay/timestamps and old row preservation; conflict rejection without overwrite.
- `python -B -m unittest discover -s tool -p test_prepare_speaking_import.py -v`: **3 PASS**, duplicate identity, missing cue/prompt, SQL delimiter rejection.
- `python -B tool/import_speaking_catalog.py`: **PREFLIGHT_PASS_NO_WRITES**.
- `python -B tool/import_speaking_catalog.py --apply`: **INTEGRATION_VERIFIED_CONTENT**, 1 course/112 lessons/576 prompts, protected aggregate hashes unchanged. No provider requests or schema operations.
- `flutter test --no-pub test/unit/speaking_catalog_live_test.dart --dart-define=LIVE_SPEAKING_READ=true`: **1 PASS**, exact real public Cloud equality with all three complete original source arrays.
- Initial transport/repository/part-isolation run **14 PASS**. Final broader run includes UI retry plus existing Shadowing validation; append final result below. Earlier test compile errors from misplaced import directives were fixed. Two widget runs were interrupted while investigating fake-zone network waits; moving widget initialization and retry tap inside runAsync fixed the harness, focused widget **1 PASS**. No production logic was changed to mask that test issue.
- Full analyzer clean **6.3s** before final test-only edit; final run pending. Static `tool/check_assessment_boundary.py` PASS, no reachable/bundled answer banks; working-tree secret scan **0 findings**; `git diff --check` PASS (peer CRLF notices only). A sandbox formatter stall was interrupted; SDK-access formatter succeeded.

No Git publication, extra service cost, migration or phase DONE. Final APK/install/native module viewing status will be recorded below; mocked tests and exact Cloud DTO equality are not device acceptance.

Final focused Flutter run **19 PASS** (transport/repository/part isolation, UI error/retry/search and existing Shadowing evaluation contracts), final full analyzer **No issues found (6.3s)**. Private preparation artifacts verified Git-ignored. Source/diff review passed; formatter reindented existing nested screen conditionals, with existing layouts/navigation retained. APK build now in progress; the prior Reading/Writing APK source marker is preserved, with a separate Speaking build marker.

## Final APK and launch

`flutter build apk --debug --no-pub` **PASS (18.7s)**. Full lib/pubspec source bundle `d487962bba5af9528f2e81342a0f9e61277a82c306e8771fc5d9fa4274a5b1d5` unchanged across build. Latest APK `build/app/outputs/flutter-apk/app-debug.apk`, SHA256 `f7a9d6187e3a85c1e465ff3d3f9c6dd36650f687fc11a0e225c2654179ba8b2e`; supersedes the earlier Reading/Writing APK artifact while preserving their source changes.

`adb -s emulator-5554 install -r` **Success**; restarted only StudyDeckAI and `am start -W` returned **Status ok / COLD / Complete**, TotalTime6497ms. Existing session/storage retained, no logout/clear. This verifies installation and native launch; actual native Speaking traversal, microphone/TTS/audio playback and real AI grading are not verified by this task. Exact Cloud content and widget behavior are separately verified above. No phase DONE, provider call, schema change or Git publication.
