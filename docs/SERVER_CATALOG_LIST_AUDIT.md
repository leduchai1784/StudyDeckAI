# Server catalog list audit — 2026-12-18

Status: READ_ONLY_AUDIT_COMPLETE; no feature/phase acceptance. Owner requested checking server-backed content list loading and display. Base HEAD at audit: `36eb6cddb9d9051e902fcff915ac0ee800f79fcf`. Concurrent dirty Welcome/auth/shared-document edits were preserved. This report is the only tracked file created by this task; no application fix, build/install, learner write, Cloud mutation or Git publication was performed.

## Actual verification

Read-only requests used the application's existing public Supabase configuration and project. Only aggregate counts/statuses were recorded. List queries used the same filters/columns as app services. Release lesson metadata was read in ordered pages; Grammar used the public projection RPC. Additional Flutter checks invoked actual application services against Cloud, including model parsing and complete Writing/Speaking payload validation.

| Module | Current read result | App path / evidence |
|---|---|---|
| Dictation | 220 summaries; nonempty IDs/titles parsed | `ListeningService.fetchDictationExercises` → `DictationLibraryScreen._loadExercises`; `/dictation` |
| Cambridge Listening | 42 published tests parsed | `ListeningService.fetchTests` → `ListeningHubScreen._loadTests` → `CambridgeTestsListScreen`; `/listening` |
| Reading | 11 released tests parsed | `ReadingCatalogService.listTests`, category `owner_reading_preview_v1` → `CloudReadingScreen._load`; `/reading` |
| IPA | 43 categories, 408 question rows; service parsing passed | `ListeningService.fetchIpaCategories` → `ListeningIpaScreen._load`; `/listening/ipa` |
| Grammar | 31 lessons parsed using normal 10-row pages | `CloudLearningCatalog.load('grammar')` → `get_catalog_lessons` → `GrammarLessonsRepository` → `CourseListScreen` |
| Vocabulary IELTS | 19 expanded topic summaries over two normal pages; original releases 15 legacy + 19 open topics have complete ordered metadata | `CloudLearningCatalog.vocabularyPage` → `VocabularyCatalogBrowser` |
| Vocabulary CEFR | Combined CEFR first page parsed; both releases have complete ordered metadata: 6 original lessons + 4 expanded levels | `CloudLearningCatalog.combinedCefrPage` → `VocabularyCatalogBrowser` |
| Writing | 9 prompts parsed + 51 translation payloads fully downloaded/validated | `WritingCatalogRepository` → `WritingTestsListScreen` / `WritingTranslationRepository` |
| Speaking | 112 topics fully downloaded/validated (2 compulsory, 44 Part 1, 66 Part 2/3) | `SpeakingService.loadForecast` → `SpeakingForecastRepository` → forecast/part screens |

Expanded vocabulary release state remains `pending_review`; successful reading does not approve publication/study rights. CEFR figures above count source lessons/levels, not necessarily the merged visible card count.

## Confirmed findings

1. **Dictation band filter can create an apparently empty catalog.** `dictation_library_screen.dart` provides four fixed band choices and uses `e.bandLevel.contains(_selectedBandFilter!)`. Server metadata currently has 13 distinct band labels. The `Band 5.5 - 7.0` choice matches **0/220** rows; the other offered choices match 1, 175 and 4 rows. This is a filter mismatch, not proof of lost data or failed fetching. Prefer filters derived from actual metadata, or explicitly define numeric overlap semantics before changing behavior.
2. **Dictation band sort options have no implementation.** The bottom sheet offers `band_asc` and `band_desc`; the build method only sorts for `shortest`. Selecting a band sort changes its label without sorting the list. `recommended` also retains the service's ID order; no ranking is established here.
3. **Some Dictation categories have no dedicated tab.** All 220 rows are visible through `all`, but `general_tasks` (56), `numbers` (9), `spelling` (6), and `pref_listening` (8) have no category tab. These 79 rows are not lost; users cannot isolate those categories using the supplied tabs.
4. **Dictation practice remains deliberately unavailable independently of list loading.** `ListeningService.dictationPracticeAvailable` returns false; `fetchDictationDetail` throws before querying sentences. `ListeningDictationScreen` shows the unavailable message. This audit verifies the list, not a working practice/assessment endpoint. Do not remove this gate to disguise the missing integration.

## Observed reliability limits

- A diagnostic Grammar request with **20** lessons returned HTTP 500 / PostgreSQL `57014` statement timeout. The actual app defaults to **10**; all four normal pages (10/10/10/1) succeeded on retry, and the actual Flutter service/model check passed. This is evidence of a larger-page performance limit, not a reproduced failure of the normal list load. Preserve normal pagination; investigate server projection performance before increasing batch size.
- Dictation/Listening/Writing/Speaking list loaders generally lack an explicit application-level deadline, unlike Reading's 30-second and vocabulary browser's 30-second deadlines. SDK/network failure can therefore leave loading dependent on transport timing. No indefinite native spinner was reproduced in this audit.
- IPA catalog display awaits category/question loading, TTS initialization and progress initialization before committing `_categories` to state. This is a source-level dependency risk if a later initialization fails; current public queries and mocked screen checks succeeded. A real authenticated progress/TTS failure was not reproduced.

## Commands and results

- `python scratch/server-catalog-audit-live.py`: completed public metadata matrix. Twelve entries OK, one diagnostic Grammar 20-row timeout, as qualified above. Results: `scratch/server-catalog-audit-live.json` (local/ignored).
- Follow-up public Grammar RPC requests with `p_limit=10`, offsets 0/10/20/30: counts 10/10/10/1, all succeeded (approximately 4.25/3.12/1.91/0.56 seconds).
- `flutter test --no-pub scratch/server-catalog-audit-live_test.dart --reporter expanded`: **6 PASS**, 15 seconds after loading. Actual Cloud/app services: Listening/Dictation/IPA, Reading, vocabulary pages, Grammar, Writing, Speaking. Log: `scratch/server-catalog-audit-live-flutter.log`.
- Existing focused tests across 12 files: **53 PASS**, 82 seconds. Files: `listening_cloud_screens_test`, `cloud_reading_screen_test`, `writing_catalog_screen_test`, `speaking_cloud_screens_test`, `speaking_part_screens_test`, `vocabulary_catalog_browser_test`, `expanded_topic_preview_test`, `expanded_cefr_preview_test`, `listening_service_test`, `reading_catalog_service_test`, `writing_catalog_repository_test`, `speaking_catalog_service_test`. These use fixtures/mocks and establish selected UI/transport behavior, not native/live acceptance. Log: `scratch/server-catalog-audit-tests.log`.

No application source changed; Flutter analyze/build/full suite were not run for this documentation-only audit. New scratch tests are one-off verification artifacts, not permanent regression coverage. Native emulator traversal/current APK parity, all audio URLs/playback, every detail page, authenticated learner-owned libraries/progress, offline behavior and full account/RLS matrix remain unverified. Existing selected screen tests cover success and error/retry scenarios, but not every state for every module.

## Next bounded work

Repair Dictation filters/sort/category access with focused UI tests, preserving the practice gate. Treat normal server catalog availability separately from detail/practice availability. For a reported completely empty default `all` list, capture the exact screen/error/filter and native request behavior: this audit did not reproduce an empty default response or a general server outage.

Shared `CURRENT_STATE.md`, `TASKS.md` and `CHANGELOG.md` remained under the onboarding peer's active claims; this standalone report supplies the handoff without overwriting them. No roadmap/task IDs or phase statuses changed.
