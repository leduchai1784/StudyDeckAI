# Listening catalog Cloud import & app connection — 2026-12-15

Status: **IMPLEMENTED / LOCAL_VERIFIED / transport INTEGRATION_VERIFIED** on linked project `sxrbxlsuuqidjrpgzxwb`. Device/emulator visual run and trusted server-side assessment scoring remain separate (no phase acceptance inferred).

## 1. Authorized Cloud import (`sxrbxlsuuqidjrpgzxwb`)

Owner explicitly authorized importing the repository Listening datasets (Cambridge IELTS Listening, Dictation, IPA Minimal Pairs) onto Supabase and connecting the Flutter Listening screens to read from the database.

- Importer: `tool/import_listening_catalog.py` (authenticated CLI `supabase@2.79.0`, advisory-locked atomic batches, no DDL/RLS/migration changes, no learner writes).
- Executed **12 atomic batches** (`max_batch_bytes = 1,128,516`). Local receipts and pre/post snapshots stored in Git-ignored `scratch/listening-import/`.

| Table | Before (seed) | Imported | Verified After |
|---|---:|---:|---:|
| `public.listening_tests` | 1 | 41 | **42** |
| `public.listening_sections` | 1 | 164 | **165** |
| `public.listening_questions` | 1 | 1,636 | **1,637** |
| `public.dictation_exercises` | 1 | 219 | **220** |
| `public.dictation_sentences` | 1 | 8,017 | **8,018** |
| `public.ipa_categories` | 1 | 42 | **43** |
| `public.ipa_questions` | 1 | 407 | **408** |

- Preexisting `demo-*` seed rows in all 7 tables are 100% preserved.
- Aggregate counts and MD5 hashes for `courses` (7), `lessons` (95), `vocabulary` (15,960) and all learner tables (`users`, `learner_onboarding`, `decks`, `flashcards`, `quiz_results`, `learning_logs`, `listening_results`, `dictation_submissions`) matched before and after (`aggregates_preserved: true`).

## 2. Flutter DB connection

- `lib/services/listening_service.dart`: Paginated (`ascending: true`, `.range(...)`) Data API reader for `listening_tests`, lazy `listening_sections` + `listening_questions` detail loading, `dictation_exercises` + lazy `dictation_sentences` detail loading, and `ipa_categories` + `ipa_questions`, with in-memory cache and explicit `clearCache()` retry support. No silent fallback to local mock files.
- Models (`listening_test_model.dart`, `dictation_model.dart`): Added `fromRow` / snake_case DB adapters and summary count fields (`bookSeries`, `declaredTotalQuestions`, `declaredTotalSentences`, `declaredDifficultyTier`) while preserving existing constructors.
- Screens (`listening_hub_screen.dart`, `cambridge_tests_list_screen.dart`, `listening_test_screen.dart`, `dictation_library_screen.dart`, `listening_dictation_screen.dart`, `listening_ipa_screen.dart`): Removed all local mock/archive imports (`listening_mock_data.dart`, `dictation_archive_repository.dart`); wired async loading, error and `Thử lại` states; enabled option rendering for `QuestionType.matching` alongside `multipleChoice`.
- Routes (`lib/app/routes/user_routes.dart`): Connected `/listening`, `/skill/listening`, and `/dictation` to `ListeningHubScreen` and `DictationLibraryScreen`, preserving `CloudReadingScreen` on `/reading`.

## 3. Verification & limits

- `python -B tool/check_assessment_boundary.py`: **PASS** (`reachable_key_banks: []`, `bundled_key_assets: []`, `original_key_files_preserved: true`).
- `flutter test --no-pub --dart-define=LIVE_CATALOG_READ=true test/unit/listening_service_test.dart test/unit/listening_audio_test.dart test/unit/listening_cloud_live_test.dart test/features/listening_cloud_screens_test.dart`: **11 PASS** (including live read-only Supabase verification of 42 tests, 4 sections/40 questions on `cam10_test1`, 220 dictations, 15 sentences on `dict_ielts_01`, and 43 IPA categories / 408 questions).
- Responsive layout regressions (`legacy_sizing_test.dart`, `catalog_layout_test.dart` for Listening & IPA): **96 PASS** (64 listening hub/tests + 32 IPA catalog across 8 screen sizes and 1.0x–2.0x text scales).
- `flutter analyze --no-pub`: **No issues found! (13.8s)** (confirmed repo-wide clean `7.9s` by Builder `w7:p15` before combined build).
- `git diff --check`: **PASS**.
- **Combined APK build & install (executed by Builder `w7:p15` on frozen `lib/pubspec` bundle `b46427d4a7bc28c130b6d0fb09cac629314c284f50a93639556861f3598b966c`):**
  - `flutter build apk --debug --no-pub`: **PASS** (`28.9s`), APK SHA256 `95d7788b162f5ea9f92b2ac77c5a60a5b8eb0cb9945083237b07f40c96bab427`, secret scan `0` findings.
  - `adb -s emulator-5554 install -r`: **Success**; cold `am start` **Status: ok / Complete** (`5774ms`), existing session and storage retained.
- Limits: Current Cloud schema still exposes `correct_answer` / `full_transcript` / `target_text` / `target_word` via public catalog `SELECT` policies (Phase 3 server-scoring RPC migration remains unapplied per governance); content provenance/licensing is not independently certified; native Listening screen traversal on `emulator-5554` was not directly observed after launch. Shared `CURRENT_STATE.md` / `TASKS.md` / `CHANGELOG.md` remain Builder-owned.
