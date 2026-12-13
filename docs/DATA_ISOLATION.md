# Phase 4 - User Data Isolation & Storage Foundation

Status: **PARTIAL - local implementation; staging/device acceptance UNVERIFIED**. Task **DATA-01**; DATA-001-011 below are acceptance groups, not duplicate backlog IDs. Approved scope: Phase 4 only. Phase 2 SEC-001 remains PARTIAL, AI Gateway disabled. Phase 3 remote migration/OAuth/JWT blockers remain unchanged.

## Storage inventory and evidence

Private stores previously used device-wide preferences and could mix accounts. Actual persistence is SharedPreferences, Supabase Auth/PostgreSQL, assets and app temporary files. `lib/core/storage/local_cache.dart` is an unused placeholder; its Hive/Drift comment is not an implementation. No implemented SQLite/Drift/Isar/Hive database or learning realtime subscription was found.

| Entry / key or entity | Source and read/write entry points | Model / technology | Previous scope - current scope | Migration / sync / risk |
|---|---|---|---|---|
| `studydeck_custom_flashcards_v1`, `studydeck_custom_decks_v1` | `lib/services/flashcard_progress_service.dart`: getCustomWords/getCustomDecks/addCustomWord/createCustomDeck/deleteCustomDeck | EduWord, UserCustomDeck / preferences JSON | LEGACY_UNOWNED - USER_SCOPED | Old source retained, not imported; local authoritative; private notes/decks risk |
| `studydeck_mastered_words_*`, `studydeck_favorite_word_ids_v1` | same: get/recordWordProgress, get/toggleFavoriteWordId, resetDeckProgress | IDs / preferences lists | LEGACY_UNOWNED - USER_SCOPED | Stable content IDs, no content copies; no inferred ownership |
| `studydeck_deck_progress_v1_*`, `studydeck_all_tracked_deck_ids_v1` | same: get/saveDeckProgress, recordDeckCardStudied/Completion/incrementDeckReviewCount | UserDeckProgress | LEGACY_UNOWNED - USER_SCOPED | Record+index committed in one envelope; local-only |
| `studydeck_card_stats_v1_*`, `studydeck_quiz_results_v1_*` | same: get/saveCardStats/updateCardAnswer/Global, get/recordQuizResult | CardLearningStat, QuizSession | LEGACY_UNOWNED - USER_SCOPED | Existing SRS intervals unchanged; no new mastery algorithm |
| `studydeck_active_dates_v1`, `studydeck_streak_days_v1`, `studydeck_target_band_v1`, `studydeck_overall_learning_progress_v1` | same: activity/streak/goal/progress getters/setters | dates, numbers | LEGACY_UNOWNED - USER_SCOPED | Goal default is a goal, not assessment. Removed invented initial progress/streak/personal word |
| `studydeck_completed_lessons_v1_*`, `studydeck_all_completed_lessons_v1` | `lib/services/roadmap_progress_service.dart`: getToday/AllCompletedLessonIds, recordLessonCompleted | lesson IDs | LEGACY_UNOWNED - USER_SCOPED | Lesson+index+activity writes share transaction; draft grammar exclusion preserved |
| `reading_results_*`, `reading_completed_test_ids` | `lib/features/skills/reading/services/reading_progress_service.dart`: saveTestResult/getLatestResult/getAllResults | ReadingTestResult incl. answers | LEGACY_UNOWNED - USER_SCOPED | No old score/answers inferred as current owner's |
| `writing_trans_progress_*` | `lib/features/skills/writing/data/writing_translation_repository.dart`: getCompletedSentenceIndices/markSentenceCompleted | sentence indices | LEGACY_UNOWNED - USER_SCOPED | Shared exercise cache static; private facade session-bound; write errors no longer swallowed |
| `studydeck_ai_tutor_chat_history_v1` | `lib/features/ai_tutor/services/gemini_ai_tutor_service.dart`: loadHistory/sendMessage/clearHistory | ChatMessageModel | LEGACY_UNOWNED - USER_SCOPED | Per-session facade; old response rejected; only successful validated exchanges stored; Gateway disabled |
| `user_name`, `user_email`, `user_avatar`, `profile_cache_user_id` | `lib/services/user_service.dart`: get/updateUserInfo, updateAvatar, cachedPresentation; Home/Profile/EditProfile consume accessor | profile presentation | old cache LEGACY_UNOWNED - USER_SCOPED | Old raw presentation ignored. AuthService clears only old presentation, not learning storage |
| `avatar_{SDK user.id}` | UserService._preferences/updateAvatar | base64 local image | verified USER_SCOPED legacy - USER_SCOPED envelope | Matching SDK ID only; version marker; source retained; no email/last-login claim |
| `studydeck_onboarding_drafts_v1` + old survey answer keys | `lib/services/survey_service.dart`; `lib/services/learner_setup.dart` | versioned guest/account/archive map | GUEST_SCOPED + USER_SCOPED | Existing explicit claim/conflict/readback workflow preserved; pendingSync is real production pending work |
| `is_logged_in` | LearnerSetup/AuthService | preferences boolean | DEVICE_SCOPED hint | Never ownership authority; credentials remain SDK-managed |
| TTS `studydeck_tts_voice_v1`, `studydeck_tts_autoplay_v1`, `studydeck_tts_rate_v1` | `lib/services/tts_service.dart` load/save settings | preferences + in-memory settings | DEVICE_SCOPED | Deliberately shared device preferences, no learner payload |
| `studydeck_listening_accent` | Listening Hub/Test/Result/Dictation/IPA, Speaking Shadowing | preferences accent | DEVICE_SCOPED | No answers in this key |
| `flashcard_front_vietnamese`, `flashcard_show_ipa`, `flashcard_show_example` | FlashcardReviewScreen settings | preferences booleans | DEVICE_SCOPED | Display preferences only |
| vocabulary, grammar, reading/listening/writing assets and caches | EduwordsService, GrammarLessonsRepository, WritingTranslationRepository and existing content repositories | JSON/Dart immutable definitions | SHARED_CONTENT | Stable IDs; no per-user copying. Unreviewed provenance remains UNVERIFIED; pending Word Atlas cards remain explicitly labelled preview, not approved |
| personal decks/cards | `lib/services/flashcard_service.dart`: fetchDecks/createDeck/fetchDueFlashcards/updateFlashcardReview | Supabase decks/flashcards | USER_SCOPED | Lease before/after request, session owner validated; parent RLS still required |
| documents | `lib/services/document_service.dart`: fetchUserDocuments/createDocumentRecord | Supabase documents | USER_SCOPED | No upload/RAG added; storage buckets/policies still unverified |
| learning logs | `lib/services/learning_service.dart`: logActivity | Supabase learning_logs | USER_SCOPED | Supplied user ID must equal lease owner; no offline resend without server idempotency |
| users + learner_onboarding | UserService, AuthService, LearnerSetup | Supabase profile/onboarding | USER_SCOPED, server-authoritative | Session-derived RPCs retained; remote migrations still pending |
| SDK session/PKCE | Supabase Flutter initialization/AuthService | SDK-managed credentials | SESSION_SCOPED | No custom token store/logging added. Secure-storage encryption is not claimed |
| recordings | SpeakingPractice/Shadowing and FlashcardPronunciation | app temporary files | LEGACY_UNOWNED - USER_SCOPED + SESSION_SCOPED | New files under owner/session directory; old unowned files retained; recorder disposed with subtree |
| picked audio/writing attachments | SpeakingPractice/WritingPractice pickers | external source + app temp copy | external reference - USER_SCOPED + SESSION_SCOPED | Copy into owner directory, retain original; never restore old file into new account |
| attempts, current answers, resume/editor/transcript/AI feedback | existing Reading/Listening/Writing/Speaking/flashcard State objects | in-memory | SESSION_SCOPED | Fresh router + material subtree per scope generation; route extras/back stack discarded |
| `pending_operations:v1` | `lib/core/storage/pending_operations.dart` | typed owner-scoped preferences queue | USER_SCOPED | Foundation only; no production sender or automatic learning-event enqueue configured |
| service-role/LLM credentials, future server AI records | no production client implementation | SERVER_ONLY | SERVER_ONLY | Gateway disabled; no server secret copied to local storage |

No implemented local persistent recommendation history, agent state, listening result history, independent achievement/XP store or offline learning synchronization engine was found. Their target schemas are not evidence of working modules. Python code does not persist a device-user learning cache; existing tests remain regression checks.

## Current architecture and ownership rules

`Supabase Auth - UserScope - UserLease(owner, generation) - session-bound repositories - UserScopedStorage - existing SharedPreferences`.

Identity is the non-expired authenticated session user ID, never email or a default learner. SDK initialization and LearnerSetup attach the scope to the actual client. Logout blocks private work before invoking SDK sign-out. Session expiry invalidates leases. Token refresh for the same valid account does not erase data. Network errors preserve SDK credentials and private namespaces; expired sessions fail closed.

Private services capture a lease when constructed; an old A facade is invalid even after A - B - A. A new scope gets fresh repository instances. Guest reads return neutral empty private data; private writes fail. Shared assets/settings remain available under existing routing rules. Production UI cannot select arbitrary identity; `selectForTesting` is annotated for test fixtures only.

Namespace: `user:{URI-encoded authenticated user ID}:private:v1`. Envelope: schemaVersion=1, ownerId, values. Existing logical keys remain internal names, minimizing model changes. Every operation validates the lease before opening/reading/writing and before/after persistence. Whole operations serialize per owner; nested service calls reuse the transaction through a Dart Zone. One preferences value commits related indexes/records together. A thrown operation discards buffered changes. This is a single-isolate logical transaction, not a claim of crash-proof database/fsync semantics or multi-process locking.

## Account switching and logout

1. SDK identity changes or logout blocks scope; generation changes immediately.
2. Old repository and queue leases reject new writes; late reads/replies cannot commit or return success through the storage transaction.
3. StudyDeckApp creates a new GoRouter and MaterialApp subtree; fresh route definitions discard shell caches, back stack and private route extras. Old route tree/controllers/recorders are disposed.
4. New router starts at entry and Phase 3 guard waits for the correct server profile/consent/onboarding. B loading never reuses A's page payload.
5. B opens its own envelope. A's saved data and pending work remain untouched for later reauthentication.

No blanket SharedPreferences clear, account deletion or local history migration on logout. Remote HTTP requests already sent may finish; they cannot update a new facade/UI, and server RLS remains mandatory. No new private realtime subscriptions were added. If SDK sign-out fails with a still-active session, private scope stays blocked until a fresh signed-in event; do not silently reopen private writes.

## Offline and synchronization policy

- Profile/onboarding: server-authoritative; existing draft pendingSync + verified readback, explicit conflicts and bounded user-initiated retry preserved.
- Learning progress/reviews/favorites/private decks/answers: durable local source for supported offline usage. Not represented as uploaded/synchronized. Existing SRS/statistics are retained, no generic last-write-wins rule.
- Shared content: existing assets/server approved catalog; no user-specific copy.
- Outbox foundation: operation ID, authenticated owner, entity type/ID, operation type, created timestamp, payload, attempts and stable owner+operation idempotency key. Duplicate same event is a no-op; conflicting reuse fails. Maximum 1000 pending operations, 3 attempts, 20-second send timeout, one pass per explicit flush. Wrong/missing acknowledgement or network failure retains operation. Switching users rejects dispatch/acknowledgement; old owner must reauthenticate with a new queue facade.
- No production dispatcher is connected: current learning-log API does not expose verified idempotency receipts. Enabling resend now could duplicate events. Backend contract and staging acceptance are a documented blocker; no unsupported cloud synchronization is claimed.
- Multiple sender instances still require server-side idempotency; client receipt validation does not replace server authorization. Exhausted operations remain preserved, with no automatic infinite retry or deletion.

## Shared content and AI

Private progress refers to stable existing content IDs. Shared caches contain definitions, never personal answers. Existing approved-only remote RLS policies remain unchanged and tested locally; no 380 pending IELTS cards were approved or imported. Pending local previews retain their explicit pending label; they are not certified approved catalog content. Content governance remains CONTENT-01 outside Phase 4.

Chat history is owner-scoped and excluded from other users' context. Unowned legacy chat/assessments are not personalization input. Stale chat results are cancelled before persistence; failed AI output cannot create history/mastery. AI Gateway remains disabled. No Recommendation/RAG/Agent algorithm was added.

## Privacy and limitations

Each commit reserializes the owner envelope; no large-history/load benchmark or multi-process guarantee is claimed. A future larger local database needs its own evidence and approval. Corrupt envelopes fail with a fixed error and require manual recovery; no automatic destructive reset or import UI is provided.

No tokens, profiles, conversation bodies or underlying provider exceptions are printed by the new storage code. Errors use safe fixed messages. SharedPreferences and temporary recordings are **not encrypted by this change**. A rooted/debuggable device, backups, filesystem inspection or shared OS account can access app files. Namespacing protects supported app flows, not hostile physical access. Temporary media may be removed by the OS; unfinished essays/attempts still follow existing in-memory lifecycle and are not a new durable offline submission feature. Account logout clears memory, not owner data or unknown legacy files.

See [legacy migration procedure](LOCAL_STORAGE_MIGRATION.md), [security limitations](SECURITY.md), [authentication flow](AUTHENTICATION_FLOW.md), [database schema](../StudyDeckAI_Database_Schema.md) and [migration guide](../supabase/README.md). No duplicate context/schema/migration document created.

## Verification and acceptance

Verification results and changed-file list are recorded in [Phase 4 report](PHASE4_REPORT.md). Unit/widget tests use controlled owners and mocked HTTP. Local SQL tests use PostgreSQL WASM claim fixtures. Neither is real Supabase JWT/OAuth/physical device acceptance.

| Group | Status | Evidence / remaining work |
|---|---|---|
| DATA-001 inventory | Implemented local | Inventory above; storage operations traced to source |
| DATA-002 scope | Implemented local | UserScope/UserLease and versioned envelope; SDK/expiry/logout checks |
| DATA-003 learning stores | Implemented local | Existing vocabulary/flashcard/grammar/reading/writing stores isolated; modules without persistence documented |
| DATA-004 shared separation | Implemented local | Stable asset IDs/shared caches; explicit pending preview policy retained |
| DATA-005 legacy | Implemented safe quarantine; import decision OPEN | No automatic claim; only verified matching-ID avatar copy; sources retained |
| DATA-006 switching | Implemented local | Fresh router subtree, stale leases rejected; widget test |
| DATA-007 logout/expiry | Implemented local | Block scope; preserve owner envelopes; SDK session tests |
| DATA-008 repositories | Implemented local; live UNVERIFIED | Bound facades, remote identity checks; RLS unchanged |
| DATA-009 offline/sync | PARTIAL | Local persistence + bounded queue foundation; production server receipt contract absent |
| DATA-010 AI ownership | Implemented local | Scoped chat/context; gateway disabled; no fake AI outputs |
| DATA-011 privacy | PARTIAL | No new sensitive logs; local encryption/device acceptance not implemented/claimed |

Overall DATA-01/Phase 4 remains PARTIAL until staging/device acceptance and sync contract are verified. No known passing test demonstrates cross-account leakage; this is not a certification of all physical-device/plugin/background behavior. Stop before Phase 5.
