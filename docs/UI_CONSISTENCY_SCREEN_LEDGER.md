# UI consistency screen ledger

Baseline `63fb01d`; current source counts from [inventory](ui_consistency_inventory.json). Counts are lexical Color/Colors, TextStyle and BoxShadow occurrences, not defect totals. Changed screens have presentation edits; unchanged screens are preserved, not certified conformant. Captures use a synthetic identity/local transport and establish only the pictured state. Every row remains PARTIAL/UNVERIFIED for complete native/backend/accessibility acceptance.

| Screen source | Presentation changed | Colors before → after | TextStyle before → after | Shadows before → after | Fixture capture |
|---|---|---|---|---|---|
| [ai_tutor_chat_screen](../lib/features/ai_tutor/screens/ai_tutor_chat_screen.dart) | no | 22 → 22 | 1 → 1 | 1 → 1 | [image](screenshots/ui-consistency/after/ai_chat.png) |
| [learner_setup_screen](../lib/features/auth/login/screens/learner_setup_screen.dart) | no | 0 → 0 | 0 → 0 | 0 → 0 | UNVERIFIED |
| [login_screen](../lib/features/auth/login/screens/login_screen.dart) | no | 0 → 0 | 1 → 1 | 0 → 0 | UNVERIFIED |
| [document_list_screen](../lib/features/documents/screens/document_list_screen.dart) | no | 0 → 0 | 0 → 0 | 0 → 0 | [image](screenshots/ui-consistency/after/documents_unavailable.png) |
| [document_qna_screen](../lib/features/documents/screens/document_qna_screen.dart) | no | 0 → 0 | 0 → 0 | 0 → 0 | UNVERIFIED |
| [upload_document_screen](../lib/features/documents/screens/upload_document_screen.dart) | no | 0 → 0 | 0 → 0 | 0 → 0 | UNVERIFIED |
| [create_flashcard_screen](../lib/features/flashcard/screens/create_flashcard_screen.dart) | yes | 5 → 1 | 11 → 0 | 0 → 0 | UNVERIFIED |
| [deck_detail_screen](../lib/features/flashcard/screens/deck_detail_screen.dart) | yes | 7 → 4 | 8 → 0 | 0 → 0 | [image](screenshots/ui-consistency/after/deck_detail.png) |
| [deck_list_screen](../lib/features/flashcard/screens/deck_list_screen.dart) | yes | 10 → 4 | 46 → 0 | 0 → 0 | [image](screenshots/ui-consistency/after/deck_list.png) |
| [deck_quiz_screen](../lib/features/flashcard/screens/deck_quiz_screen.dart) | yes | 4 → 0 | 18 → 0 | 0 → 0 | UNVERIFIED |
| [flashcard_review_screen](../lib/features/flashcard/screens/flashcard_review_screen.dart) | yes | 18 → 13 | 16 → 0 | 1 → 1 | [image](screenshots/ui-consistency/after/flashcard_review.png) |
| [personal_decks_screen](../lib/features/flashcard/screens/personal_decks_screen.dart) | yes | 11 → 4 | 17 → 0 | 1 → 1 | [image](screenshots/ui-consistency/after/personal_decks_empty.png) |
| [review_result_screen](../lib/features/flashcard/screens/review_result_screen.dart) | no | 0 → 0 | 0 → 0 | 0 → 0 | UNVERIFIED |
| [grammar_lesson_detail_screen](../lib/features/grammar/screens/grammar_lesson_detail_screen.dart) | yes | 142 → 3 | 41 → 0 | 3 → 0 | [image](screenshots/ui-consistency/after/grammar_lesson.png) |
| [home_screen](../lib/features/home/screens/home_screen.dart) | no | 0 → 0 | 0 → 0 | 0 → 0 | [image](screenshots/ui-consistency/after/home.png) |
| [course_list_screen](../lib/features/learning/screens/course_list_screen.dart) | yes | 94 → 4 | 24 → 0 | 3 → 0 | [image](screenshots/ui-consistency/after/learning_grammar.png) |
| [ielts_topic_screen](../lib/features/learning/screens/ielts_topic_screen.dart) | yes | 0 → 0 | 4 → 0 | 0 → 0 | UNVERIFIED |
| [learning_roadmap_screen](../lib/features/learning/screens/learning_roadmap_screen.dart) | yes | 0 → 0 | 4 → 0 | 0 → 0 | [image](screenshots/ui-consistency/after/learning_cefr.png) |
| [onboarding_screen](../lib/features/onboarding/screens/onboarding_screen.dart) | no | 0 → 0 | 0 → 0 | 0 → 0 | [image](screenshots/ui-consistency/after/welcome.png) |
| [ai_assessment_screen](../lib/features/placement_test/screens/ai_assessment_screen.dart) | no | 0 → 0 | 0 → 0 | 0 → 0 | UNVERIFIED |
| [survey_current_level_screen](../lib/features/placement_test/screens/survey_current_level_screen.dart) | no | 0 → 0 | 0 → 0 | 0 → 0 | UNVERIFIED |
| [survey_goal_screen](../lib/features/placement_test/screens/survey_goal_screen.dart) | no | 0 → 0 | 0 → 0 | 0 → 0 | UNVERIFIED |
| [survey_referral_screen](../lib/features/placement_test/screens/survey_referral_screen.dart) | no | 0 → 0 | 0 → 0 | 0 → 0 | UNVERIFIED |
| [survey_starting_point_screen](../lib/features/placement_test/screens/survey_starting_point_screen.dart) | no | 0 → 0 | 0 → 0 | 0 → 0 | UNVERIFIED |
| [survey_summary_screen](../lib/features/placement_test/screens/survey_summary_screen.dart) | no | 0 → 0 | 0 → 0 | 0 → 0 | [image](screenshots/ui-consistency/after/onboarding_result.png) |
| [survey_time_screen](../lib/features/placement_test/screens/survey_time_screen.dart) | no | 0 → 0 | 0 → 0 | 0 → 0 | UNVERIFIED |
| [edit_profile_screen](../lib/features/profile/screens/edit_profile_screen.dart) | no | 9 → 9 | 26 → 26 | 0 → 0 | UNVERIFIED |
| [profile_screen](../lib/features/profile/screens/profile_screen.dart) | no | 0 → 0 | 0 → 0 | 0 → 0 | [image](screenshots/ui-consistency/after/profile.png) |
| [settings_screen](../lib/features/profile/screens/settings_screen.dart) | no | 1 → 1 | 8 → 8 | 0 → 0 | [image](screenshots/ui-consistency/after/settings.png) |
| [cambridge_tests_list_screen](../lib/features/skills/listening/screens/cambridge_tests_list_screen.dart) | no | 30 → 30 | 11 → 11 | 1 → 1 | UNVERIFIED |
| [dictation_library_screen](../lib/features/skills/listening/screens/dictation_library_screen.dart) | no | 74 → 74 | 22 → 22 | 2 → 2 | UNVERIFIED |
| [listening_dictation_screen](../lib/features/skills/listening/screens/listening_dictation_screen.dart) | no | 162 → 162 | 58 → 58 | 3 → 3 | UNVERIFIED |
| [listening_hub_screen](../lib/features/skills/listening/screens/listening_hub_screen.dart) | yes | 43 → 1 | 14 → 0 | 3 → 0 | [image](screenshots/ui-consistency/after/listening.png) |
| [listening_ipa_screen](../lib/features/skills/listening/screens/listening_ipa_screen.dart) | no | 87 → 87 | 26 → 26 | 6 → 6 | UNVERIFIED |
| [listening_result_screen](../lib/features/skills/listening/screens/listening_result_screen.dart) | no | 101 → 101 | 32 → 32 | 6 → 6 | UNVERIFIED |
| [listening_test_screen](../lib/features/skills/listening/screens/listening_test_screen.dart) | no | 82 → 82 | 23 → 23 | 4 → 4 | UNVERIFIED |
| [cambridge_reading_tests_screen](../lib/features/skills/reading/screens/cambridge_reading_tests_screen.dart) | no | 34 → 34 | 13 → 13 | 1 → 1 | UNVERIFIED |
| [reading_hub_screen](../lib/features/skills/reading/screens/reading_hub_screen.dart) | yes | 56 → 1 | 26 → 0 | 2 → 0 | [image](screenshots/ui-consistency/after/reading.png) |
| [reading_practice_screen](../lib/features/skills/reading/screens/reading_practice_screen.dart) | no | 16 → 16 | 13 → 13 | 0 → 0 | UNVERIFIED |
| [reading_result_screen](../lib/features/skills/reading/screens/reading_result_screen.dart) | no | 62 → 62 | 24 → 24 | 3 → 3 | UNVERIFIED |
| [speaking_forecast_screen](../lib/features/skills/speaking/screens/speaking_forecast_screen.dart) | no | 82 → 82 | 36 → 36 | 3 → 3 | UNVERIFIED |
| [speaking_hub_screen](../lib/features/skills/speaking/screens/speaking_hub_screen.dart) | yes | 21 → 3 | 6 → 0 | 1 → 0 | [image](screenshots/ui-consistency/after/speaking.png) |
| [speaking_part1_compulsory_screen](../lib/features/skills/speaking/screens/speaking_part1_compulsory_screen.dart) | no | 29 → 29 | 11 → 11 | 1 → 1 | UNVERIFIED |
| [speaking_part1_topics_screen](../lib/features/skills/speaking/screens/speaking_part1_topics_screen.dart) | no | 39 → 39 | 15 → 15 | 1 → 1 | UNVERIFIED |
| [speaking_part2_3_screen](../lib/features/skills/speaking/screens/speaking_part2_3_screen.dart) | no | 53 → 53 | 21 → 21 | 1 → 1 | UNVERIFIED |
| [speaking_practice_screen](../lib/features/skills/speaking/screens/speaking_practice_screen.dart) | no | 124 → 124 | 42 → 42 | 4 → 4 | UNVERIFIED |
| [speaking_roulette_screen](../lib/features/skills/speaking/screens/speaking_roulette_screen.dart) | no | 60 → 60 | 24 → 24 | 2 → 2 | UNVERIFIED |
| [speaking_shadowing_library_screen](../lib/features/skills/speaking/screens/speaking_shadowing_library_screen.dart) | no | 21 → 21 | 12 → 12 | 1 → 1 | UNVERIFIED |
| [speaking_shadowing_screen](../lib/features/skills/speaking/screens/speaking_shadowing_screen.dart) | no | 104 → 104 | 36 → 36 | 7 → 7 | UNVERIFIED |
| [writing_hub_screen](../lib/features/skills/writing/screens/writing_hub_screen.dart) | yes | 18 → 0 | 7 → 0 | 1 → 0 | [image](screenshots/ui-consistency/after/writing.png) |
| [writing_practice_screen](../lib/features/skills/writing/screens/writing_practice_screen.dart) | no | 118 → 118 | 45 → 45 | 2 → 2 | UNVERIFIED |
| [writing_tests_list_screen](../lib/features/skills/writing/screens/writing_tests_list_screen.dart) | no | 36 → 36 | 13 → 13 | 2 → 2 | UNVERIFIED |
| [writing_translation_hub_screen](../lib/features/skills/writing/screens/writing_translation_hub_screen.dart) | no | 37 → 37 | 9 → 9 | 1 → 1 | UNVERIFIED |
| [writing_translation_practice_screen](../lib/features/skills/writing/screens/writing_translation_practice_screen.dart) | no | 49 → 49 | 20 → 20 | 1 → 1 | UNVERIFIED |
| [writing_translation_screen](../lib/features/skills/writing/screens/writing_translation_screen.dart) | no | 24 → 24 | 12 → 12 | 2 → 2 | UNVERIFIED |
| [writing_translation_topics_screen](../lib/features/skills/writing/screens/writing_translation_topics_screen.dart) | no | 21 → 21 | 10 → 10 | 1 → 1 | UNVERIFIED |

The 20-case Grammar/Flashcard and 60-case catalog/four-hub matrices exercise responsive states separately. Other detail screens and captures do not inherit those checks. Advanced-Grammar wrapping was fixed after the screenshot run and passed the final 60-case matrix. Occurrence-level remaining color expressions retain REVIEW_REQUIRED or the scanner’s compositing/content classification; game colors, transparent layers and media scrims are not blindly normalized.
