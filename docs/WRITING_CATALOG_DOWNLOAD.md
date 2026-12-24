# Cloud Writing catalog — 2026-12-15

Status: IMPLEMENTED / LOCAL_VERIFIED / INTEGRATION_VERIFIED for both Writing catalogs. Combined APK installed/launched on emulator; native Writing traversal unverified. No phase opened or accepted.

Owner subsequently explicitly requested **both** Writing branches uploaded and loaded by the app, confirmed ownership ("đây là dữ liệu của t") and instructed no repeated rights questions. This authorizes the bounded content import; earlier source-selection questions below are historical and resolved.

## Current implementation

- Existing nine owner prompts (two Task 1, seven Task 2) exported with their original IDs, prompt text, prepared outlines, essays and vocabulary. Historical filename `writing_mock_data.dart` remains the source, but the production list now downloads the owner's published release through `WritingCatalogRepository`. Fixture popularity values are omitted from upload and UI. Reference essays are not given fabricated assessment results.
- All 51 translation lessons / 1,713 sentences are uploaded intact in a separate reference-study release. Source `answer` fields represent openly viewable reference translations for self-practice, not hidden exam keys or trusted server assessment. Existing local normalized comparison is labelled “matches reference”; alternative expressions are not called wrong. No official Writing band/mastery/server result is generated. Repository instances preserve the original per-action user lease for private progress storage; public-content caching does not cache learner records.
- New repository uses existing client identity/RLS, public courses/lessons, pagination, stable order/identity, release count/completeness checks, per-release concurrent-download deduplication and success-only cache. No asset/mock fallback after Cloud failures. Translation repository retains explicit offline mode for local regression tests; production defaults to Cloud. Writing list and translation hub/topic screens handle loading/error/retry/empty.
- Task 1 source contains no chart/map image for either prompt. App explicitly labels these as incomplete prompts for reference viewing; no graphic or data is invented.
- Completed import adds two courses and 60 lessons to existing tables. Deterministic UUIDs, original external IDs/order, source hashes, owner authorization and `usage=reference_study` are retained. Ten bounded content-only transactions; conflicting existing content aborts, retries do not duplicate; release marked ready only after full expected count/hash validation. No DDL/RLS/grants, existing-row overwrite, deletion or learner write.

## Packaging boundary (24/12)

The five Writing translation source JSON files remain in the repository but are no longer application assets. Normal releases continue loading the Cloud reference-study catalog; failures reach the existing error/retry UI. Explicit local fixture mode (`USE_CLOUD_CATALOG=false` or `useCloud: false`) needs a test-injected source loader; absence or an unreadable fixture is an error, not a zero-lesson result. Existing repository and route-based widget tests preload the original files through an explicit test helper. CI separately exercises that fixture mode and verifies actual Web/APK file inventories and manifests exclude all eight Speaking/Writing source archives. The three vocabulary assets remain unchanged. This does not alter the Cloud catalog, review provenance, learner progress, or Writing AI evaluation.

## Actual verification

- `node scratch/writing-cloud/test_import.mjs`: **4 PASS**, disposable PostgreSQL (60 actual-source lessons, every pinned hash, idempotency, collision preserves prior data).
- `python tool/import_writing_catalog.py`: pinned source/batch/project validation PASS, no network writes.
- `python tool/import_writing_catalog.py --apply`: **10 transactions PASS**, only the single owner-approved project `sxrbxlsuuqidjrpgzxwb`. Before/after protected aggregates identical: original 7 courses, 95 lessons, 15,960 vocabulary, 2 onboarding records and zero decks/flashcards/writing_submissions/learning_logs. New Writing rows excluded from original-catalog comparison by deterministic course IDs. No raw learner records were downloaded; counts/hash computed server-side.
- Final `flutter test --no-pub test/unit/writing_catalog_repository_test.dart test/features/writing_catalog_screen_test.dart test/features/writing_translation_test.dart test/features/speaking_and_writing_upload_test.dart test/unit/writing_catalog_live_test.dart --dart-define=LIVE_WRITING_READ=true`: **19 PASS**. Includes exact real Cloud payload equality with all 9 source prompts and all 51 source translation lessons, 1,713 sentences, IDs/order/model parsing, cached/deduplicated reads, pagination, incomplete/duplicate/wrong-kind/network failures, task/search filters and retry without fixture fallback.
- Scoped `flutter analyze --no-pub` for Writing sources/tests/exporter: **no issues**, final 11.0s. Formatter and `git diff --check` PASS. Peer separately reports whole-repository analyzer clean 7.9s and secret scan zero findings; these are peer evidence, not duplicate executions by this task.

Verification failures were resolved before completion: initial HTTP fixtures omitted request/JSON headers; first analyzer found nine style infos; initial SQL manifest rejected Windows newline/hash mismatch before any Cloud request. First live download failed because SDK `.order` defaults to descending; final adapter explicitly requests ascending order on both fields and unit transport assertions cover it. Final 19-check run includes the successful real Cloud comparison after that fix.

Ignored `scratch/writing-cloud/` holds source exports, inventory hashes, pinned import manifest/batches, before/after aggregates and CLI receipts. No private backup or raw data export was added to tracked files.

## Combined APK and source marker

Final Writing 18-file bundle: `c3aa5da7af8875fb957063499c30575c9eaa6196f76b778a87910814cd1d6f49`, manifest `scratch/writing-cloud/source-manifest.json`. Supersedes the earlier `1ac54b...` READY marker by the adapter ascending-sort fix and its test assertions.

Reading peer owns the combined build/install. Reported APK build **PASS 28.9s**, `adb install -r` **Success** on emulator-5554, cold app launch **Status ok / Complete 5774ms**, preserving session/storage. APK SHA256 `95d7788b162f5ea9f92b2ac77c5a60a5b8eb0cb9945083237b07f40c96bab427` independently matches the artifact on disk. Its frozen full lib/pubspec bundle `b46427d4a7bc28c130b6d0fb09cac629314c284f50a93639556861f3598b966c` includes the final adapter hash, not the obsolete adapter. Independently ran `python scratch/reading_source_marker.tmp.py --verify`: **APP_SOURCE_UNCHANGED_DURING_BUILD**. No duplicate build/install needed. Native Writing navigation/rendering was not observed; Cloud transport and widget behavior are separately verified above.

## Initial audit and limits

Before import, Cloud had no Writing course/lesson, only learner `writing_submissions`; source lists were Dart/local JSON. Initial audit found unique lesson/exercise IDs, no blank Vietnamese/reference text and 1,200 empty hints in steps 2/3. Source/license fields were absent; owner's subsequent explicit ownership/upload instruction resolves the publishing decision for this bounded request. No independent linguistic/band validation is claimed, and missing hints/images are not invented.

AI generation/scoring remains outside this task. No Cloud migration, RLS/grant change, provider call, Git commit/push or general phase acceptance. Builder's Reading/shared catalog/routes and shared CURRENT_STATE/TASKS/CHANGELOG claims were preserved; this report and own state provide bounded completion evidence for their integration.
