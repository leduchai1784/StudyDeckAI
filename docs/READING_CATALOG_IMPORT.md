# Real Reading catalog — 2026-12-15

Owner explicitly requested uploading the existing Reading set to Supabase and connecting the app, then confirmed ownership and permission for Cloud storage/display in this chat. This is a recorded owner attestation, not independent publisher licensing verification or linguistic approval. No new phase or trusted grading scope is accepted.

## Actual imported data

Source `assets/data/reading_tests.json`, SHA256 `c7a57b4d777e004d71413b7f1c18f40e18b2d5338dc9108ca124e2c969c7d17b`: **11 tests / 33 passages / 440 questions**, Cambridge 10/14/15. Added to existing `public.reading_tests`, `reading_passages`, `reading_questions` on the single project `sxrbxlsuuqidjrpgzxwb`. Actual Cloud totals after import **12 / 34 / 441**, including unchanged preexisting demo rows. Existing Reading results aggregate unchanged.

`tool/prepare_reading_import.py` preserves original test/passage IDs and binds repeated numeric question IDs to deterministic `testId_qNumber` IDs. Original IDs plus public display configuration are retained in block_config metadata. Source content remains unchanged. Missing `number` fields use the actual original numeric ID, then every test must contain exactly 1–40; passage parts must be 1–3. Duplicate/incomplete/empty source records are rejected.

Public import SQL explicitly excludes correct_answer/explanation, recursively removes private scorer aliases from configuration, and retains original answers in the unchanged local source. No raw answer bank is added to app assets. **This import does not provide server-side answer keys, attempts, grading, scores or learning-history synchronization.** Future trusted assessment integration is a separate dependency.

The bounded SQL is **960,566 UTF-8 bytes**, SHA256 `01b5a393a27801192705799a7eb4179778d5c38ab69d8101eb1b663c56e9b54c`. One atomic transaction, explicit columns, advisory lock, bounded timeouts, idempotent INSERT-on-conflict with exact content comparison; mismatches abort instead of overwriting. No updates/deletes/DDL/grants/RLS changes, no other catalog or learner writes. `tool/import_reading_catalog.py` verifies project/source/SQL hashes, compares fresh Cloud public projections before writing and verifies every imported column plus preexisting Reading/Reading-result aggregates afterwards. No automatic retry after uncertain responses.

Ignored receipts/preflight/postflight/projection/SQL/manifest: `scratch/reading-import/`. They are not backups or recovery verification, and must not enter Git. The first local CLI preflight rejected a Windows newline/hash mismatch before any network/database write; SQL output now pins LF bytes and passed the next read-only preflight.

## App behavior

`ReadingCatalogService` reads only the imported owner-preview category through the existing public client/RLS; demo content is not substituted. Deterministic paginated test list, detail eligibility recheck, ordered passages/questions, inventory/ID validation and nested private-field rejection. All queries select public columns explicitly; no answer/explanation fetch, grading or learner mutation.

`CloudReadingScreen` uses real Cloud data for both `/reading` and the Reading skill entry. Search/filter, loading/error/retry/empty states and return-to-list supported. Stored HTML is rendered as inert selectable text; script/style content is removed and never executed. Original group HTML is shown even when groups use empty IDs. No original mock/test-bank import is introduced.

**Source limits:** 108 question records have no individual question_text/questionHtml; some rely on group material, and some source detail is absent. Placeholder-looking configuration exists (e.g. unrelated editor defaults), so it is preserved for review but not promoted into invented prompts. The viewer displays an explicit missing-source note when individual text is absent. Chấm điểm/lưu tiến độ remain unavailable. No question completeness, expert approval or IELTS-score validity is inferred from the 440-row count.

## Verification

- `python -B -m unittest discover -s tool -p test_prepare_reading_import.py -v`: **5 PASS** (inventory/source preservation, deterministic IDs, missing/duplicate rejection, scorer stripping).
- `node tool/test_reading_import.mjs`: **3 PASS** against disposable PostgreSQL/PGlite: full actual-source round trip, replay/timestamp/old-row preservation and absent keys, conflict rejection. These are local import semantics, not Cloud acceptance.
- `python -B tool/import_reading_catalog.py`: **PREFLIGHT_PASS_NO_WRITES**, actual baseline 1/1/1.
- `python -B tool/import_reading_catalog.py --apply`: **INTEGRATION_VERIFIED_CONTENT_PREVIEW**, actual totals 12/34/441, every expected projection equal, preexisting Reading and Reading results preserved.
- `flutter test --no-pub test/unit/reading_catalog_live_test.dart --dart-define=LIVE_READING_READ=true`: **1 PASS** against real public Cloud (all 11 IDs, every original passage HTML, all 33/440 public records). No login/provider/learner writes.
- `flutter test --no-pub test/unit/reading_catalog_service_test.dart test/features/cloud_reading_screen_test.dart test/unit/reading_submission_test.dart`: **13 PASS**. Mock transport initially omitted request metadata required by the current SDK; fixed fixtures and reran. Covers safe columns/eligibility/paging, private/incomplete/duplicate/order/network failures; UI search/open/groups/missing-source/back/error-retry/empty; existing trusted submission contracts retained.
- Scoped `flutter analyze --no-pub` for the six new Reading source/test files: **No issues found (2.1s)**. Earlier full analyze during concurrent Listening work found peer-owned errors plus three Reading brace infos; Reading infos fixed. Final shared analyze/build pending; peer errors were sent to the responsible agent.
- `git diff --check`: PASS at review checkpoint (CRLF notices on peer-owned files only).

Native Reading viewing and final APK are not yet verified. No commit/push/deployment, migration or provider request. Listening/Writing are separate owner tasks; their source/data/checks are not certified by this Reading report.

Final shared `flutter analyze --no-pub`: **No issues found (7.9s)** after peers completed lint fixes. A previous sandbox full-analyze and route-format check stalled without completion and were interrupted, not counted as PASS; the SDK-access retry completed. Route format check passed with zero changes. Static `tool/check_assessment_boundary.py` **PASS**: no reachable key banks/bundled answer-key assets; original sources retained. Awaiting peer source-stable handoffs before combined APK build/install.

## Final APK and launch

Both peer source handoffs were frozen before building. App-source/pubspec bundle SHA256 `b46427d4a7bc28c130b6d0fb09cac629314c284f50a93639556861f3598b966c` matched before/after build (`APP_SOURCE_UNCHANGED_DURING_BUILD`). `flutter build apk --debug --no-pub` **PASS (28.9s)**. Artifact `build/app/outputs/flutter-apk/app-debug.apk`, SHA256 `95d7788b162f5ea9f92b2ac77c5a60a5b8eb0cb9945083237b07f40c96bab427`.

`adb -s emulator-5554 install -r` **Success**; restarted only StudyDeckAI, `am start -W` **Status: ok / COLD / Complete**, TotalTime5774ms. App storage/session retained, no logout/clear. This verifies APK installation and native launch; actual native Reading screen traversal remains unverified. Reading real Cloud transport and local viewer tests are separately verified above. No trusted assessment/device-wide/phase acceptance inferred. Writing/Listening checks remain attributed to their own reports.
