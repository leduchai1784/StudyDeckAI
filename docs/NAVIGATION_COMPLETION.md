# Navigation destinations — 2026-12-16

Owner requested auditing missing screens behind navigation buttons and building appropriate destinations. This batch reuses existing local storage, catalog readers, TTS settings and routes; it does not open a new business phase or implement backend/AI engines.

## Audit and delivered destinations

Initial static inventory:59 route declarations and61 `context/router` navigation expressions. Final inventory:64 declarations and76 expressions; no unmatched static route found by this bounded scan. Interpolated destinations, callback-held routes and direct `Navigator` constructors require separate source/widget/native verification; these counts are not full device acceptance. Evidence tool/report stay ignored in `scratch/audit_navigation.py` and `scratch/navigation-audit.json`.

| Entry | Destination / implementation | Result |
| --- | --- | --- |
| Profile → Từ vựng yêu thích | `/profile/favorites`, `FavoriteWordsScreen` | Search/page existing saved words, explicitly unstar idempotently, open existing flashcard study; preserve unknown/ineligible IDs |
| Profile → Xem tất cả kết quả Quiz | `/profile/history`, `QuizHistoryScreen` | Read existing Quiz records from every saved deck, sort newest first, page results |
| Saved Quiz row | `/profile/history/:deckId/:sessionId` | Refetch the exact record from current account storage; missing/other-account IDs show recovery, no route payload containing private results |
| Settings → Âm thanh học tập | `/settings/audio`, `AudioSettingsScreen` | Reuse existing `TtsService` voice/rate/autoplay settings; sample playback is explicit |
| Settings → Trợ giúp & góp ý | `/settings/help`, `HelpScreen` | Actual usage guidance, existing destinations/policies, explicit copy-only feedback template; no pretend support submission |
| Speaking → Chấm Speaking AI | `/ai/tools/speaking` | Reuse existing capability/practice screen instead of snackbar-only action; grading remains unavailable |
| Existing `/documents` | `DocumentListScreen` | Replace “Document List Screen” placeholder with truthful unavailable RAG/upload state and actual Learning/Tutor links; no fictitious uploaded documents/citations |

Profile now previews up to3 real Quiz records across saved decks and opens details. A malformed history record does not hide the rest of Profile; it shows an explicit history-read failure instead of fabricated empty history. Returning from favorites refreshes the count.

New service code is bounded to existing namespaces: read-only `FlashcardProgressService.getAllQuizSessions` validates stored records (including historical timestamps) rather than inventing defaults, and `removeFavoriteWordId` removes idempotently in the existing owner-scoped transaction. No new table/storage schema, trusted assessment or learning-event contract.

## Content and identity boundary

Independent review caught P1: an initial favorite resolver reused the IELTS composite after conversion to `EduWord`, losing pending-word review metadata. Final resolver reads only existing CEFR/IELTS-legacy raw catalogs, never IELTS Open/expanded/sample collections, and filters `review_status` **before** conversion. Explicit pending/rejected/unknown statuses do not become study items; null status preserves existing legacy eligibility, not a new claim of linguistic approval. Existing account-scoped custom originals remain usable. Unknown/pending saved IDs remain stored and are labelled unresolved, never deleted or promoted. No global catalog service rewrite.

Favorites/history screens capture the session-derived user lease, reject late reads after account switching and clear rendered private data on scope change. History detail uses both deck ID and session ID. Existing global auth/consent router guards remain in place. Audio preferences retain their existing device-wide behavior and are labelled as on-device settings.

Independent final P1 reread matched favorite source SHA256 `00a270534e41506965b0a1448f6394e75430da727d792fd4ca9dc97b3c7ba2d7`: **RESOLVED**, no further blocking finding in bounded source review. Reviewer did not rerun tests or certify Cloud/device acceptance.

## Verification and limits

- Focused initial corrected run:18PASS. Three earlier fixture failures were missing Riverpod ProviderScope/TTS channel mocks, corrected without claiming backend failures.
- Broader9-file regression:98PASS/1FAIL,15s across new navigation/storage tests, account switching, design foundations, route recovery and peer Vocabulary/paging/preview checks. Sole failure was the existing CEFR test advancing a fake clock through the initial SDK timeout after expanded CEFR became the default.
- Final affected3-file rerun: **20PASS/0FAIL,3s**, `flutter test --no-pub test/unit/quiz_history_read_test.dart test/features/navigation_completion_test.dart test/features/expanded_cefr_preview_test.dart --reporter expanded`. Includes approved/pending/unknown favorite regression, idempotent removal, no-write history reads, two-account isolation/stale callbacks, Quiz details, sound preference persistence, actual destination buttons and320dp/2x light/dark layouts. CEFR test now waits in the real event loop before fake-clock settling; no production timeout was weakened. Earlier attempted timing-only reruns still failed and are not counted as passing evidence.
- Final formatter PASS; whole `flutter analyze --no-pub`: **No issues found,7.1s**. No whole-suite/real Google/JWT/provider acceptance inferred.
- Concurrent owner-authorized Vocabulary default selection belongs to the peer: [report](VOCABULARY_DATA_DISPLAY.md). Its browser/paging/preview checks are included above; approval/preview gates remain separate.

Build/install/native receipt will be appended after completion. Status **IMPLEMENTED / LOCAL_VERIFIED**, no phase DONE.

Final build/install: `flutter build apk --debug --no-pub` **PASS31.2s/exit0**, with the existing Android SDK XML-version warning. All304 library source hashes unchanged during build. APK SHA256 `6535edaed3aece81603897a93afc241f49b5235297128b6188e0f778b677ded8`; `adb install -r` **Success** on Pixel_7_Pro/emulator-5554 and app launched. No data reset or new authentication/provider request was performed by the agent. Native screen observations are recorded separately below.

Final UI follow-up supersedes that intermediate artifact: native smoke exposed generic “Thử lại” labels on navigation actions in empty states. Changed these to explicit **Mở thư viện từ vựng / Xem lịch sử Quiz**; eligibility/ownership logic unchanged. Affected unit+navigation tests **19PASS/0FAIL,2s**, final analyzer **clean3.8s** after a const-only lint correction; final debug build **PASS19.5s**. Latest installed APK SHA256 `49265470346801607a45256a353d219c946aa3644739022491dc28707db78e7d`;304/304 source hashes unchanged during build, install-r Success and launch issued. No unrelated full-suite repeat claimed after label-only edits.

Bounded native observations on the same feature implementation: preserved account Profile→Favorites empty state, Settings→Audio controls and Help, Help→Quiz history empty state all opened and were visually inspected. No audio played/preferences changed, favorite removed or Quiz attempt generated. Filled Quiz-detail/favorite-learning/native keyboard and actual TTS output remain unverified; fixtures cover their relevant navigation/privacy contracts. Captures stay in ignored scratch. No full-app device/Cloud/phase acceptance inferred.

Final installed package also re-opened Profile→Favorites and visibly confirmed the corrected **Mở thư viện từ vựng** button. App left on this screen; no saved learner data changed. Post-review edits were empty-state labels and const/style only; raw content-eligibility logic remains the reviewed implementation.

## Remaining gaps

- Reminders, editing daily study time/server setup, changing interface language, RAG ingestion and AI grading remain explicitly unsupported; this UI task does not authorize new backend/Cloud/provider work.
- Three legacy placeholder classes (UploadDocumentScreen, DocumentQnaScreen, ReviewResultScreen) have no registered route/imported caller in the scanned application. Preserved as inactive legacy files, not wired into production as fake functionality.
- Existing Speaking Roulette/Shadowing sample/Band8 claims need separate data/linguistic review; they are actual existing destinations, not missing routes. No scoring/rights validation was inferred or performed here.
- Widget/mock checks do not establish full native keyboard/audio/learning-completion or cross-device synchronization acceptance. No Cloud migration, deployment, provider request, data reset or Git publication performed.
