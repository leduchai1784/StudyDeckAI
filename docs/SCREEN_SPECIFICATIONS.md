# Screen specifications and UI inventory - Phase 5

Task UI-01. Source inventory: [ui_inventory_phase5.json](ui_inventory_phase5.json), reproducible with `python tool/audit_phase5_ui.py`. **56 screen files**, 49 literal GoRoute patterns + 7 loop-declared entry/legacy aliases. `/skill/:skillType` dispatches existing skill hubs. Native Navigator/embedded screens do not necessarily have a separate URL. Lexical mapping is evidence, not proof of runtime coverage.

Baseline static scan counted 2040 Color/Colors expressions and 900 TextStyle constructors across screen files + AppTheme. These are syntactic counts, not 2040 unique colors or 900 different styles. Phase 5 does not rewrite all legacy content screens to remove every override.

## Foundation specifications

| View / purpose | Route | Components and source | Actions | Loading / empty / error | Dependencies and status |
|---|---|---|---|---|---|
| Welcome / first entry | /onboarding | Actual logo, display headline, truthful feature cards, one primary CTA | Start/resume existing survey; secondary login sheet | Entry guard handles restoration; AI features explicitly unavailable | LearnerSetup/SurveyService; RESTYLE local + emulator |
| Goal survey | /survey-goal | SurveyStepLayout/Header; existing answer options | Select, back, continue; persisted answer | Save loading lock, safe error snackbar/retry, scroll | Existing draft schema/business method unchanged; RESTYLE |
| Self-assessed level | /survey-level | Same shared selection cards | Select existing label; back/continue | Same save states; not an IELTS/CEFR result | SurveyService; RESTYLE |
| Study duration | /survey-time | Same selection cards | Existing 5/10/15/30-minute answers | Save/error/restoration retained | SurveyService; RESTYLE |
| Referral question | /survey-referral | Same layout; existing options only | Existing selection and continue | Save/error/restoration retained | SurveyService; RESTYLE; no new questions |
| Survey result | /survey-summary | Real saved answers in cards, edit links, clearly preliminary time-based suggestion | Edit answer; save-and-start; shared auth sheet | CTA disabled until required data; guard handles sync/loading/error | LearnerSetup existing confirmation/readback; RESTYLE |
| Auth sheet / returning/new/expired/consent | /login (+sheet/entry), /consent, /reauth | One LoginScreen/LoginSheetPage, native scroll/keyboard handling | Real policy actions, unchecked explicit consent, Google/cancel/retry | Existing oauthBusy/error/session handling; contextual titles | Existing SDK flow; RESTYLE; real OAuth UNVERIFIED |
| Retained starting-point entry | /survey-start | Shared unavailable panel and real survey/Home actions | Open survey; go Home through guard | Explicit verified placement unavailable | RESTYLE; no pretend three-minute placement |
| Home / today entry | / | LearningPage/Hero/Grid/Stat/Bento | Open Learning, due/continue decks, skills, AI, settings; refresh | Neutral loading/refreshing, safe retry, actual zero counts | Existing UserService/FlashcardProgress/Roadmap; REFACTOR presentation only |
| Learning directory | /learning | LearningOverview within existing LearningRoadmapScreen | Search skill/tool names; IELTS/CEFR/grammar entry chips; real module routes | Working no-results reset; lazy catalog only on selection | UI directory only, not new full-content search/business catalog; REFACTOR |
| Existing catalog views | /learning?tab=ielts/cefr/grammar | Existing LearningRoadmap/CourseList; shared global theme | Existing topic/deck/grammar actions preserved | Existing catalog loading/empty/error; complete legacy review pending | No content imported/approved; pending cards remain labelled preview |
| AI Center | /ai | AiCenterOverview within existing AiTutorChatScreen; hero/status/real practice links | Existing chat history, Writing/Speaking practice | Explicit Recommendation/RAG/Agent unavailable, no fake results or retry to absent backend | Gateway disabled; RESTYLE UI foundation, engines BLOCKED |
| Existing Tutor chat | /ai-tutor, /ai-tutor/chat | Existing chat UI with current owner-scoped service | View own history, existing disabled-service error/retry semantics | Phase 2 unavailable, no fake reply/history | Preserved; no provider call enabled |
| Profile / own data | /profile | ProfileFoundation, own avatar/name, target selector, real stats/history | Edit profile, local target update, personal decks, Learning, settings, logout | Neutral loading, real 0 and empty A1 quiz history, safe load/save error | Owner-scoped services; REFACTOR. No band-from-progress, skill scores or 280 fallback |
| Settings | /settings | Existing screen/global theme, support unavailable panel | Real edit/policy/logout; no fake notification switch | Notification scheduling/support contacts explicitly unverified/unavailable | RESTYLE availability only; policy content/age unchanged |
| Setup gate | /entry, /setup-loading/error/conflict | Existing LearnerSetupScreen | Correct retry/claim/conflict/logout | Loading/error remain distinct from onboarding incomplete | KEEP; server-side acceptance remains PARTIAL |

Foundation statistics are local to the authenticated owner. Profile quiz list is explicitly A1 (the existing repository call), not a claim to global learning analytics. Target band is a local goal, not an assessed level. Preferred skills/target CEFR/placement fields not actually collected or verified are not fabricated for the result screen.

## Full source ledger

KEEP means preserve the working implementation and inherit global Material theme where applicable; it does not certify that every inline style/state is already migrated. RESTYLE for FlashcardReview is only two solid-primary compatibility fixes. BLOCKED files are retained; no missing AI/document pipeline is simulated. No Phase 5 screen deletion. Deprecated password flows were removed before this phase; their existing redirect aliases stay supported. MERGE applies to reusing survey layout/auth component/AI entry behavior, not deleting compatibility routes.

| Screen | Source | Route/entry evidence | Classification | Data/import evidence | State verification |
|---|---|---|---|---|---|
| AiTutorChatScreen | [ai_tutor_chat_screen.dart](../lib/features/ai_tutor/screens/ai_tutor_chat_screen.dart) | `/ai`, `/ai-tutor`, `/ai-tutor/chat` | RESTYLE | `ai_error.dart`, `services.dart`, `tts_service.dart` | Foundation states below |
| LearnerSetupScreen | [learner_setup_screen.dart](../lib/features/auth/login/screens/learner_setup_screen.dart) | `/entry`, `/setup-loading`, `/setup-error`, `/setup-conflict` | KEEP | `auth_service.dart`, `learner_setup.dart` | Existing; runtime states UNVERIFIED |
| LoginScreen | [login_screen.dart](../lib/features/auth/login/screens/login_screen.dart) | `/consent`, `/login` | RESTYLE | `learner_setup.dart` | Foundation states below |
| DocumentListScreen | [document_list_screen.dart](../lib/features/documents/screens/document_list_screen.dart) | `/documents` | BLOCKED | Existing UI/parameters | Gateway/pipeline unavailable |
| DocumentQnaScreen | [document_qna_screen.dart](../lib/features/documents/screens/document_qna_screen.dart) | No verified route/caller | BLOCKED | Existing UI/parameters | Gateway/pipeline unavailable |
| UploadDocumentScreen | [upload_document_screen.dart](../lib/features/documents/screens/upload_document_screen.dart) | No verified route/caller | BLOCKED | Existing UI/parameters | Gateway/pipeline unavailable |
| CreateFlashcardScreen | [create_flashcard_screen.dart](../lib/features/flashcard/screens/create_flashcard_screen.dart) | `/create-flashcard` | KEEP | `user_custom_deck.dart`, `flashcard_progress_service.dart` | Existing; runtime states UNVERIFIED |
| DeckDetailScreen | [deck_detail_screen.dart](../lib/features/flashcard/screens/deck_detail_screen.dart) | `/deck-detail` | KEEP | `edu_word.dart`, `user_deck_progress.dart`, `eduwords_service.dart` | Existing; runtime states UNVERIFIED |
| DeckListScreen | [deck_list_screen.dart](../lib/features/flashcard/screens/deck_list_screen.dart) | `/flashcards` | KEEP | `edu_word.dart`, `user_deck_progress.dart`, `eduwords_service.dart` | Existing; runtime states UNVERIFIED |
| DeckQuizScreen | [deck_quiz_screen.dart](../lib/features/flashcard/screens/deck_quiz_screen.dart) | `/deck-quiz` | KEEP | `edu_word.dart`, `user_deck_progress.dart`, `eduwords_service.dart` | Existing; runtime states UNVERIFIED |
| FlashcardReviewScreen | [flashcard_review_screen.dart](../lib/features/flashcard/screens/flashcard_review_screen.dart) | `/flashcard-review` | RESTYLE | `edu_word.dart`, `eduwords_service.dart`, `flashcard_progress_service.dart` | Foundation states below |
| PersonalDecksScreen | [personal_decks_screen.dart](../lib/features/flashcard/screens/personal_decks_screen.dart) | `/personal-decks` | KEEP | `edu_word.dart`, `user_custom_deck.dart`, `flashcard_progress_service.dart` | Existing; runtime states UNVERIFIED |
| ReviewResultScreen | [review_result_screen.dart](../lib/features/flashcard/screens/review_result_screen.dart) | No verified route/caller | KEEP | Existing UI/parameters | Existing; runtime states UNVERIFIED |
| GrammarLessonDetailScreen | [grammar_lesson_detail_screen.dart](../lib/features/grammar/screens/grammar_lesson_detail_screen.dart) | `/grammar/lesson` | KEEP | `roadmap_progress_service.dart`, `grammar_lessons_data.dart`, `grammar_lessons_repository.dart` | Existing; runtime states UNVERIFIED |
| HomeScreen | [home_screen.dart](../lib/features/home/screens/home_screen.dart) | `/` | REFACTOR | `supabase_service.dart`, `flashcard_progress_service.dart`, `roadmap_progress_service.dart` | Foundation states below |
| CourseListScreen | [course_list_screen.dart](../lib/features/learning/screens/course_list_screen.dart) | `/learning?tab=grammar (embedded)` | KEEP | `roadmap_progress_service.dart`, `grammar_lessons_repository.dart`, `grammar_lesson_model.dart` | Existing; runtime states UNVERIFIED |
| IeltsTopicScreen | [ielts_topic_screen.dart](../lib/features/learning/screens/ielts_topic_screen.dart) | `/ielts-topic` | KEEP | `edu_word.dart`, `user_deck_progress.dart`, `flashcard_progress_service.dart` | Existing; runtime states UNVERIFIED |
| LearningRoadmapScreen | [learning_roadmap_screen.dart](../lib/features/learning/screens/learning_roadmap_screen.dart) | `/learning` | REFACTOR | `services.dart`, `edu_word.dart`, `user_deck_progress.dart` | Foundation states below |
| OnboardingScreen | [onboarding_screen.dart](../lib/features/onboarding/screens/onboarding_screen.dart) | `/reauth`, `/onboarding` | RESTYLE | `learner_setup.dart`, `survey_service.dart` | Foundation states below |
| AiAssessmentScreen | [ai_assessment_screen.dart](../lib/features/placement_test/screens/ai_assessment_screen.dart) | No verified route/caller | BLOCKED | `ai_error.dart` | Gateway/pipeline unavailable |
| SurveyCurrentLevelScreen | [survey_current_level_screen.dart](../lib/features/placement_test/screens/survey_current_level_screen.dart) | `/survey-level` | RESTYLE | `survey_service.dart` | Foundation states below |
| SurveyGoalScreen | [survey_goal_screen.dart](../lib/features/placement_test/screens/survey_goal_screen.dart) | `/survey-goal` | RESTYLE | `survey_service.dart` | Foundation states below |
| SurveyReferralScreen | [survey_referral_screen.dart](../lib/features/placement_test/screens/survey_referral_screen.dart) | `/survey-referral` | RESTYLE | `survey_service.dart` | Foundation states below |
| SurveyStartingPointScreen | [survey_starting_point_screen.dart](../lib/features/placement_test/screens/survey_starting_point_screen.dart) | `/survey-start` | RESTYLE | Existing UI/parameters | Foundation states below |
| SurveySummaryScreen | [survey_summary_screen.dart](../lib/features/placement_test/screens/survey_summary_screen.dart) | `/survey-summary` | RESTYLE | `learner_setup.dart`, `survey_service.dart` | Foundation states below |
| SurveyTimeScreen | [survey_time_screen.dart](../lib/features/placement_test/screens/survey_time_screen.dart) | `/survey-time` | RESTYLE | `survey_service.dart` | Foundation states below |
| EditProfileScreen | [edit_profile_screen.dart](../lib/features/profile/screens/edit_profile_screen.dart) | `/edit-profile` | KEEP | `user_profile.dart`, `user_service.dart` | Existing; runtime states UNVERIFIED |
| ProfileScreen | [profile_screen.dart](../lib/features/profile/screens/profile_screen.dart) | `/profile` | REFACTOR | `supabase_service.dart`, `user_deck_progress.dart`, `user_profile.dart` | Foundation states below |
| SettingsScreen | [settings_screen.dart](../lib/features/profile/screens/settings_screen.dart) | `/settings` | RESTYLE | `auth_service.dart` | Foundation states below |
| CambridgeTestsListScreen | [cambridge_tests_list_screen.dart](../lib/features/skills/listening/screens/cambridge_tests_list_screen.dart) | Local/embedded constructor | KEEP | `listening_test_model.dart` | Existing; runtime states UNVERIFIED |
| DictationLibraryScreen | [dictation_library_screen.dart](../lib/features/skills/listening/screens/dictation_library_screen.dart) | `/dictation` | KEEP | `listening_mock_data.dart`, `dictation_archive_repository.dart`, `dictation_model.dart` | Existing; runtime states UNVERIFIED |
| ListeningDictationScreen | [listening_dictation_screen.dart](../lib/features/skills/listening/screens/listening_dictation_screen.dart) | `/dictation/practice` | KEEP | `ai_error.dart`, `dictation_model.dart`, `listening_mock_data.dart` | Existing; runtime states UNVERIFIED |
| ListeningHubScreen | [listening_hub_screen.dart](../lib/features/skills/listening/screens/listening_hub_screen.dart) | `/skill/:skillType`, `/listening` | KEEP | `tts_service.dart`, `listening_test_model.dart`, `listening_mock_data.dart` | Existing; runtime states UNVERIFIED |
| ListeningIpaScreen | [listening_ipa_screen.dart](../lib/features/skills/listening/screens/listening_ipa_screen.dart) | Local/embedded constructor | KEEP | `dictation_model.dart`, `listening_mock_data.dart` | Existing; runtime states UNVERIFIED |
| ListeningResultScreen | [listening_result_screen.dart](../lib/features/skills/listening/screens/listening_result_screen.dart) | Local/embedded constructor | KEEP | `listening_test_model.dart` | Existing; runtime states UNVERIFIED |
| ListeningTestScreen | [listening_test_screen.dart](../lib/features/skills/listening/screens/listening_test_screen.dart) | Local/embedded constructor | KEEP | `listening_test_model.dart` | Existing; runtime states UNVERIFIED |
| CambridgeReadingTestsScreen | [cambridge_reading_tests_screen.dart](../lib/features/skills/reading/screens/cambridge_reading_tests_screen.dart) | Local/embedded constructor | KEEP | `reading_test_model.dart`, `reading_result_model.dart`, `reading_progress_service.dart` | Existing; runtime states UNVERIFIED |
| ReadingHubScreen | [reading_hub_screen.dart](../lib/features/skills/reading/screens/reading_hub_screen.dart) | `/skill/:skillType`, `/reading` | KEEP | `reading_mock_data.dart`, `reading_sample_cluster.dart`, `reading_test_model.dart` | Existing; runtime states UNVERIFIED |
| ReadingPracticeScreen | [reading_practice_screen.dart](../lib/features/skills/reading/screens/reading_practice_screen.dart) | `/reading/practice` | KEEP | `reading_test_model.dart`, `reading_result_model.dart`, `reading_progress_service.dart` | Existing; runtime states UNVERIFIED |
| ReadingResultScreen | [reading_result_screen.dart](../lib/features/skills/reading/screens/reading_result_screen.dart) | `/reading/result` | KEEP | `ai_error.dart`, `reading_test_model.dart`, `reading_result_model.dart` | Existing; runtime states UNVERIFIED |
| SpeakingForecastScreen | [speaking_forecast_screen.dart](../lib/features/skills/speaking/screens/speaking_forecast_screen.dart) | `/speaking/forecast` | KEEP | `services.dart`, `speaking_model.dart`, `speaking_forecast_repository.dart` | Existing; runtime states UNVERIFIED |
| SpeakingHubScreen | [speaking_hub_screen.dart](../lib/features/skills/speaking/screens/speaking_hub_screen.dart) | `/skill/:skillType`, `/speaking` | KEEP | `speaking_mock_data.dart` | Existing; runtime states UNVERIFIED |
| SpeakingPart1CompulsoryScreen | [speaking_part1_compulsory_screen.dart](../lib/features/skills/speaking/screens/speaking_part1_compulsory_screen.dart) | `/speaking/part1-compulsory` | KEEP | `services.dart`, `speaking_model.dart`, `speaking_forecast_repository.dart` | Existing; runtime states UNVERIFIED |
| SpeakingPart1TopicsScreen | [speaking_part1_topics_screen.dart](../lib/features/skills/speaking/screens/speaking_part1_topics_screen.dart) | `/speaking/part1-topics` | KEEP | `services.dart`, `speaking_model.dart`, `speaking_forecast_repository.dart` | Existing; runtime states UNVERIFIED |
| SpeakingPart23Screen | [speaking_part2_3_screen.dart](../lib/features/skills/speaking/screens/speaking_part2_3_screen.dart) | `/speaking/part2-3` | KEEP | `services.dart`, `speaking_model.dart`, `speaking_forecast_repository.dart` | Existing; runtime states UNVERIFIED |
| SpeakingPracticeScreen | [speaking_practice_screen.dart](../lib/features/skills/speaking/screens/speaking_practice_screen.dart) | `/speaking/practice` | KEEP | `ai_error.dart`, `ai_evaluation_parser.dart`, `speaking_model.dart` | Existing; runtime states UNVERIFIED |
| SpeakingRouletteScreen | [speaking_roulette_screen.dart](../lib/features/skills/speaking/screens/speaking_roulette_screen.dart) | `/speaking/roulette` | KEEP | `tts_service.dart`, `speaking_model.dart`, `speaking_mock_data.dart` | Existing; runtime states UNVERIFIED |
| SpeakingShadowingLibraryScreen | [speaking_shadowing_library_screen.dart](../lib/features/skills/speaking/screens/speaking_shadowing_library_screen.dart) | `/speaking/shadowing` | KEEP | `speaking_shadowing_data.dart`, `speaking_shadowing_model.dart` | Existing; runtime states UNVERIFIED |
| SpeakingShadowingScreen | [speaking_shadowing_screen.dart](../lib/features/skills/speaking/screens/speaking_shadowing_screen.dart) | `/speaking/shadowing/practice` | KEEP | `ai_error.dart`, `gemini_ai_tutor_service.dart`, `speaking_shadowing_model.dart` | Existing; runtime states UNVERIFIED |
| WritingHubScreen | [writing_hub_screen.dart](../lib/features/skills/writing/screens/writing_hub_screen.dart) | `/skill/:skillType`, `/writing` | KEEP | Existing UI/parameters | Existing; runtime states UNVERIFIED |
| WritingPracticeScreen | [writing_practice_screen.dart](../lib/features/skills/writing/screens/writing_practice_screen.dart) | `/writing/practice` | KEEP | `ai_error.dart`, `ai_evaluation_parser.dart`, `writing_model.dart` | Existing; runtime states UNVERIFIED |
| WritingTestsListScreen | [writing_tests_list_screen.dart](../lib/features/skills/writing/screens/writing_tests_list_screen.dart) | `/writing/tests` | KEEP | `writing_mock_data.dart`, `writing_model.dart` | Existing; runtime states UNVERIFIED |
| WritingTranslationHubScreen | [writing_translation_hub_screen.dart](../lib/features/skills/writing/screens/writing_translation_hub_screen.dart) | `/writing/translation` | KEEP | `writing_translation_repository.dart`, `writing_translation_model.dart` | Existing; runtime states UNVERIFIED |
| WritingTranslationPracticeScreen | [writing_translation_practice_screen.dart](../lib/features/skills/writing/screens/writing_translation_practice_screen.dart) | `/writing/translation/practice` | KEEP | `writing_translation_repository.dart`, `writing_translation_model.dart` | Existing; runtime states UNVERIFIED |
| WritingTranslationScreen | [writing_translation_screen.dart](../lib/features/skills/writing/screens/writing_translation_screen.dart) | No verified route/caller | KEEP | `writing_mock_data.dart`, `writing_model.dart` | Existing; runtime states UNVERIFIED |
| WritingTranslationTopicsScreen | [writing_translation_topics_screen.dart](../lib/features/skills/writing/screens/writing_translation_topics_screen.dart) | Local/embedded constructor | KEEP | `writing_translation_repository.dart`, `writing_translation_model.dart` | Existing; runtime states UNVERIFIED |

Complete dependencies and constructor callers, including local nested navigation, are in the JSON inventory. Screens without a verified entry are not silently presented as available features. Existing skill questions/samples remain content; their licensing/approval is Phase 6, not certified by UI changes.

## Route inventory

| Pattern | Status |
|---|---|
| `/consent` | Supported existing route/alias, guarded by AppRouter |
| `/reauth` | Supported existing route/alias, guarded by AppRouter |
| `/onboarding` | Supported existing route/alias, guarded by AppRouter |
| `/survey-goal` | Supported existing route/alias, guarded by AppRouter |
| `/survey-level` | Supported existing route/alias, guarded by AppRouter |
| `/survey-time` | Supported existing route/alias, guarded by AppRouter |
| `/survey-referral` | Supported existing route/alias, guarded by AppRouter |
| `/survey-summary` | Supported existing route/alias, guarded by AppRouter |
| `/survey-start` | Supported existing route/alias, guarded by AppRouter |
| `/login` | Supported existing route/alias, guarded by AppRouter |
| `/` | Supported existing route/alias, guarded by AppRouter |
| `/learning` | Supported existing route/alias, guarded by AppRouter |
| `/ai` | Supported existing route/alias, guarded by AppRouter |
| `/profile` | Supported existing route/alias, guarded by AppRouter |
| `/flashcards` | Supported existing route/alias, guarded by AppRouter |
| `/ai-tutor` | Supported existing route/alias, guarded by AppRouter |
| `/settings` | Supported existing route/alias, guarded by AppRouter |
| `/edit-profile` | Supported existing route/alias, guarded by AppRouter |
| `/ielts-topic` | Supported existing route/alias, guarded by AppRouter |
| `/flashcard-review` | Supported existing route/alias, guarded by AppRouter |
| `/deck-detail` | Supported existing route/alias, guarded by AppRouter |
| `/deck-quiz` | Supported existing route/alias, guarded by AppRouter |
| `/create-flashcard` | Supported existing route/alias, guarded by AppRouter |
| `/personal-decks` | Supported existing route/alias, guarded by AppRouter |
| `/documents` | Supported existing route/alias, guarded by AppRouter |
| `/skill/:skillType` | Supported existing route/alias, guarded by AppRouter |
| `/listening` | Supported existing route/alias, guarded by AppRouter |
| `/grammar` | Supported existing route/alias, guarded by AppRouter |
| `/grammar/lesson` | Supported existing route/alias, guarded by AppRouter |
| `/ai-tutor/chat` | Supported existing route/alias, guarded by AppRouter |
| `/reading` | Supported existing route/alias, guarded by AppRouter |
| `/reading/practice` | Supported existing route/alias, guarded by AppRouter |
| `/reading/result` | Supported existing route/alias, guarded by AppRouter |
| `/dictation` | Supported existing route/alias, guarded by AppRouter |
| `/dictation/practice` | Supported existing route/alias, guarded by AppRouter |
| `/speaking` | Supported existing route/alias, guarded by AppRouter |
| `/speaking/forecast` | Supported existing route/alias, guarded by AppRouter |
| `/speaking/part1-compulsory` | Supported existing route/alias, guarded by AppRouter |
| `/speaking/part1-topics` | Supported existing route/alias, guarded by AppRouter |
| `/speaking/part2-3` | Supported existing route/alias, guarded by AppRouter |
| `/speaking/roulette` | Supported existing route/alias, guarded by AppRouter |
| `/speaking/practice` | Supported existing route/alias, guarded by AppRouter |
| `/speaking/shadowing` | Supported existing route/alias, guarded by AppRouter |
| `/speaking/shadowing/practice` | Supported existing route/alias, guarded by AppRouter |
| `/writing` | Supported existing route/alias, guarded by AppRouter |
| `/writing/tests` | Supported existing route/alias, guarded by AppRouter |
| `/writing/practice` | Supported existing route/alias, guarded by AppRouter |
| `/writing/translation` | Supported existing route/alias, guarded by AppRouter |
| `/writing/translation/practice` | Supported existing route/alias, guarded by AppRouter |
| `/entry` | Supported existing route/alias, guarded by AppRouter |
| `/setup-loading` | Supported existing route/alias, guarded by AppRouter |
| `/setup-error` | Supported existing route/alias, guarded by AppRouter |
| `/setup-conflict` | Supported existing route/alias, guarded by AppRouter |
| `/change-password` | Supported existing route/alias, guarded by AppRouter |
| `/forgot-password` | Supported existing route/alias, guarded by AppRouter |
| `/reset-password` | Supported existing route/alias, guarded by AppRouter |

Malformed missing payload for Reading practice/result, Speaking practice and Writing practice/translation redirects to the matching hub. No auth/onboarding guard bypass. Same-account branch state is retained, cross-account route extras and branch state are reset by Phase 4 UserScope generation.

## Coverage and limitations

See [design rules](../design-system.md), [flows](USER_FLOWS.md), [visual evidence](screenshots/phase5/README.md) and [verification report](PHASE5_REPORT.md). Foundation responsive/text-scale matrix, Android labelled tap targets, keyboard focus, token contrast and account switching are automated. Full visual/accessibility review of all KEEP legacy screens, TalkBack/VoiceOver, real keyboard/plugins/audio/images, full dark mode and native-device profiling remain UNVERIFIED. No unsupported module, generated mastery or mock lesson added to production.
