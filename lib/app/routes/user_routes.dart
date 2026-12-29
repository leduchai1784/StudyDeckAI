import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/network/supabase_service.dart';
import '../../core/storage/user_scope.dart';
import '../../services/learner_setup.dart';
import '../../services/cloud_learning_catalog.dart';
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
import '../../features/skills/listening/screens/listening_dictation_screen.dart';
import '../../services/current_dictation_review_recommendation.dart';
import '../../features/skills/listening/screens/listening_hub_screen.dart';
import '../../features/skills/listening/screens/listening_ipa_screen.dart';
import '../../services/ipa_exact_review_recommendation.dart';
import '../../features/skills/listening/screens/cambridge_tests_list_screen.dart';
import '../../features/skills/listening/models/listening_test_model.dart';
import '../../services/listening_service.dart';
import '../../features/skills/reading/screens/cloud_reading_screen.dart';
import '../../features/assessment/screens/server_assessment_screen.dart';
import '../../features/grammar/screens/grammar_lesson_detail_screen.dart';
import '../../services/agent_grammar_review_service.dart';
import '../../services/grammar_nouns_path_service.dart';
import '../../features/skills/speaking/screens/speaking_hub_screen.dart';
import '../../features/skills/speaking/screens/speaking_forecast_screen.dart';
import '../../features/skills/speaking/screens/speaking_part1_compulsory_screen.dart';
import '../../features/skills/speaking/screens/speaking_part1_topics_screen.dart';
import '../../features/skills/speaking/screens/speaking_part2_3_screen.dart';
import '../../features/skills/speaking/screens/speaking_practice_screen.dart';
import '../../features/skills/speaking/models/speaking_model.dart';
import '../../features/skills/speaking/data/speaking_forecast_repository.dart';
import '../../features/skills/writing/screens/writing_hub_screen.dart';
import '../../features/skills/writing/screens/writing_tests_list_screen.dart';
import '../../features/skills/writing/screens/writing_practice_screen.dart';
import '../../features/skills/writing/screens/writing_translation_hub_screen.dart';
import '../../features/skills/writing/screens/writing_translation_practice_screen.dart';
import '../../features/skills/writing/models/writing_translation_model.dart';
import '../../features/skills/writing/models/writing_model.dart';
import '../../features/skills/writing/data/writing_catalog_repository.dart';
import '../../features/skills/writing/data/writing_translation_repository.dart';
import '../../shared/widgets/learning_ui.dart';
import '../../shared/layouts/mobile_scaffold.dart';
import 'route_arguments.dart';
import 'study_time_tracking.dart';
import '../../models/vocabulary_catalog.dart';
import '../../features/learning/screens/vocabulary_topic_loader.dart';
import '../../features/learning/topic_flashcard_entry.dart';

const legacyPasswordPaths = [
  '/change-password',
  '/forgot-password',
  '/reset-password',
];

bool _hasPayload<T>(GoRouterState state, String field) =>
    RouteArguments(state.extra).value<T>(field) != null;

bool _hasVocabularyTopic(GoRouterState state) =>
    state.extra is VocabularyTopicSummary;

String? _legacyVocabularyRedirect(GoRouterState state, String field,
    {bool review = false, bool quiz = false}) {
  final args = RouteArguments(state.extra);
  final key = args.text(field)?.toUpperCase();
  if (key == null) return '/learning';
  if (!CloudLearningCatalog.enabled) return null;
  // An explicit private quiz is a different owner-bound route, not a
  // legacy catalog deck. Never redirect a valid selected private identity.
  if (quiz && args.value<UserLease>('personalLease') != null) return null;
  if (key == 'SAMPLE_LIBRARY') return '/learning/vocabulary';
  if (key == 'PERSONAL' &&
      (!review || args.text('personalDeckId') == null)) {
    return '/personal-decks';
  }
  return null;
}

MaterialPage<void> _studyPage(GoRouterState state, Widget child,
        {bool requiresInput = false}) =>
    MaterialPage<void>(
        key: state.pageKey,
        name: requiresInput ? activeStudyInteractionRouteName : activeStudyRouteName,
        child: child);

// A roadmap overlay may coexist with the already-mounted main shell.
// Keep its catalog entry on the root Navigator and bind it to the displayed
// account, without mounting a second StatefulShellRoute navigator key.
Widget _roadmapCatalog(GoRouterState state, String module) {
  final lease = RouteArguments(state.extra).value<UserLease>('launchLease');
  Widget expired() => const LearningPage(
    title: 'Học liệu',
    showBackButton: true,
    children: [
      LearningStatePanel(
        kind: LearningStateKind.sessionExpired,
        message: 'Phiên đăng nhập đã thay đổi. Hãy quay lại Lộ trình.',
      ),
    ],
  );
  if (lease == null) return expired();
  return ListenableBuilder(
    listenable: lease.scope,
    builder: (_, __) {
      if (!lease.isCurrent) return expired();
      return switch (module) {
        'vocabulary' => const LearningRoadmapScreen(initialTab: 'cefr'),
        'ielts' => const LearningRoadmapScreen(initialTab: 'ielts'),
        _ => const CourseListScreen(),
      };
    },
  );
}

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
                unifiedComposer: true,
                initialMode: extra.text('initialMode')), requiresInput: true);
          }),

      // Standalone aliases for catalog access from a root roadmap overlay.
      for (final module in ['vocabulary', 'ielts', 'grammar'])
        GoRoute(
          path: '/roadmap-catalog/$module',
          builder: (_, state) => _roadmapCatalog(state, module),
        ),

      // Profile extensions
      GoRoute(
          path: '/profile/progress',
          builder: (_, state) => LearningProgressScreen(
              launchLease: RouteArguments(state.extra)
                  .value<UserLease>('launchLease'))),
      GoRoute(
          path: '/profile/roadmap',
          builder: (_, state) => MaterialRoadmapScreen(
              launchLease: RouteArguments(state.extra)
                  .value<UserLease>('launchLease'))),
      GoRoute(
          path: '/profile/roadmap/:module',
          builder: (_, state) => MaterialRoadmapScreen(
              launchLease: RouteArguments(state.extra)
                  .value<UserLease>('launchLease'),
              module: MaterialModule.values
                  .where((m) => m.name == state.pathParameters['module'])
                  .firstOrNull)),
      GoRoute(
          path: '/profile/roadmap/:module/:activityId',
          builder: (_, state) => MaterialRoadmapScreen(
              launchLease: RouteArguments(state.extra)
                  .value<UserLease>('launchLease'),
              module: MaterialModule.values
                  .where((m) => m.name == state.pathParameters['module'])
                  .firstOrNull,
              activityId: state.pathParameters['activityId'])),
      GoRoute(
          path: '/profile/favorites',
          builder: (_, state) => FavoriteWordsScreen(
              launchLease: RouteArguments(state.extra)
                  .value<UserLease>('launchLease'))),
      GoRoute(
          path: '/profile/activity-history',
          builder: (_, state) => ActivityHistoryScreen(
              launchLease: RouteArguments(state.extra)
                  .value<UserLease>('launchLease'))),
      GoRoute(
          path: '/profile/study-history',
          builder: (_, state) => StudyHistoryScreen(
              launchLease: RouteArguments(state.extra)
                  .value<UserLease>('launchLease'))),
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
        builder: (context, state) => VocabularyTopicLoader(
            summary: state.extra! as VocabularyTopicSummary),
      ),
      GoRoute(
        path: '/flashcard-review',
        redirect: (_, state) =>
            _legacyVocabularyRedirect(state, 'level', review: true),
        pageBuilder: (context, state) {
          final extra = RouteArguments(state.extra);
          final personalDeckId = extra.text('level')?.toUpperCase() == 'PERSONAL'
              ? extra.text('personalDeckId')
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
          final reviewed = extra.value<ReviewedVocabularyLaunch>('reviewedVocabularyLaunch');
          final favorite = extra.value<FavoriteStudyLaunch>('favoriteStudyLaunch');
          final level = extra.text('level')!;
          final rawWords = extra.value<List<EduWord>>('customWords');
          final List<EduWord>? currentWords;
          ReviewedVocabularyLaunch? currentReviewed;
          if (!CloudLearningCatalog.enabled || personalDeckId != null) {
            // Explicit private membership is reread by the destination.
            currentWords = rawWords;
          } else if (reviewed != null &&
              identical(reviewed.lease, sourceLease) &&
              reviewed.lease.isCurrent &&
              reviewed.deckId.toUpperCase() == level.toUpperCase()) {
            currentWords = reviewed.words;
            currentReviewed = reviewed;
          } else if (favorite != null &&
              level.toUpperCase() == 'FAVORITES' &&
              identical(favorite.lease, sourceLease) &&
              favorite.lease.isCurrent) {
            currentWords = [favorite.word];
          } else {
            // A raw list, even with a current owner lease, is not source
            // authorization. Only canonical resolution or typed producers
            // provide learning content.
            currentWords = null;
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
              customWords: currentWords,
              reviewedVocabularyLaunch: currentReviewed,
              startIndex: extra.index('startIndex'),
              cefrPractice: extra.value<bool>('cefrPractice') == true,
              ieltsPractice: extra.value<bool>('ieltsPractice') == true,
            ),
          );
        },
      ),
      GoRoute(
        path: '/deck-detail',
        redirect: (_, state) => _legacyVocabularyRedirect(state, 'deckId'),
        builder: (context, state) {
          final extra = RouteArguments(state.extra);
          return DeckDetailScreen(
            deckId: extra.text('deckId')!,
            deckTitle: extra.text('deckTitle') ?? 'Bộ thẻ học tập',
            sourceLease: extra.value<UserLease>('sourceLease'),
          );
        },
      ),
      GoRoute(
        path: '/deck-quiz',
        redirect: (_, state) =>
            _legacyVocabularyRedirect(state, 'deckId', quiz: true),
        builder: (context, state) {
          final extra = RouteArguments(state.extra);
          return DeckQuizScreen(
            deckId: extra.text('deckId')!,
            deckTitle: extra.text('deckTitle') ?? 'Bộ thẻ học tập',
            personalLease: extra.value<UserLease>('personalLease'),
            sourceLease: extra.value<UserLease>('sourceLease'),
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
        builder: (context, state) => PersonalDecksScreen(
            launchLease: RouteArguments(state.extra)
                .value<UserLease>('launchLease')),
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
        builder: (_, state) {
          final extra = state.extra;
          if (extra is IpaExactReviewLaunch) {
            return ListeningIpaScreen.forExactReview(launch: extra);
          }
          return ListeningIpaScreen(
              initialSoundPairId: state.uri.queryParameters['pair'],
              initialAttemptId: state.uri.queryParameters['attempt']);
        },
      ),
      GoRoute(
        path: '/listening',
        builder: (context, state) => const ListeningHubScreen(),
      ),
      // Retired local lesson URLs never start a new practice. Existing
      // immutable receipts remain readable through Profile history.
      GoRoute(
        path: '/listening/studydeck-practice',
        redirect: (_, __) => '/listening',
      ),
      GoRoute(
        path: '/listening/suggested',
        redirect: (_, state) =>
            _hasPayload<ListeningTest>(state, 'test') ? null : '/listening',
        builder: (_, state) {
          final args = RouteArguments(state.extra);
          final requested = args.value<ListeningTest>('test')!;
          final lease = args.value<UserLease>('launchLease') ??
              UserScope.instance.capture();
          return _CloudLessonEntry<ListeningTest>(
            lease: lease,
            title: 'Đề luyện nghe',
            catalogRoute: '/listening',
            load: () async {
              final tests = await ListeningService.effective.fetchTests();
              return tests.where((test) => test.id == requested.id).singleOrNull;
            },
            open: (test) => CambridgeTestsListScreen(
                volume: test.bookSeries ?? 0, tests: [test]),
          );
        },
      ),

      // Legacy entry retains its URL while opening the existing grammar catalog.
      GoRoute(
        path: '/grammar',
        redirect: (context, state) => '/learning/grammar',
      ),
      GoRoute(
        path: '/grammar/studydeck-practice',
        redirect: (_, __) => '/learning/grammar',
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
              agentReviewLaunch: extra.value<AgentGrammarReviewLaunch>('agentReviewLaunch'),
              agentNounsPathLaunch: extra.value<AgentNounsPathLaunch>('agentNounsPathLaunch'),
              initialSubtopicId: extra.text('initialSubtopicId'),
              resumeSubtopicId: extra.text('resumeSubtopicId'),
              startSubtopicId: extra.text('startSubtopicId'),
              startWithTheory: extra.value<bool>('startWithTheory') == true,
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
            unifiedComposer: true,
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
      for (final path in [
        '/reading/studydeck-practice',
        '/reading/studydeck-typed-practice',
      ])
        GoRoute(path: path, redirect: (_, __) => '/reading'),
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
        redirect: (_, __) => '/dictation',
      ),
      GoRoute(
        path: '/dictation/practice',
        redirect: (_, state) async {
          final launch = state.extra;
          final owner = UserScope.instance.capture();
          if (launch is! CurrentDictationReviewLaunch ||
              !launch.belongsTo(owner) || !await launch.revalidate() ||
              !launch.belongsTo(owner)) {
            return '/dictation';
          }
          return null;
        },
        pageBuilder: (_, state) {
          final launch = state.extra;
          final exercise = launch is CurrentDictationReviewLaunch
              ? launch.preparedExercise : null;
          if (exercise == null || launch is! CurrentDictationReviewLaunch ||
              !launch.belongsTo(UserScope.instance.capture())) {
            return MaterialPage<void>(key: state.pageKey,
                child: const DictationLibraryScreen());
          }
          return _studyPage(state, ListeningDictationScreen(
              exercise: exercise, launchLease: launch.lease));
        },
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
      for (final path in [
        '/speaking/roulette',
        '/speaking/shadowing',
        '/speaking/shadowing/practice',
      ])
        GoRoute(path: path, redirect: (_, __) => '/speaking'),
      GoRoute(
        path: '/speaking/practice',
        redirect: (_, state) {
          final args = RouteArguments(state.extra);
          final requested = args.value<SpeakingTopic>('topic');
          final lease = args.value<UserLease>('launchLease');
          if (requested == null || lease?.isCurrent == false ||
              SpeakingForecastRepository.getTopicById(requested.id) == null) {
            return '/speaking';
          }
          return null;
        },
        pageBuilder: (_, state) {
          final args = RouteArguments(state.extra);
          final requested = args.value<SpeakingTopic>('topic')!;
          final canonical =
              SpeakingForecastRepository.getTopicById(requested.id);
          final lease = args.value<UserLease>('launchLease') ??
              UserScope.instance.capture();
          if (canonical == null || !lease.isCurrent) {
            return MaterialPage<void>(
                key: state.pageKey, child: const SpeakingHubScreen());
          }
          return MaterialPage<void>(
            key: state.pageKey,
            child: SpeakingPracticeScreen(
              topic: canonical,
              launchLease: lease,
              initialQuestionIndex: args.index('initialIndex'),
            ),
          );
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
        redirect: (_, state) {
          final args = RouteArguments(state.extra);
          final prompt = args.value<WritingPrompt>('prompt');
          return prompt == null || prompt.originalChart != null ||
                  args.value<UserLease>('launchLease')?.isCurrent == false
              ? '/writing' : null;
        },
        builder: (_, state) {
          final args = RouteArguments(state.extra);
          final id = args.value<WritingPrompt>('prompt')!.id;
          final lease = args.value<UserLease>('launchLease') ??
              UserScope.instance.capture();
          return _CloudLessonEntry<WritingPrompt>(
            lease: lease,
            title: 'Đề luyện viết',
            catalogRoute: '/writing/tests',
            load: () async {
              final prompts = await WritingCatalogRepository.instance.getPrompts();
              return prompts.where((prompt) =>
                  prompt.id == id && prompt.originalChart == null).singleOrNull;
            },
            open: (prompt) => WritingPracticeScreen(
              prompt: prompt, launchLease: lease),
          );
        },
      ),
      GoRoute(
        path: '/writing/translation',
        builder: (context, state) => const WritingTranslationHubScreen(),
      ),
      GoRoute(
        path: '/writing/translation/practice',
        redirect: (_, state) {
          final args = RouteArguments(state.extra);
          return args.value<WritingTranslationExercise>('exercise') == null ||
                  args.value<UserLease>('launchLease')?.isCurrent == false
              ? '/writing/translation' : null;
        },
        builder: (_, state) {
          final args = RouteArguments(state.extra);
          final requested = args.value<WritingTranslationExercise>('exercise')!;
          final lease = args.value<UserLease>('launchLease') ??
              UserScope.instance.capture();
          final repository = WritingTranslationRepository(useCloud: true);
          return _CloudLessonEntry<WritingTranslationExercise>(
            lease: lease,
            title: 'Luyện dịch câu',
            catalogRoute: '/writing/translation',
            load: () => repository.getExerciseById(requested.exerciseId),
            // Translation's valid screen has no dynamic phase of its own
            // (only an inactive phase for invalid/empty material). Mark the
            // route active here, after canonical content and owner validation.
            open: (exercise) => StudyTimeRoutePhase(
              active: lease.isCurrent && exercise.sentences.isNotEmpty,
              child: WritingTranslationPracticeScreen(
                exercise: exercise,
                repository: repository,
                launchLease: lease,
                initialSentenceIndex: args.index('initialIndex'),
              ),
            ),
          );
        },
      ),
    ];

/// A route payload is only an identifier. Re-read the canonical published
/// lesson before mounting a practice screen or granting active study time.
class _CloudLessonEntry<T> extends StatefulWidget {
  const _CloudLessonEntry({
    required this.lease,
    required this.title,
    required this.catalogRoute,
    required this.load,
    required this.open,
  });
  final UserLease lease;
  final String title, catalogRoute;
  final Future<T?> Function() load;
  final Widget Function(T value) open;

  @override
  State<_CloudLessonEntry<T>> createState() => _CloudLessonEntryState<T>();
}

class _CloudLessonEntryState<T> extends State<_CloudLessonEntry<T>> {
  late Future<T?> _lesson = _read();

  Future<T?> _read() => widget.lease.isCurrent
      ? Future<T?>.sync(widget.load).timeout(const Duration(seconds: 20))
      : Future<T?>.value(null);

  Widget _panel(LearningStateKind kind, {VoidCallback? retry}) => LearningPage(
    title: widget.title,
    showBackButton: true,
    children: [
      LearningStatePanel(kind: kind, onRetry: retry),
      OutlinedButton(
        onPressed: () => context.go(widget.catalogRoute),
        child: const Text('Mở danh sách học liệu'),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.lease.scope,
    builder: (context, _) {
      if (!widget.lease.isCurrent) {
        return _panel(LearningStateKind.sessionExpired);
      }
      return FutureBuilder<T?>(
        future: _lesson,
        builder: (context, snapshot) {
          if (!widget.lease.isCurrent) {
            return _panel(LearningStateKind.sessionExpired);
          }
          if (snapshot.connectionState != ConnectionState.done) {
            return _panel(LearningStateKind.loading);
          }
          final lesson = snapshot.data;
          if (snapshot.hasError || lesson == null) {
            return _panel(LearningStateKind.error,
                retry: () => setState(() => _lesson = _read()));
          }
          return widget.open(lesson);
        },
      );
    },
  );
}
