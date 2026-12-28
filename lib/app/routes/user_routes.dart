import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/network/supabase_service.dart';
import '../../core/storage/user_scope.dart';
import '../../services/learner_setup.dart';
import '../../features/home/screens/home_screen.dart';
import '../../features/onboarding/screens/onboarding_screen.dart';
import '../../features/placement_test/screens/survey_referral_screen.dart';
import '../../services/survey_service.dart';
import '../../features/auth/login/screens/login_screen.dart';
import '../../features/auth/login/screens/learner_setup_screen.dart';
import '../../features/placement_test/screens/survey_goal_screen.dart';
import '../../features/placement_test/screens/survey_current_level_screen.dart';
import '../../features/placement_test/screens/survey_time_screen.dart';
import '../../features/placement_test/screens/survey_summary_screen.dart';
import '../../features/placement_test/screens/survey_starting_point_screen.dart';
import '../../features/placement_test/screens/entry_check_screen.dart';
import '../../features/learning/screens/learning_roadmap_screen.dart';
import '../../features/profile/screens/material_roadmap_screen.dart';
import '../../features/profile/screens/learning_progress_screen.dart';
import '../../models/material_progress.dart';
import '../../features/learning/screens/ielts_topic_screen.dart';
import '../../features/learning/screens/course_list_screen.dart';
import '../../features/flashcard/screens/flashcard_review_screen.dart';
import '../../features/flashcard/screens/create_flashcard_screen.dart';
import '../../features/flashcard/screens/deck_detail_screen.dart';
import '../../features/flashcard/screens/deck_quiz_screen.dart';
import '../../features/flashcard/screens/personal_decks_screen.dart';
import '../../features/flashcard/screens/personal_deck_words_screen.dart';
import '../../models/edu_word.dart';
import '../../features/ai_tutor/screens/ai_tutor_chat_screen.dart';
import '../../features/ai_tutor/screens/ai_tool_detail_screen.dart';
import '../../features/ai_tutor/screens/ai_history_screen.dart';
import '../../features/profile/screens/profile_screen.dart';
import '../../features/profile/screens/settings_screen.dart';
import '../../features/profile/screens/edit_profile_screen.dart';
import '../../features/profile/screens/favorite_words_screen.dart';
import '../../features/profile/screens/quiz_history_screen.dart';
import '../../features/profile/screens/activity_history_screen.dart';
import '../../features/profile/screens/study_history_screen.dart';
import '../../features/profile/screens/audio_settings_screen.dart';
import '../../features/notifications/screens/study_reminder_screen.dart';
import '../../features/profile/screens/help_screen.dart';
import '../../features/documents/screens/document_list_screen.dart';
import '../../features/skills/listening/screens/dictation_library_screen.dart';
import '../../features/skills/listening/screens/original_dictation_review_entry.dart';
import '../../services/original_dictation_review_recommendation.dart';
import '../../features/skills/listening/screens/original_listening_review_entry.dart';
import '../../services/original_listening_review_recommendation.dart';
import '../../features/skills/listening/screens/listening_hub_screen.dart';
import '../../features/skills/listening/screens/listening_ipa_screen.dart';
import '../../features/skills/listening/screens/cambridge_tests_list_screen.dart';
import '../../features/skills/listening/screens/listening_test_screen.dart';
import '../../features/skills/listening/models/listening_test_model.dart';
import '../../features/skills/reading/screens/cloud_reading_screen.dart';
import '../../features/skills/reading/screens/reading_original_practice_screen.dart';
import '../../features/skills/reading/screens/original_reading_review_entry.dart';
import '../../services/original_reading_review_recommendation.dart';
import '../../services/original_reading_typed_review_recommendation.dart';
import '../../features/skills/reading/screens/original_reading_typed_review_entry.dart';
import '../../features/assessment/screens/server_assessment_screen.dart';
import '../../features/grammar/screens/grammar_lesson_detail_screen.dart';
import '../../features/grammar/screens/original_grammar_review_entry.dart';
import '../../services/original_grammar_review_recommendation.dart';
import '../../features/skills/speaking/screens/speaking_hub_screen.dart';
import '../../features/skills/speaking/screens/speaking_forecast_screen.dart';
import '../../features/skills/speaking/screens/speaking_part1_compulsory_screen.dart';
import '../../features/skills/speaking/screens/speaking_part1_topics_screen.dart';
import '../../features/skills/speaking/screens/speaking_part2_3_screen.dart';
import '../../features/skills/speaking/screens/speaking_roulette_screen.dart';
import '../../features/skills/speaking/screens/speaking_practice_screen.dart';
import '../../features/skills/speaking/screens/speaking_shadowing_library_screen.dart';
import '../../features/skills/speaking/screens/speaking_shadowing_screen.dart';
import '../../features/skills/speaking/models/speaking_shadowing_model.dart';
import '../../features/skills/speaking/models/speaking_model.dart';
import '../../features/skills/writing/screens/writing_hub_screen.dart';
import '../../features/skills/writing/screens/writing_tests_list_screen.dart';
import '../../features/skills/writing/screens/writing_practice_screen.dart';
import '../../features/skills/writing/screens/writing_translation_hub_screen.dart';
import '../../features/skills/writing/screens/writing_translation_practice_screen.dart';
import '../../features/skills/writing/models/writing_translation_model.dart';
import '../../features/skills/writing/models/writing_model.dart';
import '../../shared/layouts/mobile_scaffold.dart';
import 'route_arguments.dart';
import 'study_time_tracking.dart';
import '../../models/vocabulary_catalog.dart';
import '../../features/learning/screens/vocabulary_topic_loader.dart';

const legacyPasswordPaths = [
  '/change-password',
  '/forgot-password',
  '/reset-password',
];

bool _hasPayload<T>(GoRouterState state, String field) =>
    RouteArguments(state.extra).value<T>(field) != null;

bool _hasVocabularyTopic(GoRouterState state) {
  if (state.extra is VocabularyTopicSummary) return true;
  final topic = state.extra;
  if (topic is! Map<String, dynamic>) return false;
  final args = RouteArguments(topic);
  final words = topic['words'];
  return args.text('id') != null &&
      args.text('title') != null &&
      words is List &&
      words.every((word) =>
          word is Map<String, dynamic> &&
          word['id'] is int &&
          word['title'] is String);
}

MaterialPage<void> _studyPage(GoRouterState state, Widget child,
        {bool requiresInput = false}) =>
    MaterialPage<void>(
        key: state.pageKey,
        name: requiresInput ? activeStudyInteractionRouteName : activeStudyRouteName,
        child: child);

List<RouteBase> get userRoutes => [
      GoRoute(
          path: '/entry-check',
          builder: (context, state) => const EntryCheckScreen()),
      for (final path in [
        '/entry',
        '/setup-loading',
        '/setup-error',
        '/setup-conflict'
      ])
        GoRoute(
            path: path,
            builder: (context, state) => const LearnerSetupScreen()),
      GoRoute(
        path: '/consent',
        redirect: (context, state) => '/onboarding',
      ),
      GoRoute(
        path: '/reauth',
        builder: (context, state) =>
            const OnboardingScreen(reauthenticate: true),
      ),
      // 1. App Starting Screen: Onboarding Screen
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),

      // 2. Step 1/4: Goal Survey
      GoRoute(
        path: '/survey-goal',
        builder: (context, state) => const SurveyGoalScreen(),
      ),

      // 3. Step 2/4: Level Survey
      GoRoute(
        path: '/survey-level',
        builder: (context, state) => const SurveyCurrentLevelScreen(),
      ),

      // Retired six-step links resume the restored four-step flow.
      for (final path in [
        '/survey-target',
        '/survey-skills',
        '/survey-preferences'
      ])
        GoRoute(path: path, redirect: (_, __) => SurveyService().resumePath),

      // Step 3/4: daily duration.
      GoRoute(
        path: '/survey-time',
        builder: (context, state) => const SurveyTimeScreen(),
      ),

      // 5. Step 4/4: Referral Channel Survey (Bạn biết đến chúng mình từ đâu?)
      GoRoute(
        path: '/survey-priority',
        builder: (context, state) => const SurveyReferralScreen(),
      ),

      GoRoute(
          path: '/survey-referral', redirect: (_, __) => '/survey-priority'),

      // 6. Post-Survey Summary & Thank You Screen (Cảm ơn bạn! 🎉)
      GoRoute(
        path: '/survey-summary',
        builder: (context, state) => const SurveySummaryScreen(),
      ),

      // 7. Starting Point / Skill Test (Chọn điểm khởi đầu của bạn)
      GoRoute(
        path: '/survey-start',
        builder: (context, state) => const SurveyStartingPointScreen(),
      ),

      // 8. Google sign-in
      GoRoute(
        path: '/login',
        pageBuilder: (context, state) {
          final needsConsent = LearnerSetup.instance.hasValidSession &&
              LearnerSetup.instance.status == SetupStatus.consent;
          final requested = state.extra;
          final entry = switch (state.uri.queryParameters['entry']) {
            'survey' => AuthEntryPoint.onboardingCompleted,
            'expired' => AuthEntryPoint.sessionExpired,
            _ => requested is AuthEntryPoint
                ? requested
                : state.uri.queryParameters['fromSurvey'] == 'true'
                    ? AuthEntryPoint.onboardingCompleted
                    : AuthEntryPoint.welcomeLogin,
          };
          if (needsConsent ||
              state.uri.queryParameters['sheet'] == 'true' ||
              requested is AuthEntryPoint ||
              requested == 'sheet') {
            return LoginSheetPage(
                key: state.pageKey, entry: entry, consentOnly: needsConsent);
          }
          return MaterialPage<void>(
              key: state.pageKey, child: LoginScreen(entry: entry));
        },
      ),
      for (final path in legacyPasswordPaths)
        GoRoute(
          path: path,
          redirect: (context, state) =>
              SupabaseService.instance.auth.currentSession == null
                  ? '/login'
                  : '/',
        ),

      // 9. Main App Layout - Persistent Shell & Stateful IndexedStack
      StatefulShellRoute.indexedStack(
        builder: (BuildContext context, GoRouterState state,
            StatefulNavigationShell navigationShell) {
          return MobileScaffold(navigationShell: navigationShell);
        },
        branches: <StatefulShellBranch>[
          // Branch 0: Home Tab (Index 0)
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),

          // Branch 1: Learning Tab (Index 1)
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/learning',
                redirect: (context, state) =>
                    switch (state.uri.queryParameters['tab']) {
                  'cefr' => '/learning/vocabulary',
                  'ielts' => '/learning/ielts',
                  'grammar' => '/learning/grammar',
                  _ => null,
                },
                builder: (context, state) =>
                    const LearningRoadmapScreen(showOverview: true),
                routes: [
                  GoRoute(
                      path: 'vocabulary',
                      builder: (context, state) =>
                          const LearningRoadmapScreen(initialTab: 'cefr')),
                  GoRoute(
                      path: 'ielts',
                      builder: (context, state) =>
                          const LearningRoadmapScreen(initialTab: 'ielts')),
                  GoRoute(
                      path: 'grammar',
                      builder: (context, state) => const CourseListScreen()),
                ],
              ),
            ],
          ),

          // Branch 2: AI Center; tools/history retain their existing routes.
          StatefulShellBranch(routes: <RouteBase>[
            GoRoute(
                path: '/ai',
                builder: (context, state) =>
                    const AiTutorChatScreen(centerOverview: true)),
          ]),

          // Branch 3: Profile Tab (Index 3)
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/profile',
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),

      // Existing functionality remains accessible from Learning and AI.
      GoRoute(
          path: '/flashcards',
          redirect: (context, state) => '/learning/vocabulary'),
      GoRoute(
          path: '/ai-tutor',
          pageBuilder: (context, state) {
            final extra = RouteArguments(state.extra);
            return _studyPage(state, AiTutorChatScreen(
                initialPrompt: extra.text('initialPrompt'),
                initialMode: extra.text('initialMode')), requiresInput: true);
          }),

      // Profile extensions
      GoRoute(
          path: '/profile/progress',
          builder: (_, __) => const LearningProgressScreen()),
      GoRoute(
          path: '/profile/roadmap',
          builder: (_, __) => const MaterialRoadmapScreen()),
      GoRoute(
          path: '/profile/roadmap/:module',
          builder: (_, state) => MaterialRoadmapScreen(
              module: MaterialModule.values
                  .where((m) => m.name == state.pathParameters['module'])
                  .firstOrNull)),
      GoRoute(
          path: '/profile/roadmap/:module/:activityId',
          builder: (_, state) => MaterialRoadmapScreen(
              module: MaterialModule.values
                  .where((m) => m.name == state.pathParameters['module'])
                  .firstOrNull,
              activityId: state.pathParameters['activityId'])),
      GoRoute(
          path: '/profile/favorites',
          builder: (_, __) => const FavoriteWordsScreen()),
      GoRoute(
          path: '/profile/activity-history',
          builder: (_, state) => ActivityHistoryScreen(
              launchLease: RouteArguments(state.extra)
                  .value<UserLease>('launchLease'))),
      GoRoute(
          path: '/profile/study-history',
          builder: (_, __) => const StudyHistoryScreen()),
      GoRoute(
          path: '/profile/history',
          builder: (_, state) => QuizHistoryScreen(
              launchLease: RouteArguments(state.extra)
                  .value<UserLease>('launchLease'))),
      GoRoute(
          path: '/profile/history/:deckId/:sessionId',
          builder: (_, state) => QuizHistoryScreen(
              deckId: state.pathParameters['deckId'],
              sessionId: state.pathParameters['sessionId'],
              launchLease: RouteArguments(state.extra)
                  .value<UserLease>('launchLease'))),
      GoRoute(
          path: '/settings/audio',
          builder: (_, __) => const AudioSettingsScreen()),
      GoRoute(
          path: '/settings/reminders',
          builder: (_, __) => const StudyReminderScreen()),
      GoRoute(path: '/settings/help', builder: (_, __) => const HelpScreen()),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/edit-profile',
        builder: (context, state) => const EditProfileScreen(),
      ),

      // Sub-screens & Details
      GoRoute(
        path: '/ielts-topic',
        redirect: (context, state) =>
            _hasVocabularyTopic(state) ? null : '/learning',
        builder: (context, state) => state.extra is VocabularyTopicSummary
            ? VocabularyTopicLoader(
                summary: state.extra! as VocabularyTopicSummary)
            : IeltsTopicScreen(topic: state.extra! as Map<String, dynamic>),
      ),
      GoRoute(
        path: '/flashcard-review',
        redirect: (_, state) =>
            RouteArguments(state.extra).text('level') == null
                ? '/learning'
                : null,
        pageBuilder: (context, state) {
          final extra = RouteArguments(state.extra);
          final personalDeckId = extra.text('level') == 'PERSONAL'
              ? extra.value<String>('personalDeckId')
              : null;
          // The account may have changed between tapping the deck and routing.
          if (personalDeckId != null &&
              extra.value<UserLease>('personalLease')?.isCurrent != true) {
            return MaterialPage<void>(key: state.pageKey,
                child: const PersonalDecksScreen());
          }
          final sourceLease = extra.value<UserLease>('sourceLease');
          if (sourceLease != null && !sourceLease.isCurrent) {
            // Never instantiate a screen that would capture the new owner
            // while consuming the old Home checkpoint / due action.
            return MaterialPage<void>(
                key: state.pageKey, child: const StaleFlashcardLaunchScreen());
          }
          // Flashcards declare active study only after words are available.
          return MaterialPage<void>(
            key: state.pageKey,
            child: FlashcardReviewScreen(
              personalDeckId: personalDeckId,
              sourceLease: sourceLease ??
                  (personalDeckId != null
                      ? extra.value<UserLease>('personalLease')
                      : null),
              level: extra.text('level')!,
              levelTitle: extra.text('levelTitle') ?? 'Bộ thẻ học tập',
              mode: extra.text('mode') ?? 'study',
              customWords: extra.value<List<EduWord>>('customWords'),
              startIndex: extra.index('startIndex'),
              cefrPractice: extra.value<bool>('cefrPractice') == true,
              ieltsPractice: extra.value<bool>('ieltsPractice') == true,
            ),
          );
        },
      ),
      GoRoute(
        path: '/deck-detail',
        redirect: (_, state) =>
            RouteArguments(state.extra).text('deckId') == null
                ? '/learning'
                : null,
        builder: (context, state) {
          final extra = RouteArguments(state.extra);
          return DeckDetailScreen(
            deckId: extra.text('deckId')!,
            deckTitle: extra.text('deckTitle') ?? 'Bộ thẻ học tập',
          );
        },
      ),
      GoRoute(
        path: '/deck-quiz',
        redirect: (_, state) =>
            RouteArguments(state.extra).text('deckId') == null
                ? '/learning'
                : null,
        builder: (context, state) {
          final extra = RouteArguments(state.extra);
          return DeckQuizScreen(
            deckId: extra.text('deckId')!,
            deckTitle: extra.text('deckTitle') ?? 'Bộ thẻ học tập',
            personalLease: extra.value<UserLease>('personalLease'),
          );
        },
      ),
      GoRoute(
        path: '/create-flashcard',
        builder: (context, state) {
          final extra = RouteArguments(state.extra);
          return CreateFlashcardScreen(
            preselectedDeckId: extra.text('preselectedDeckId'),
            editWord: extra.value<EduWord>('editWord'),
            personalLease: extra.value<UserLease>('personalLease'),
          );
        },
      ),
      GoRoute(
        path: '/personal-decks',
        builder: (context, state) => const PersonalDecksScreen(),
      ),
      GoRoute(
        path: '/personal-decks/detail',
        redirect: (_, state) {
          final extra = RouteArguments(state.extra);
          return extra.text('deckId') == null ||
                  extra.value<UserLease>('personalLease') == null
              ? '/personal-decks' : null;
        },
        builder: (_, state) {
          final extra = RouteArguments(state.extra);
          return PersonalDeckWordsScreen(
            deckId: extra.text('deckId')!,
            lease: extra.value<UserLease>('personalLease')!,
          );
        },
      ),
      GoRoute(
        path: '/documents',
        builder: (context, state) => const DocumentListScreen(),
      ),

      // Skill Practice Screens (Listening, Reading, Speaking, Writing)
      GoRoute(
        path: '/skill/:skillType',
        builder: (context, state) {
          final skillType =
              (state.pathParameters['skillType'] ?? 'listening').toLowerCase();
          switch (skillType) {
            case 'reading':
              return const CloudReadingScreen();
            case 'speaking':
              return const SpeakingHubScreen();
            case 'writing':
              return const WritingHubScreen();
            case 'listening':
            default:
              return const ListeningHubScreen();
          }
        },
      ),
      GoRoute(
        path: '/listening/ipa',
        builder: (_, state) => ListeningIpaScreen(
            initialSoundPairId: state.uri.queryParameters['pair'],
            initialAttemptId: state.uri.queryParameters['attempt']),
      ),
      GoRoute(
        path: '/listening',
        builder: (context, state) => const ListeningHubScreen(),
      ),
      GoRoute(
        path: '/listening/studydeck-practice',
        redirect: (_, state) => state.extra == null || state.extra is UserLease ||
            state.extra is OriginalListeningReviewLaunch
            ? null : '/listening',
        pageBuilder: (_, state) {
          final extra = state.extra;
          if (extra is OriginalListeningReviewLaunch) {
            // Loading/denial must not count as study time. The existing
            // ListeningTestScreen announces active learning on valid entry.
            return MaterialPage<void>(key: state.pageKey,
                child: OriginalListeningReviewEntry(launch: extra));
          }
          return _studyPage(state, ListeningTestScreen.original(
            launchLease: extra as UserLease? ?? UserScope.instance.capture(),
          ));
        },
      ),
      GoRoute(
        path: '/listening/suggested',
        redirect: (_, state) =>
            _hasPayload<ListeningTest>(state, 'test') ? null : '/listening',
        builder: (_, state) {
          final test =
              RouteArguments(state.extra).value<ListeningTest>('test')!;
          return CambridgeTestsListScreen(
              volume: test.bookSeries ?? 0, tests: [test]);
        },
      ),

      // Legacy entry retains its URL while opening the existing grammar catalog.
      GoRoute(
        path: '/grammar',
        redirect: (context, state) => '/learning/grammar',
      ),
      GoRoute(
        path: '/grammar/studydeck-practice',
        redirect: (_, state) => state.extra is OriginalGrammarReviewLaunch
            ? null : '/learning',
        pageBuilder: (_, state) => MaterialPage<void>(
          key: state.pageKey,
          child: OriginalGrammarReviewEntry(
            launch: state.extra! as OriginalGrammarReviewLaunch,
          ),
        ),
      ),
      GoRoute(
        path: '/grammar/lesson',
        redirect: (_, state) =>
            RouteArguments(state.extra).text('lessonId') == null
                ? '/learning/grammar'
                : null,
        pageBuilder: (context, state) {
          final extra = RouteArguments(state.extra);
          final lessonId = extra.text('lessonId')!;
          final initialSubtopicIndex = extra.index('initialSubtopicIndex');
          final minutes = extra.value<int>('sessionMinutes');
          // Grammar's own phase starts only after material is actually loaded.
          return MaterialPage<void>(
            key: state.pageKey,
            child: GrammarLessonDetailScreen(
              lessonId: lessonId,
              launchLease: extra.value<UserLease>('launchLease'),
              initialSubtopicIndex: initialSubtopicIndex,
              resumeSubtopicId: extra.text('resumeSubtopicId'),
              startSubtopicId: extra.text('startSubtopicId'),
              sessionMinutes:
                  minutes != null && minutes > 0 && minutes <= 30 ? minutes : null,
            ),
          );
        },
      ),

      // AI Tutor Direct Chat Screen (Powered by Gemini)
      GoRoute(
        path: '/ai/history',
        builder: (_, __) => const AiHistoryScreen(),
      ),
      GoRoute(
        path: '/ai/tools/:tool',
        builder: (_, state) => AiToolDetailScreen(
          tool: AiTool.fromPath(state.pathParameters['tool']),
        ),
      ),
      GoRoute(
        path: '/ai-tutor/chat',
        pageBuilder: (context, state) {
          final extra = RouteArguments(state.extra);
          return _studyPage(state, AiTutorChatScreen(
            initialPrompt: extra.text('initialPrompt'),
            initialMode: extra.text('initialMode'),
          ), requiresInput: true);
        },
      ),

      // Compile-time QA entry only. Authentication and audience are server-owned.
      if (const bool.fromEnvironment('STUDYDECK_READING_QA'))
        GoRoute(
          path: '/reading/qa',
          builder: (_, __) => const ServerAssessmentScreen(
            kind: 'reading',
            readingQaOnly: true,
          ),
        ),

      // IELTS Reading Module Routes
      GoRoute(
        path: '/reading',
        builder: (context, state) => CloudReadingScreen(
            initialTestId: state.uri.queryParameters['test']),
      ),
      // Local, original practice only. A recommendation carries its
      // captured owner lease through the route; a public deep link may start
      // the independent practice with the current account (or as guest).
      GoRoute(
        path: '/reading/studydeck-practice',
        redirect: (_, state) => state.extra == null || state.extra is UserLease ||
                state.extra is OriginalReadingReviewLaunch
            ? null : '/reading',
        pageBuilder: (_, state) {
          final launch = state.extra;
          // The actual practice reports its readiness after any receipt
          // revalidation. The loading/error route itself is not study.
          if (launch is OriginalReadingReviewLaunch) {
            return MaterialPage<void>(
              key: state.pageKey,
              child: OriginalReadingReviewEntry(launch: launch),
            );
          }
          return MaterialPage<void>(
            key: state.pageKey,
            child: ReadingOriginalPracticeScreen(
              returnLabel: 'Quay lại',
              ownerLease: launch as UserLease? ?? UserScope.instance.capture(),
            ),
          );
        },
      ),
      GoRoute(
        path: '/reading/studydeck-typed-practice',
        redirect: (_, state) => state.extra is OriginalReadingTypedReviewLaunch
            ? null : '/reading',
        pageBuilder: (_, state) => MaterialPage<void>(
          key: state.pageKey,
          child: OriginalReadingTypedReviewEntry(
            launch: state.extra as OriginalReadingTypedReviewLaunch,
          ),
        ),
      ),
      GoRoute(
        path: '/reading/practice',
        redirect: (_, state) => '/reading',
      ),
      GoRoute(
        path: '/reading/result',
        redirect: (_, state) => '/reading',
      ),

      // Dictation Module Routes
      GoRoute(
        path: '/dictation',
        builder: (context, state) => const DictationLibraryScreen(),
      ),
      GoRoute(
        path: '/dictation/studydeck-practice',
        redirect: (_, state) => state.extra is OriginalDictationReviewLaunch
            ? null : '/dictation',
        pageBuilder: (_, state) => MaterialPage<void>(key: state.pageKey,
          child: OriginalDictationReviewEntry(launch: state.extra as OriginalDictationReviewLaunch)),
      ),
      GoRoute(
        path: '/dictation/practice',
        redirect: (_, state) => '/dictation',
      ),

      // Speaking Module Routes
      GoRoute(
        path: '/speaking',
        builder: (context, state) => const SpeakingHubScreen(),
      ),
      GoRoute(
        path: '/speaking/forecast',
        builder: (context, state) => const SpeakingForecastScreen(),
      ),
      GoRoute(
        path: '/speaking/part1-compulsory',
        builder: (context, state) => const SpeakingPart1CompulsoryScreen(),
      ),
      GoRoute(
        path: '/speaking/part1-topics',
        builder: (context, state) => const SpeakingPart1TopicsScreen(),
      ),
      GoRoute(
        path: '/speaking/part2-3',
        builder: (context, state) => const SpeakingPart23Screen(),
      ),
      GoRoute(
        path: '/speaking/roulette',
        builder: (context, state) => const SpeakingRouletteScreen(),
      ),
      GoRoute(
        path: '/speaking/practice',
        redirect: (_, state) =>
            _hasPayload<SpeakingTopic>(state, 'topic') ? null : '/speaking',
        pageBuilder: (context, state) {
          final extra = RouteArguments(state.extra);
          final topic = extra.value<SpeakingTopic>('topic')!;
          final initialIndex = extra.index('initialIndex');
          return _studyPage(state, SpeakingPracticeScreen(
            topic: topic,
            initialQuestionIndex: initialIndex,
          ));
        },
      ),
      GoRoute(
        path: '/speaking/shadowing',
        builder: (context, state) => const SpeakingShadowingLibraryScreen(),
      ),
      GoRoute(
        path: '/speaking/shadowing/practice',
        redirect: (_, state) =>
            _hasPayload<ShadowingExercise>(state, 'exercise')
                ? null
                : '/speaking/shadowing',
        pageBuilder: (context, state) {
          final extra = RouteArguments(state.extra);
          final exercise = extra.value<ShadowingExercise>('exercise')!;
          return _studyPage(state, SpeakingShadowingScreen(exercise: exercise));
        },
      ),

      // Writing Module Routes
      GoRoute(
        path: '/writing',
        builder: (context, state) => const WritingHubScreen(),
      ),
      GoRoute(
        path: '/writing/tests',
        builder: (context, state) => const WritingTestsListScreen(),
      ),
      GoRoute(
        path: '/writing/practice',
        redirect: (_, state) =>
            _hasPayload<WritingPrompt>(state, 'prompt') ? null : '/writing',
        builder: (context, state) {
          final extra = RouteArguments(state.extra);
          final prompt = extra.value<WritingPrompt>('prompt')!;
          return WritingPracticeScreen(prompt: prompt);
        },
      ),
      GoRoute(
        path: '/writing/translation',
        builder: (context, state) => const WritingTranslationHubScreen(),
      ),
      GoRoute(
        path: '/writing/translation/practice',
        redirect: (_, state) =>
            _hasPayload<WritingTranslationExercise>(state, 'exercise')
                ? null
                : '/writing/translation',
        pageBuilder: (context, state) {
          final extra = RouteArguments(state.extra);
          final exercise = extra.value<WritingTranslationExercise>('exercise')!;
          final index = extra.index('initialIndex');
          return _studyPage(state, WritingTranslationPracticeScreen(
            exercise: exercise,
            initialSentenceIndex: index,
          ));
        },
      ),
    ];
