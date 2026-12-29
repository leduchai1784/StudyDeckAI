// Synthetic local HTTP fixtures only; exercises production routes and widgets.
import 'dart:async';
import 'dart:convert';
import 'catalog_fixture.dart' show publicCatalogContent;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/flashcard/screens/deck_detail_screen.dart';
import 'package:studydeck_ai/features/flashcard/screens/flashcard_review_screen.dart';
import 'package:studydeck_ai/features/grammar/data/grammar_lessons_repository.dart';
import 'package:studydeck_ai/features/home/screens/home_screen.dart';
import 'package:studydeck_ai/shared/widgets/learn_hub.dart';
import 'package:studydeck_ai/features/learning/screens/course_list_screen.dart';
import 'package:studydeck_ai/features/learning/screens/ielts_topic_screen.dart';
import 'package:studydeck_ai/features/learning/screens/learning_roadmap_screen.dart';
import 'package:studydeck_ai/features/placement_test/domain/entry_check.dart';
import 'package:studydeck_ai/features/placement_test/screens/entry_check_screen.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/services/entry_check_service.dart';
import 'package:studydeck_ai/services/entry_check_recommendation.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'material_roadmap_test.dart' show FixtureRepository;
import 'package:studydeck_ai/features/skills/reading/data/reading_sample_words.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/models/vocabulary_catalog.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/smart_review_queue.dart';
import 'package:studydeck_ai/services/catalog_study_resume.dart';
import 'package:studydeck_ai/services/survey_service.dart';
import 'package:studydeck_ai/features/learning/topic_flashcard_entry.dart';
import 'package:studydeck_ai/services/ielts_starter_resolver.dart';
import 'package:studydeck_ai/services/vocabulary_practice_score_repository.dart';
import 'package:studydeck_ai/services/vocabulary_review_recommendation.dart';
import 'package:studydeck_ai/services/hybrid_review_ranker.dart';

Map<String, dynamic> word(int id, String title, String level, {String? deck}) =>
    {
      'id': id,
      'title': title,
      'viword': 'Nghĩa $title',
      'description': 'Definition $title',
      'part_of_speech': 'noun',
      'videscription': 'Giải nghĩa $title',
      'transcription': '/test/',
      'example': 'Example $title',
      'level': level,
      if (deck != null) 'custom_deck_id': deck,
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var offline = false;
  var bindOpen = false;
  var bindLegacy = false;
  var bindExpanded = false;
  final expansionReviews = <String, String>{};
  String? legacyReview;
  String? openReview;
  Completer<void>? reviewGate;
  var openReviewLesson = 'ielts_open-0';
  final openPageOffsets = <int>[];
  var topicDetailReads = 0;
  var reviewOffline = false;
  var testCase = 0;
  var owner = 'navigation-owner';
  final calls = <String>[];
  final topics = <String, List<Map<String, dynamic>>>{
    'cefr': [
      for (final level in ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'])
        {
          'id': level,
          'title': 'Từ vựng $level',
          'subtitle': level,
          'words': [
            for (var i = 0; i < 3; i++)
              word(
                  1000 +
                      ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'].indexOf(level) * 10 +
                      i,
                  '$level word $i',
                  level),
          ],
        }
    ],
    'ielts_legacy': [
      {
        'id': 'IELTS_TEST', 'title': 'Legacy topic', 'subtitle': 'Test legacy',
        // Deliberately lacks optional legacy fields, as the real legacy catalog does.
        'words': [
          {
            'id': 800001,
            'title': 'legacy',
            'viword': 'Nghĩa',
            'level': 'IELTS',
            'custom_deck_id': 'IELTS_TEST'
          }
        ]
      }
    ],
    'ielts_open': [
      {
        'id': 'IELTS_OPEN_TEST',
        'title': 'Open topic',
        'subtitle': 'Test open',
        'words': [
          for (var i = 0; i < 3; i++)
            {
              ...word(1081683338143 + i, 'Open word $i', 'IELTS',
                  deck: 'IELTS_OPEN_TEST'),
              'source_id': 'word_atlas_cc_by_4',
              'review_status': 'pending',
            }
        ]
      }
    ],
    'grammar': [
      {
        'id': 'grm_test',
        'slug': 'test',
        'title': 'Grammar test',
        'titleEn': 'Grammar test',
        'titleVi': 'Ngữ pháp thử nghiệm',
        'category': 'reference',
        'partNumber': 1,
        'questionCount': 1,
        'theorySections': [],
        'questions': [],
        'subtopics': [
          {
            'id': 'test-sub',
            'title': 'Test subtopic',
            'orderIndex': 0,
            'theoryContent': ['Test theory'],
            'theoryTables': [],
            'questions': [
              {
                'id': 'q',
                'questionText': 'Test question',
                'options': ['a', 'b'],
                'correctIndex': 0,
                'explanation': 'Test explanation'
              }
            ]
          }
        ]
      }
    ],
  };

  setUpAll(() async {
    // Synthetic preview inventory matches the existing production namespaces;
    // these counts are test fixtures, never claims about the real catalog.
    // This fixture models a published CEFR deck without pending additions.
    // expanded_cefr_preview_test separately checks the pending-source lock.
    topics['expanded_cefr'] = [];
    // Distinct server namespace: fixture IDs intentionally differ from Open.
    topics['expanded_topic'] = [
      {
        'id': 'EXPANDED_TOPIC_TEST',
        'title': 'Open topic',
        'words': [
          for (var i = 0; i < 2; i++)
            {...word(881000 + i, 'Expanded word $i', 'IELTS',
                deck: 'EXPANDED_TOPIC_TEST'), 'review_status': 'pending'},
        ],
      },
    ];
    SharedPreferences.setMockInitialValues({});
    // Match app startup: initialize the shared draft future outside widget fake time.
    await SurveyService().loadSurveyData();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
    await Supabase.initialize(
        url: 'https://catalog.invalid',
        publishableKey: 'test-public',
        authOptions: const FlutterAuthClientOptions(
            autoRefreshToken: false, detectSessionInUri: false),
        httpClient: MockClient((request) async {
          expect(
              request.method == 'GET' ||
                  request.url.path == '/auth/v1/logout' ||
                  request.url.path.endsWith('/rpc/get_catalog_lessons'),
              isTrue);
          calls.add(request.url.path);
          Object result = [];
          if (offline) {
            return http.Response(
                '{"message":"Simulated unavailable Cloud transport"}', 400,
                request: request,
                headers: {'content-type': 'application/json'});
          }
          if (request.url.path.endsWith('/vocabulary')) {
            final lesson = request.url.queryParameters['lesson_id']!;
            if (lesson.startsWith('eq.expanded_')) {
              expect(request.url.queryParameters['select'], 'id,review_status');
              final prefix = lesson.substring(3);
              final review = Map<String, String>.of(expansionReviews);
              await reviewGate?.future;
              result = [
                for (final entry in review.entries)
                  if (entry.key.startsWith('$prefix-'))
                    {'id': entry.key, 'review_status': entry.value},
              ];
              return http.Response(jsonEncode(result), 200,
                  request: request,
                  headers: {'content-type': 'application/json; charset=utf-8'});
            }
            final legacy = lesson == 'eq.ielts_legacy-0';
            expect(request.url.queryParameters['lesson_id'],
                legacy ? 'eq.ielts_legacy-0' : 'eq.$openReviewLesson');
            expect(request.url.queryParameters['select'], 'id,review_status');
            // Capture the server response at request time. A held, approved
            // response may arrive after the subsequent Retry has been rejected.
            final review = legacy ? legacyReview : openReview;
            final failReview = reviewOffline;
            await reviewGate?.future;
            if (failReview) {
              return http.Response('{"message":"offline"}', 400, request: request);
            }
            result = [
              if (legacy && review != null)
                {'id': 'legacy-binding', 'review_status': review},
              if (!legacy && review != null)
                for (var i = 0; i < 3; i++)
                  {'id': 'bound-$i', 'review_status': review},
            ];
          } else if (request.url.path == '/auth/v1/user') {
            result = {
              'id': owner,
              'aud': 'authenticated',
              'role': 'authenticated',
              'email': 'navigation@example.test',
              'created_at': '2026-01-01T00:00:00Z',
              'app_metadata': {},
              'user_metadata': {'full_name': 'Test learner'}
            };
          } else if (request.url.path.endsWith('/courses')) {
            final ns = request.url.queryParameters['topic']!.split('.').last;
            result = [
              {
                'id': ns,
                'description': jsonEncode({
                  'format': 'studydeck.catalog.release.v1',
                  'state':
                      ns.startsWith('expanded_') ? 'pending_review' : 'ready',
                  'lesson_count': topics[ns]!.length
                })
              }
            ];
          } else if (request.url.path.endsWith('/rpc/get_catalog_lessons') ||
              request.url.path.endsWith('/lessons')) {
            final isGet = request.method == 'GET';
            final params = isGet
                ? request.url.queryParameters
                : jsonDecode(request.body) as Map<String, dynamic>;
            final ns = isGet
                ? (params['course_id'] as String).replaceFirst('eq.', '')
                : params['p_course_id'] as String;
            final rows = topics[ns]!;
            var offset = isGet
                ? int.parse(params['offset'] as String? ?? '0')
                : params['p_offset'] as int;
            var limit = isGet
                ? int.parse(params['limit'] as String)
                : params['p_limit'] as int;
            if (isGet &&
                ns == 'ielts_open' &&
                params['select'] == 'id,title,order_index') {
              openPageOffsets.add(offset);
            }
            if (isGet && params['id'] != null) {
              topicDetailReads++;
              offset = int.parse((params['id'] as String).split('-').last);
              limit = 1;
            }
            result = [
              for (var i = offset; i < rows.length && i < offset + limit; i++)
                {
                  'id': '$ns-$i',
                  'course_id': ns,
                  'title': rows[i]['title'],
                  'order_index': i,
                  'content': jsonEncode({
                    'format': 'studydeck.catalog.lesson.v1',
                    'kind':
                        ns == 'grammar' ? 'grammar_lesson' : 'vocabulary_topic',
                    'external_id': rows[i]['id'],
                    if (bindLegacy && ns == 'ielts_legacy')
                      'vocabulary_bindings': [
                        {'original_id': 800001, 'vocabulary_id': 'legacy-binding'}
                      ],
                    if (bindOpen && ns == 'ielts_open')
                      'vocabulary_bindings': [
                        for (var n = 0; n < 3; n++)
                          {'original_id': 1081683338143 + n, 'vocabulary_id': 'bound-$n'}
                      ],
                    if (bindExpanded && ns.startsWith('expanded_'))
                      'vocabulary_bindings': [
                        for (final row in rows[i]['words'] as List)
                          {'original_id': row['id'],
                            'vocabulary_id': '$ns-$i-${row['id']}'},
                      ],
                    'payload': publicCatalogContent(rows[i])
                  }),
                }
            ];
          }
          return http.Response(jsonEncode(result), 200,
              request: request,
              headers: {'content-type': 'application/json; charset=utf-8'});
        }));
  });
  tearDownAll(() => Supabase.instance.dispose());
  setUp(() async {
    offline = false;
    calls.clear();
    bindLegacy = bindOpen = reviewOffline = bindExpanded = false;
    expansionReviews.clear();
    legacyReview = null;
    openReview = null;
    reviewGate = null;
    openReviewLesson = 'ielts_open-0';
    openPageOffsets.clear();
    topicDetailReads = 0;
    SharedPreferences.setMockInitialValues({});
    // Resolve the shared preferences future in the real zone, before widgets
    // and the SDK can access it from different test clocks.
    await SharedPreferences.getInstance();
    owner = 'navigation-owner-${++testCase}';
    // No expiry timer in this local fixture; production auth is unchanged.
    final payload = base64Url.encode(utf8.encode(jsonEncode({'sub': owner})));
    await Supabase.instance.client.auth.setInitialSession(jsonEncode({
      'access_token': 'e30.$payload.test',
      'refresh_token': 'test-refresh',
      'token_type': 'bearer',
      'expires_in': 3600,
      'user': {
        'id': owner,
        'aud': 'authenticated',
        'role': 'authenticated',
        'email': 'navigation@example.test',
        'created_at': '2026-01-01T00:00:00Z',
        'app_metadata': {},
        'user_metadata': {'full_name': 'Test learner'}
      },
    }));
    UserScope.instance.attach(Supabase.instance.client);
    GrammarLessonsRepository.instance.clearCache();
    CloudLearningCatalog.instance.clearCache();
  });
  tearDown(() async {
    offline = false;
    await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
  });

  Future<void> settle(WidgetTester tester) async {
    // SDK JSON decoding and Home's sequential reads also use the real event loop.
    for (var attempt = 0; attempt < 80; attempt++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 100));
      if (attempt >= 8 &&
          find.byType(CircularProgressIndicator).evaluate().isEmpty &&
          !tester.binding.hasScheduledFrame) {
        break;
      }
    }
    // Never spin for Flutter's default ten-minute timeout on a stranded load.
    expect(find.byType(CircularProgressIndicator), findsNothing,
        reason: 'The route must stop loading with the mocked transport.');
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 3),
    );
  }

  Future<GoRouter> open(WidgetTester tester, String path) async {
    tester.view.resetPhysicalSize();
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(initialLocation: path, routes: userRoutes);
    addTearDown(router.dispose);
    await tester.pumpWidget(
        MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router));
    await settle(tester);
    return router;
  }

  for (final legacy in ['/flashcards', '/learning?tab=cefr']) {
    testWidgets(
        '$legacy redirects to the sole CEFR list; practice Back returns there',
        (tester) async {
      await FlashcardProgressService().saveDeckProgress(UserDeckProgress(
          deckId: 'A1',
          totalCards: 3,
          completedCards: 3,
          progress: 100,
          status: DeckStatus.completed));
      final router = await open(tester, legacy);
      expect(router.routeInformationProvider.value.uri.path,
          '/learning/vocabulary');
      for (final level in ['A1', 'A2', 'B1', 'B2', 'C1', 'C2']) {
        expect(find.text(level), findsOneWidget);
      }
      expect(find.byType(SegmentedButton<int>), findsNothing);
      await tester.tap(find.text('A1'));
      await settle(tester);
      final practice = tester.widget<FlashcardReviewScreen>(
        find.byType(FlashcardReviewScreen),
      );
      expect(practice.level, 'A1');
      expect(practice.cefrPractice, isTrue);
      expect(practice.customWords!.map((word) => word.id), [1000, 1001, 1002]);
      final progress =
          (await FlashcardProgressService().getDeckProgress('A1'))!;
      expect(progress.isCompleted, isTrue);
      expect(progress.completedCards, 3);
      expect(find.byType(DeckDetailScreen), findsNothing);
      expect(find.byType(IeltsTopicScreen), findsNothing);
      await tester.tap(find.byTooltip('Quay lại'));
      await settle(tester);
      expect(router.routeInformationProvider.value.uri.path,
          '/learning/vocabulary');
      expect(find.text('A1'), findsOneWidget);
    });
  }

  testWidgets(
      'IELTS is dedicated without source action; topic Back preserves list',
      (tester) async {
    final router = await open(tester, '/learning?tab=ielts');
    expect(router.routeInformationProvider.value.uri.path, '/learning/ielts');
    expect(find.byType(SegmentedButton<int>), findsNothing);
    expect(find.textContaining('Word Atlas contributors'), findsNothing);
    expect(find.text('IELTS hiện có'), findsNothing);
    expect(find.textContaining('duyệt'), findsNothing);
    expect(find.text('Nguồn & giấy phép'), findsNothing);
    final progressService = FlashcardProgressService();
    final before = await progressService.getDeckProgress('IELTS_OPEN_TEST');
    await tester.tap(find.text('Open topic'));
    await settle(tester);
    expect(router.routerDelegate.currentConfiguration.last.matchedLocation, '/ielts-topic');
    expect(find.text('Chủ đề chưa mở luyện tập.'), findsOneWidget);
    expect(find.text('Open word 0 · noun'), findsNothing);
    expect(find.byType(IeltsTopicScreen), findsNothing);
    expect(find.byType(FlashcardReviewScreen), findsNothing);
    expect((await progressService.getDeckProgress('IELTS_OPEN_TEST'))?.toJson(),
        before?.toJson());
    expect(find.text('Nguồn & giấy phép'), findsNothing);
    expect(find.text('Bắt đầu học'), findsNothing);
    expect(find.textContaining('Chế độ học sẽ mở'), findsNothing);
    expect(find.textContaining('duyệt'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Quay lại'));
    await settle(tester);
    expect(router.routeInformationProvider.value.uri.path, '/learning/ielts');
    expect(find.text('Open topic'), findsOneWidget);
  });

  for (final legacy in ['/grammar', '/learning?tab=grammar']) {
    testWidgets('$legacy opens grammar directly without sibling tabs',
        (tester) async {
      final router = await open(tester, legacy);
      expect(
          router.routeInformationProvider.value.uri.path, '/learning/grammar');
      expect(find.byType(CourseListScreen), findsOneWidget);
      expect(find.byType(SegmentedButton<int>), findsNothing);
      expect(find.text('Lộ trình của bạn'), findsNothing);
    });
  }

  for (final id in ['A2', 'IELTS_OPEN_TEST']) {
    testWidgets(
        'Home continues $id at exact saved index without a catalog detour',
        (tester) async {
      final service = FlashcardProgressService();
      await service.saveDeckProgress(UserDeckProgress(
          deckId: id,
          totalCards: 3,
          status: DeckStatus.inProgress,
          lastStudiedIndex: 1,
          lastStudiedAt: DateTime.now()));
      await service.toggleFavoriteWordId(1081683338144);
      final before = (await service.getDeckProgress(id))!;
      final router = await open(tester, '/');
      expect(find.text('Bộ $id'), findsOneWidget);
      final start = find.text('Học tiếp');
      await tester.ensureVisible(start);
      await tester.tap(start);
      await settle(tester);
      expect(find.byType(FlashcardReviewScreen), findsOneWidget);
      final screen = tester
          .widget<FlashcardReviewScreen>(find.byType(FlashcardReviewScreen));
      expect(screen.level, id);
      expect(screen.startIndex, 1);
      if (id == 'IELTS_OPEN_TEST') {
        // Regression: the original Home no-customWords route opened this
        // pending raw catalog payload. It must now keep the old checkpoint
        // unchanged until the current server-owned binding allows the topic.
        expect(find.text('Không thể tải bộ thẻ'), findsOneWidget);
        expect(find.text('Open word 1'), findsNothing);
        expect((await service.getDeckProgress(id))!.toJson(), before.toJson());
        bindOpen = true;
        openReview = 'approved';
        await tester.tap(find.text('Thử lại'));
        await settle(tester);
      }
      expect(find.text('Đang xem 2/3'), findsOneWidget);
      expect(
          find.text(id == 'A2' ? 'A2 word 1' : 'Open word 1'), findsOneWidget);
      final after = (await service.getDeckProgress(id))!;
      expect(after.lastStudiedIndex, before.lastStudiedIndex);
      expect(after.lastViewedWordId, id == 'A2' ? 1011 : 1081683338144);
      expect(after.completedCards, before.completedCards);
      expect(after.progress, before.progress);
      expect(after.status, before.status);
      expect(await service.getFavoriteWordIds(), contains(1081683338144));
      router.pop();
      await settle(tester);
      expect(router.routeInformationProvider.value.uri.path, '/');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Home resumes published vocabulary without local lesson CTAs at $width',
        (tester) async {
      await FlashcardProgressService().saveDeckProgress(UserDeckProgress(
        deckId: 'A2',
        totalCards: 3,
        status: DeckStatus.inProgress,
        lastStudiedIndex: 1,
        lastStudiedAt: DateTime.now(),
      ));
      final router = await open(tester, '/');
      tester.view.physicalSize = Size(width, 844);
      await tester.pumpAndSettle();
      expect(find.text('Thử thách hôm nay'), findsNothing);
      expect(find.text('Luyện tình huống'), findsNothing);
      final primary = find.widgetWithText(HubAction, 'Học tiếp');
      await tester.ensureVisible(primary);
      await tester.tap(primary);
      await settle(tester);
      expect(find.byType(FlashcardReviewScreen), findsOneWidget);
      expect(find.textContaining('A2 word'), findsWidgets);
      router.pop();
      await settle(tester);
      expect(find.byType(HomeFoundation), findsOneWidget);
      expect(router.canPop(), isFalse);
      expect(find.text('Thử thách hôm nay'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }

  // Older builds could retain a progress/stats namespace named SM2_REVIEW.
  // That is a virtual queue, never a resumable learner deck or a canonical
  // source of due evidence. Read it without modifying or deleting the record.
  for (final scenario in ['none', 'due', 'resume']) {
    testWidgets('Home excludes virtual review records with $scenario evidence',
        (tester) async {
      final service = FlashcardProgressService();
      final now = DateTime.now();
      await service.saveDeckProgress(UserDeckProgress(
        deckId: 'SM2_REVIEW',
        totalCards: 2,
        completedCards: 1,
        status: DeckStatus.inProgress,
        lastStudiedIndex: 1,
        lastStudiedAt: now,
      ));
      await service.saveCardStats('SM2_REVIEW', {
        1012: CardLearningStat(
          wordId: 1012,
          deckId: 'SM2_REVIEW',
          incorrectCount: 1,
        ),
      });
      if (scenario == 'due') {
        await service.saveCardStats('A2', {
          1011: CardLearningStat(
            wordId: 1011,
            deckId: 'A2',
            incorrectCount: 1,
          ),
        });
      } else if (scenario == 'resume') {
        await service.saveDeckProgress(UserDeckProgress(
          deckId: 'A2',
          totalCards: 3,
          status: DeckStatus.inProgress,
          lastStudiedIndex: 1,
          lastStudiedAt: now.subtract(const Duration(minutes: 5)),
        ));
      }
      final storage = UserScopedStorage();
      Future<List<String?>> virtualBytes() => storage.run(() async {
            final prefs = await storage.open();
            return [
              prefs.getString('studydeck_deck_progress_v1_SM2_REVIEW'),
              prefs.getString('studydeck_card_stats_v1_SM2_REVIEW'),
            ];
          });
      final before = await virtualBytes();
      expect(before.every((value) => value?.isNotEmpty == true), isTrue);
      final router = await open(tester, '/');
      final home = tester.widget<HomeFoundation>(find.byType(HomeFoundation));
      expect(home.data.continuingDeck,
          scenario == 'resume' ? 'A2' : isNull);
      expect(home.data.dueCount, scenario == 'due' ? 1 : 0);
      expect(find.textContaining('Bộ SM2_REVIEW'), findsNothing);
      expect(await virtualBytes(), before);

      if (scenario == 'none') {
        expect(find.text('Học tiếp'), findsNothing);
        expect(find.text('Ôn ngay'), findsNothing);
      } else {
        final start = find.text(scenario == 'due' ? 'Ôn ngay' : 'Học tiếp');
        await tester.ensureVisible(start);
        await tester.tap(start);
        await settle(tester);
        final screen = tester.widget<FlashcardReviewScreen>(
            find.byType(FlashcardReviewScreen));
        expect(screen.level, scenario == 'due' ? 'SM2_REVIEW' : 'A2');
        expect(screen.mode, scenario == 'due' ? 'smart_review' : 'study');
        expect(find.text('A2 word 1'), findsOneWidget);
        if (scenario == 'due') {
          expect(find.text('Đang xem 1/1'), findsOneWidget);
          expect(find.text('A2 word 2'), findsNothing);
        } else {
          expect(screen.startIndex, 1);
          expect(find.text('Đang xem 2/3'), findsOneWidget);
        }
        router.pop();
        await settle(tester);
      }
      expect(await virtualBytes(), before);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }

  // A stale Home snapshot must never be interpreted in a different account,
  // including returning to the same owner with a new auth generation.
  Future<void> switchHomeOwner(WidgetTester tester, String nextOwner) async {
    await tester.runAsync(() async {
      await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
      owner = nextOwner;
      final payload = base64Url.encode(utf8.encode(jsonEncode({'sub': owner})));
      await Supabase.instance.client.auth.setInitialSession(jsonEncode({
        'access_token': 'e30.$payload.test',
        'refresh_token': 'test-refresh',
        'token_type': 'bearer',
        'expires_in': 3600,
        'user': {
          'id': owner,
          'aud': 'authenticated',
          'role': 'authenticated',
          'email': 'navigation@example.test',
          'created_at': '2026-01-01T00:00:00Z',
          'app_metadata': {},
          'user_metadata': {'full_name': 'Test learner'}
        },
      }));
    });
    expect(UserScope.instance.owner, nextOwner);
  }

  for (final width in [320.0, 390.0]) {
    testWidgets(
        'Flashcard state rejects expired source before initialization at $width',
        (tester) async {
      final source = UserScope.instance.capture();
      final a = owner;
      final prefs = await SharedPreferences.getInstance();
      final aKey = UserScopedStorage().namespace!;
      final beforeA = prefs.getString(aKey);
      await switchHomeOwner(tester, 'pre-mount-$testCase');
      final bKey = UserScopedStorage().namespace!;
      final beforeB = prefs.getString(bKey);
      expect(source.isCurrent, isFalse);
      calls.clear();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        home: FlashcardReviewScreen(
          level: 'A2',
          levelTitle: 'Private stale label',
          startIndex: 1,
          sourceLease: source,
        ),
      ));
      await settle(tester);
      expect(find.text('Không thể tải bộ thẻ'), findsOneWidget);
      expect(find.text('Private stale label'), findsNothing);
      expect(find.text('A2 word 1'), findsNothing);
      expect(calls, isEmpty);
      expect(prefs.getString(aKey), beforeA);
      expect(prefs.getString(bKey), beforeB);
      expect(await FlashcardProgressService().getDeckProgress('A2'), isNull);
      expect(tester.takeException(), isNull);
      await switchHomeOwner(tester, a);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(prefs.getString(aKey), beforeA);
    });

    for (final due in [false, true]) {
      for (final returnToA in [false, true]) {
        testWidgets(
            'Home ${due ? 'due' : 'resume'} rejects stale launch before '
            'mount at $width, returnToA=$returnToA', (tester) async {
          await tester.runAsync(() async {
            final font = FontLoader('BeVietnamPro');
            for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
              font.addFont(rootBundle.load(
                  'assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
            }
            await font.load();
          });
          final a = owner;
          final b = 'home-switch-$testCase';
          final aLease = UserScope.instance.capture();
          final service = FlashcardProgressService();
          if (due) {
            await service.saveDeckProgress(UserDeckProgress(
                deckId: 'A2',
                totalCards: 3,
                completedCards: 3,
                progress: 100,
                status: DeckStatus.completed));
            await service.updateCardAnswerGlobal(1011, false,
                targetDeckId: 'A2');
          } else {
            await service.saveDeckProgress(UserDeckProgress(
                deckId: 'A2',
                totalCards: 3,
                status: DeckStatus.inProgress,
                lastStudiedIndex: 1,
                lastStudiedAt: DateTime.now()));
          }
          final prefs = await SharedPreferences.getInstance();
          final aKey = UserScopedStorage().namespace!;
          final router = await open(tester, '/');
          tester.view.physicalSize = Size(width, 844);
          await tester.pump();
          final start = find.text(due ? 'Ôn ngay' : 'Học tiếp');
          await tester.ensureVisible(start);
          final beforeA = prefs.getString(aKey);
          await tester.tap(start); // Push is queued; do not pump the page yet.
          await switchHomeOwner(tester, b);
          final bService = FlashcardProgressService();
          if (due) {
            // B has a different real due card; the old A action must not
            // silently open B's list after the scope changes.
            await bService.updateCardAnswerGlobal(1001, false,
                targetDeckId: 'A1');
          }
          final bKey = UserScopedStorage().namespace!;
          final beforeB = prefs.getString(bKey);
          expect(await bService.getDeckProgress('A2'), isNull);
          if (returnToA) await switchHomeOwner(tester, a);
          expect(aLease.isCurrent, isFalse);
          calls.clear();

          await settle(tester);
          // Check the bytes first: the regression in the old Home resume
          // was a real write of A's index into B's checkpoint.
          expect(prefs.getString(aKey), beforeA);
          expect(prefs.getString(bKey), beforeB);
          expect(find.text('Không thể tải bộ thẻ'), findsOneWidget);
          expect(find.text('A2 word 1'), findsNothing);
          expect(find.text('A1 word 1'), findsNothing);
          expect(find.text('Thử lại'), findsNothing);
          expect(find.byType(FlashcardReviewScreen), findsNothing);
          expect(tester.takeException(), isNull);
          expect(router.canPop(), isTrue);
          router.pop();
          // The fixture router deliberately lacks the app's root account
          // rekey. Let navigation finish, not the stale Home loading state.
          await tester.pump(const Duration(milliseconds: 400));
          expect(router.routeInformationProvider.value.uri.path, '/');

          // Actual app rekeys its router on every auth generation. Re-create
          // a fresh router here to prove legitimate new launches still work.
          if (!returnToA) await switchHomeOwner(tester, a);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
          await open(tester, '/');
          tester.view.physicalSize = Size(width, 844);
          await tester.pump();
          await tester.ensureVisible(find.text(due ? 'Ôn ngay' : 'Học tiếp'));
          await tester.tap(find.text(due ? 'Ôn ngay' : 'Học tiếp'));
          await settle(tester);
          expect(find.byType(FlashcardReviewScreen), findsOneWidget);
          expect(find.text('A2 word 1'), findsOneWidget);
          expect(find.text(due ? 'Đang xem 1/1' : 'Đang xem 2/3'),
              findsOneWidget);
          expect(prefs.getString(bKey), beforeB);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  // Both topic paths resolve owner-approved card payloads before routing;
  // changing auth after the push must invalidate that exact payload.
  for (final width in [320.0, 390.0]) {
    for (final ielts in [false, true]) {
      for (final returnToA in [false, true]) {
        testWidgets(
            '${ielts ? 'IELTS' : 'CEFR'} topic launch blocks previous owner '
            'at $width, returnToA=$returnToA', (tester) async {
          await tester.runAsync(() async {
            final font = FontLoader('BeVietnamPro');
            for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
              font.addFont(rootBundle.load(
                  'assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
            }
            await font.load();
          });
          final a = owner;
          final b = 'catalog-switch-$testCase';
          final aLease = UserScope.instance.capture();
          final prefs = await SharedPreferences.getInstance();
          final aKey = UserScopedStorage().namespace!;
          const ieltsId = 'IELTS_OPEN_TEST';
          final id = ielts ? ieltsId : 'A2';
          bindOpen = true;
          openReview = 'approved';
          final ns = ielts ? 'ielts_open' : 'cefr';
          final order = ielts ? 0 : 1;
          final summary = VocabularyTopicSummary(
            collection: ielts
                ? VocabularyCollection.ieltsOpen
                : VocabularyCollection.cefr,
            courseId: ns,
            lessonId: '$ns-$order',
            title: topics[ns]![order]['title'] as String,
            orderIndex: order,
            cefrLevel: ielts ? null : 'A2',
            releaseDescription: jsonEncode({
              'format': 'studydeck.catalog.release.v1',
              'state': 'ready',
              'lesson_count': topics[ns]!.length,
            }),
          );
          // Isolate the producer and destination in a neutral parent.
          // The real list normally remains mounted and legitimately reloads
          // its current-owner catalog on auth change. That unrelated traffic
          // must not obscure the strict no-network check of this stale launch.
          Future<GoRouter> openTopicRouter() async {
            tester.view.devicePixelRatio = 1;
            tester.view.physicalSize = Size(width, 844);
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            final router = GoRouter(initialLocation: '/fixture', routes: [
              GoRoute(
                path: '/fixture',
                builder: (_, __) => const Scaffold(body: Text('Fixture')),
              ),
              ...userRoutes.whereType<GoRoute>().where((route) =>
                  route.path == '/ielts-topic' ||
                  route.path == '/flashcard-review'),
            ]);
            addTearDown(router.dispose);
            await tester.pumpWidget(MaterialApp.router(
                theme: AppTheme.lightTheme, routerConfig: router));
            await settle(tester);
            return router;
          }

          final router = await openTopicRouter();
          // Use the actual typed loader route, not the duplicate pending
          // topic in the expanded catalog namespace.
          unawaited(router.push<void>('/ielts-topic', extra: summary));
          // Both approved topic kinds directly replace into deck practice.
          // Wait until the pending push/replacement is matched, without
          // painting the destination's first frame under the previous owner.
          String currentPath() =>
              router.routerDelegate.currentConfiguration.last.matchedLocation;
          for (var i = 0; i < 160 && currentPath() != '/flashcard-review'; i++) {
            await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 25)));
            if (currentPath() == '/flashcard-review') break;
            await tester.pump(const Duration(milliseconds: 25));
          }
          expect(currentPath(), '/flashcard-review');
          expect(find.byType(FlashcardReviewScreen), findsNothing);
          final beforeA = prefs.getString(aKey);
          expect(await FlashcardProgressService().getDeckProgress(id), isNotNull);
          await switchHomeOwner(tester, b);
          // Current server approval is rejected for B. A's previous approved
          // payload must not be accepted by a new account's session.
          openReview = 'rejected';
          final bKey = UserScopedStorage().namespace!;
          final beforeB = prefs.getString(bKey);
          expect(await FlashcardProgressService().getDeckProgress(id), isNull);
          if (returnToA) await switchHomeOwner(tester, a);
          expect(aLease.isCurrent, isFalse);
          calls.clear();
          await settle(tester);
          expect(prefs.getString(aKey), beforeA);
          expect(prefs.getString(bKey), beforeB);
          expect(find.text('Không thể tải bộ thẻ'), findsOneWidget);
          expect(find.text(ielts ? 'Open word 0' : 'A2 word 0'), findsNothing);
          expect(find.text('Thử lại'), findsNothing);
          expect(find.byType(FlashcardReviewScreen), findsNothing);
          expect(calls, isEmpty);
          expect(tester.takeException(), isNull);

          // Rebuild the app's account-keyed router to exercise current B
          // rejection rather than reusing an old topic or cached approval.
          if (returnToA) await switchHomeOwner(tester, b);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
          if (ielts) {
            final denied = await openTopicRouter();
            unawaited(denied.push<void>('/ielts-topic', extra: summary));
            await settle(tester);
            expect(find.byType(IeltsTopicScreen), findsNothing);
            expect(find.text('Chủ đề chưa mở luyện tập.'), findsOneWidget);
            expect(find.text('Học bộ thẻ'), findsNothing);
            expect(find.byType(FlashcardReviewScreen), findsNothing);
            expect(await FlashcardProgressService().getDeckProgress(id), isNull);
            expect(prefs.getString(bKey), beforeB);
            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pump();
          }
          await switchHomeOwner(tester, a);
          openReview = 'approved';
          final fresh = await openTopicRouter();
          unawaited(fresh.push<void>('/ielts-topic', extra: summary));
          await settle(tester);
          expect(find.byType(FlashcardReviewScreen), findsOneWidget);
          expect(find.text('Học bộ thẻ'), findsNothing);
          expect(find.byType(IeltsTopicScreen), findsNothing);
          if (ielts) {
            final screen = tester.widget<FlashcardReviewScreen>(
                find.byType(FlashcardReviewScreen));
            expect(screen.ieltsPractice, isTrue);
          }
          expect(find.text(ielts ? 'Open word 0' : 'A2 word 0'), findsOneWidget);
          expect(prefs.getString(bKey), beforeB);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets(
      'Home due entry opens the existing SM2 review and only the due card',
      (tester) async {
    bindOpen = true;
    openReview = 'approved';
    await FlashcardProgressService().saveDeckProgress(UserDeckProgress(
        deckId: 'IELTS_OPEN_TEST',
        totalCards: 3,
        completedCards: 3,
        progress: 100,
        status: DeckStatus.completed));
    await FlashcardProgressService().updateCardAnswerGlobal(
        1081683338144, false,
        targetDeckId: 'IELTS_OPEN_TEST');
    await open(tester, '/');
    expect(find.text('Kiểm tra thẻ đến hạn'), findsOneWidget);
    expect(
        find.text(
            '1 thẻ đến hạn đã lưu. Ứng dụng kiểm tra thẻ nào có thể ôn khi bạn mở.'),
        findsOneWidget);
    final start = find.text('Ôn ngay');
    await tester.ensureVisible(start);
    await tester.tap(start);
    await settle(tester);
    expect(find.byType(FlashcardReviewScreen), findsOneWidget);
    final screen = tester
        .widget<FlashcardReviewScreen>(find.byType(FlashcardReviewScreen));
    expect(screen.level, 'SM2_REVIEW');
    expect(screen.mode, 'smart_review');
    expect(find.text('Đang xem 1/1'), findsOneWidget);
    expect(find.text('Open word 1'), findsOneWidget);
  });

  test('normal CEFR resume retains proven base and locks combined expansion', () async {
    final service = FlashcardProgressService();
    final lease = UserScope.instance.capture();
    topics['expanded_cefr'] = [
      {
        'id': 'CEFR_A1',
        'title': 'CEFR A1',
        'words': [
          {
            ...word(7777, 'Pending expansion', 'A1'),
            'review_status': 'pending',
          }
        ],
      },
    ];
    addTearDown(() {
      topics['expanded_cefr'] = [];
    });
    await service.saveDeckCheckpoint('A1',
        wordIds: const [1000, 1001, 1002], index: 1);
    final original = (await service.getDeckProgress('A1'))!.toJson();
    final base = await resolveCatalogStudyDeck('A1', service, lease);
    expect(base.map((word) => word.id), [1000, 1001, 1002]);
    expect((await service.getDeckProgress('A1'))!.toJson(), original);

    // A prior combined route cannot drop the locked source and resume base.
    await service.saveDeckCheckpoint('A1',
        wordIds: const [1000, 1001, 1002, 7777],
        index: 3, catalogCollection: 'cefr');
    final combined = (await service.getDeckProgress('A1'))!.toJson();
    await expectLater(resolveCatalogStudyDeck('A1', service, lease),
        throwsFormatException);
    expect((await service.getDeckProgress('A1'))!.toJson(), combined);

    // If a historical combined opening lacks its reference, its saved
    // membership still cannot be treated as the smaller base deck.
    await service.saveDeckProgress(UserDeckProgress(
        deckId: 'A1', totalCards: 4, contentWordIds: const [1000, 1001, 1002, 7777],
        lastViewedWordId: 7777, lastStudiedIndex: 3,
        status: DeckStatus.inProgress));
    final ambiguous = (await service.getDeckProgress('A1'))!.toJson();
    await expectLater(resolveCatalogStudyDeck('A1', service, lease),
        throwsFormatException);
    expect((await service.getDeckProgress('A1'))!.toJson(), ambiguous);
  });

  test('owner-approved pending IELTS source drives starter and exact Hybrid review',
      () async {
    final oldTopics = topics['expanded_topic']!;
    const id = 'VOCAB_TOPIC_EDUCATION';
    const title = 'Education & Learning';
    final ids = List.generate(20, (i) => 881100 + i);
    topics['expanded_topic'] = [{
      'id': id,
      'title': title,
      'review_status': 'pending',
      'words': [
        for (final wordId in ids) {
          ...word(wordId, 'Fixture word $wordId', 'IELTS', deck: id),
          'review_status': 'pending',
        },
      ],
    }];
    bindExpanded = true;
    for (final wordId in ids) {
      expansionReviews['expanded_topic-0-$wordId'] = 'approved';
    }
    try {
      final lease = UserScope.instance.capture();
      final starter = await IeltsStarterResolver().resolve();
      expect(starter?.id, id);
      final summary = starter!.extra as VocabularyTopicSummary;
      expect(summary.collection, VocabularyCollection.expandedTopic);
      final payload = await CloudLearningCatalog().vocabularyTopic(summary);
      expect(payload['review_status'], 'pending');
      expect(payload['catalog_owner_approved'], isTrue);
      expect(payload['catalog_preview'], isFalse);
      expect(isOwnerApprovedPendingExpandedTopic(payload, summary.collection),
          isTrue);
      expect(isOwnerApprovedPendingExpandedTopic(
          {...payload, 'review_status': 'rejected'}, summary.collection), isFalse);
      expect(isOwnerApprovedPendingExpandedTopic(
          {...payload, 'catalog_preview': true}, summary.collection), isFalse);
      expect(isOwnerApprovedPendingExpandedTopic(
          {...payload, 'catalog_owner_approved': false}, summary.collection), isFalse);
      expect(isOwnerApprovedPendingExpandedTopic(payload,
          VocabularyCollection.ieltsOpen), isFalse);

      // The same producer used by the live route writes membership/checkpoint
      // and yields a typed launch. No receipt content or permission is invented.
      final args = await prepareTopicFlashcardEntry(payload, lease: lease);
      final launch = args['reviewedVocabularyLaunch'] as ReviewedVocabularyLaunch;
      final binding = launch.sourceBinding!;
      expect(binding.wordIds, ids);
      final scores = VocabularyPracticeScoreRepository();
      await scores.record(VocabularyPracticeScore.firstRound(deckId: id,
          kind: VocabularyPracticeKind.ielts, correct: 18, total: 20,
          sourceBinding: binding, questionWordIds: ids));
      final service = FlashcardProgressService();
      final ieltsDecks = await service.getAllDeckProgress(strict: true);
      final resolver = VocabularyReviewRecommendation(decks: ieltsDecks);
      final ielts = await resolver.suggest({VocabularyPracticeKind.ielts});
      expect(ielts?.lesson.id, id);
      expect(ielts?.reason, contains('18/20'));
      expect(ielts?.reason, isNot(contains('chưa đối chiếu')));

      final cefrSummary = (await CloudLearningCatalog().combinedCefrPage())
          .items.singleWhere((row) => row.cefrLevel == 'A1');
      final cefrTopic = await CloudLearningCatalog().vocabularyTopic(cefrSummary);
      final cefrArgs = await prepareTopicFlashcardEntry(cefrTopic, lease: lease);
      final cefrLaunch = cefrArgs['reviewedVocabularyLaunch'] as ReviewedVocabularyLaunch;
      final cefrBinding = cefrLaunch.sourceBinding!;
      await scores.record(VocabularyPracticeScore.firstRound(deckId: 'A1',
          kind: VocabularyPracticeKind.cefr, correct: 1, total: 3,
          sourceBinding: cefrBinding, questionWordIds: cefrBinding.wordIds));
      final both = VocabularyReviewRecommendation(
          decks: await service.getAllDeckProgress(strict: true));
      final ranked = await both.suggest(VocabularyPracticeKind.values.toSet(),
          hybrid: HybridReviewPreferences(skills: {'cefr', 'ielts'}));
      expect(ranked?.lesson.id, 'A1');
      expect(ranked?.reason, startsWith('Hybrid theo dữ liệu học hiện có.'));
      expect(await ranked!.revalidateHybrid!(), isTrue);

      // An actual later perfect first round suppresses the weak CEFR receipt.
      // The other eligible source remains exact and retains its original score.
      await scores.record(VocabularyPracticeScore.firstRound(deckId: 'A1',
          kind: VocabularyPracticeKind.cefr, correct: 3, total: 3,
          sourceBinding: cefrBinding, questionWordIds: cefrBinding.wordIds));
      final after = await both.suggest(VocabularyPracticeKind.values.toSet(),
          hybrid: HybridReviewPreferences(skills: {'cefr', 'ielts'}));
      expect(after?.lesson.id, id);
      expect(after?.reason, contains('18/20'));
      expect(after?.reason, isNot(startsWith('Hybrid theo dữ liệu học hiện có.')));
      expect(await ranked.revalidateHybrid!(), isFalse);

      // Revoke just one current bound word. The old receipt does not reopen
      // this source, no partial candidate or historical score is fabricated.
      expansionReviews['expanded_topic-0-${ids.first}'] = 'rejected';
      expect(await resolver.suggest({VocabularyPracticeKind.ielts}), isNull);
      final noStarter = await IeltsStarterResolver().resolve();
      expect(noStarter?.id, isNot(id));
      expect((await scores.readHistory(VocabularyPracticeKind.ielts)).single.correct, 18);
    } finally {
      topics['expanded_topic'] = oldTopics;
    }
  });

  test('normal resume rejects mismatched saved binding and preserves legacy', () async {
    final service = FlashcardProgressService();
    final lease = UserScope.instance.capture();
    await service.saveDeckProgress(UserDeckProgress(
        deckId: 'IELTS_TEST', totalCards: 1, status: DeckStatus.inProgress));
    expect((await resolveCatalogStudyDeck('IELTS_TEST', service, lease)).single.id,
        800001);
    bindLegacy = true;
    legacyReview = 'approved';
    expect((await resolveCatalogStudyDeck('IELTS_TEST', service, lease)).single.id,
        800001);
    legacyReview = 'rejected';
    await expectLater(resolveCatalogStudyDeck('IELTS_TEST', service, lease),
        throwsFormatException);

    await service.saveDeckProgress(UserDeckProgress(
        deckId: 'IELTS_OPEN_TEST', totalCards: 3, status: DeckStatus.inProgress,
        catalogLessonId: 'ielts_legacy-0', catalogCollection: 'ieltsLegacy'));
    final before = (await service.getDeckProgress('IELTS_OPEN_TEST'))!.toJson();
    bindOpen = true;
    openReview = 'approved';
    legacyReview = 'approved';
    // A perfectly playable topic with the wrong external ID cannot replace
    // this saved checkpoint, even if its collection and UUID are valid.
    await expectLater(resolveCatalogStudyDeck('IELTS_OPEN_TEST', service, lease),
        throwsFormatException);
    expect((await service.getDeckProgress('IELTS_OPEN_TEST'))!.toJson(), before);
  });

  test('normal resume loses its lease during a review decision read', () async {
    final service = FlashcardProgressService();
    await service.saveDeckProgress(UserDeckProgress(
        deckId: 'IELTS_OPEN_TEST', totalCards: 3, status: DeckStatus.inProgress,
        catalogLessonId: 'ielts_open-0', catalogCollection: 'ieltsOpen'));
    bindOpen = true;
    openReview = 'approved';
    reviewGate = Completer<void>();
    final request = resolveCatalogStudyDeck(
        'IELTS_OPEN_TEST', service, UserScope.instance.capture());
    for (var i = 0; i < 200 && !calls.contains('/rest/v1/vocabulary'); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(calls, contains('/rest/v1/vocabulary'));
    final check = expectLater(request, throwsA(isA<UserScopeException>()));
    await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
    reviewGate!.complete();
    await check;
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('Home Open resume requires current approval at $width',
        (tester) async {
      await tester.runAsync(() async {
        final font = FontLoader('BeVietnamPro');
        for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
          font.addFont(rootBundle.load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
        }
        await font.load();
      });
      final service = FlashcardProgressService();
      const id = 'IELTS_OPEN_TEST';
      await service.saveDeckCheckpoint(id,
          wordIds: const [1081683338143, 1081683338144, 1081683338145],
          index: 1,
          title: 'Open topic',
          catalogLessonId: 'ielts_open-0',
          catalogCollection: 'ieltsOpen');
      final saved = (await service.getDeckProgress(id))!;
      await service.saveDeckProgress(saved.copyWith(status: DeckStatus.inProgress));
      final before = (await service.getDeckProgress(id))!.toJson();
      bindOpen = true;
      openReview = 'pending';
      final router = await open(tester, '/');
      tester.view.physicalSize = Size(width, 844);
      await tester.pump();

      Future<void> openResume() async {
        final start = find.text('Học tiếp');
        await tester.ensureVisible(start);
        await tester.tap(start);
        await settle(tester);
      }

      await openResume();
      expect(find.byType(FlashcardReviewScreen), findsOneWidget);
      expect(find.text('Không thể tải bộ thẻ'), findsOneWidget);
      expect(find.text('Open word 1'), findsNothing);
      expect((await service.getDeckProgress(id))!.toJson(), before);

      openReview = 'approved';
      await tester.tap(find.text('Thử lại'));
      await settle(tester);
      expect(find.text('Đang xem 2/3'), findsOneWidget);
      expect(find.text('Open word 1'), findsOneWidget);
      final after = (await service.getDeckProgress(id))!;
      expect(after.lastViewedWordId, 1081683338144);
      expect(after.lastStudiedIndex, 1);
      expect(after.completedCards, saved.completedCards);
      expect(after.progress, saved.progress);

      router.pop();
      await settle(tester);
      final retained = (await service.getDeckProgress(id))!.toJson();
      openReview = 'rejected';
      await openResume();
      expect(find.text('Không thể tải bộ thẻ'), findsOneWidget);
      expect(find.text('Open word 1'), findsNothing);
      expect((await service.getDeckProgress(id))!.toJson(), retained);
      expect(tester.takeException(), isNull);
    });
  }


  testWidgets('normal page-two resume rejects late approval after timed-out Retry',
      (tester) async {
    final originalTopics = topics['ielts_open']!;
    topics['ielts_open'] = [
      for (var i = 0; i < 10; i++)
        {
          'id': 'OTHER_TEST_$i',
          'title': 'Other topic $i',
          'words': [word(910000 + i, 'Other word $i', 'IELTS')],
        },
      ...originalTopics,
    ];
    // Only the test's exact second-page topic has a current owner binding.
    addTearDown(() {
      topics['ielts_open'] = originalTopics;
    });
    openReviewLesson = 'ielts_open-10';
    bindOpen = true;
    openReview = 'approved';
    const id = 'IELTS_OPEN_TEST';
    final service = FlashcardProgressService();
    await service.saveDeckCheckpoint(id,
        wordIds: const [1081683338143, 1081683338144, 1081683338145],
        index: 1,
        catalogLessonId: openReviewLesson,
        catalogCollection: 'ieltsOpen',
        title: 'Open topic');
    final seeded = (await service.getDeckProgress(id))!;
    await service.saveDeckProgress(seeded.copyWith(status: DeckStatus.inProgress));
    final before = (await service.getDeckProgress(id))!.toJson();
    final beforeStats = await service.getCardStats(id);
    final router = await open(tester, '/');
    final gate = Completer<void>();
    addTearDown(() {
      if (!gate.isCompleted) gate.complete();
    });
    reviewGate = gate;
    calls.clear();
    openPageOffsets.clear();
    await tester.ensureVisible(find.text('Học tiếp'));
    await tester.tap(find.text('Học tiếp'));
    // The gate may be reached during the push animation, before the
    // destination becomes visible. Settle only that animation (not the
    // intentionally pending load), then inspect the actual Home-launched route.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    for (var i = 0;
        i < 120 &&
            (!calls.contains('/rest/v1/vocabulary') ||
                find.byType(FlashcardReviewScreen).evaluate().isEmpty);
        i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 25));
    }
    expect(find.byType(FlashcardReviewScreen), findsOneWidget);
    expect(calls, contains('/rest/v1/vocabulary'));
    expect(openPageOffsets, containsAllInOrder([0, 10]));
    final screen = tester.widget<FlashcardReviewScreen>(
        find.byType(FlashcardReviewScreen));
    expect(screen.customWords, isNull);
    await tester.pump(const Duration(seconds: 21));
    await settle(tester);
    expect(find.text('Không thể tải bộ thẻ'), findsOneWidget);
    expect((await service.getDeckProgress(id))!.toJson(), before);

    // Retry must make a new approval request while the old one remains held.
    reviewGate = null;
    openReview = 'rejected';
    openPageOffsets.clear();
    await tester.tap(find.text('Thử lại'));
    await settle(tester);
    expect(openPageOffsets, containsAllInOrder([0, 10]));
    expect(find.text('Không thể tải bộ thẻ'), findsOneWidget);
    expect(find.text('Open word 1'), findsNothing);
    gate.complete();
    await settle(tester);
    expect(find.text('Không thể tải bộ thẻ'), findsOneWidget);
    expect(find.text('Open word 1'), findsNothing);
    expect((await service.getDeckProgress(id))!.toJson(), before);

    // A later genuine approval restores the stable card, not the index of
    // the topic's catalog page; the viewing action grants no answer credit.
    openReview = 'approved';
    await tester.tap(find.text('Thử lại'));
    await settle(tester);
    expect(find.text('Đang xem 2/3'), findsOneWidget);
    expect(find.text('Open word 1'), findsOneWidget);
    final after = (await service.getDeckProgress(id))!;
    expect(after.lastViewedWordId, seeded.lastViewedWordId);
    expect(after.lastStudiedIndex, 1);
    expect(after.catalogLessonId, openReviewLesson);
    expect(after.completedCards, seeded.completedCards);
    expect(after.progress, seeded.progress);
    expect(await service.getCardStats(id), beforeStats);
    router.pop();
    await settle(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('normal approved resume preserves a missing stable checkpoint',
      (tester) async {
    bindOpen = true;
    openReview = 'approved';
    const id = 'IELTS_OPEN_TEST';
    final service = FlashcardProgressService();
    await service.saveDeckCheckpoint(id,
        wordIds: const [1081683338143, 999999, 1081683338145],
        index: 1,
        catalogLessonId: 'ielts_open-0',
        catalogCollection: 'ieltsOpen');
    final before = (await service.getDeckProgress(id))!.toJson();
    final router = await open(tester, '/learning');
    router.push('/flashcard-review', extra: {'level': id});
    await settle(tester);
    expect(find.text('Không thể tải bộ thẻ'), findsOneWidget);
    expect(find.text('Open word 0'), findsNothing);
    expect((await service.getDeckProgress(id))!.toJson(), before);
    expect(await service.getCardStats(id), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('normal resume cannot Retry a stale account or write late approval',
      (tester) async {
    bindOpen = true;
    openReview = 'approved';
    const id = 'IELTS_OPEN_TEST';
    final service = FlashcardProgressService();
    await service.saveDeckCheckpoint(id,
        wordIds: const [1081683338143, 1081683338144, 1081683338145],
        index: 1,
        catalogLessonId: 'ielts_open-0',
        catalogCollection: 'ieltsOpen');
    final prefs = await SharedPreferences.getInstance();
    final ownerKey = UserScopedStorage().namespace!;
    final before = prefs.getString(ownerKey);
    final router = await open(tester, '/learning');
    final gate = Completer<void>();
    addTearDown(() {
      if (!gate.isCompleted) gate.complete();
    });
    calls.clear();
    reviewGate = gate;
    router.push('/flashcard-review', extra: {'level': id});
    for (var i = 0; i < 120 && !calls.contains('/rest/v1/vocabulary'); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 25));
    }
    expect(calls, contains('/rest/v1/vocabulary'));
    await tester.runAsync(() async {
      await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
      owner = 'navigation-switch-$testCase';
      final payload = base64Url.encode(utf8.encode(jsonEncode({'sub': owner})));
      await Supabase.instance.client.auth.setInitialSession(jsonEncode({
        'access_token': 'e30.$payload.test',
        'refresh_token': 'test-refresh',
        'token_type': 'bearer',
        'expires_in': 3600,
        'user': {
          'id': owner,
          'aud': 'authenticated',
          'role': 'authenticated',
          'email': 'navigation@example.test',
          'created_at': '2026-01-01T00:00:00Z',
          'app_metadata': {},
          'user_metadata': {'full_name': 'Test learner'}
        },
      }));
    });
    expect(UserScope.instance.owner, owner);
    gate.complete();
    reviewGate = null;
    await settle(tester);
    expect(find.text('Không thể tải bộ thẻ'), findsOneWidget);
    expect(find.text('Thử lại'), findsNothing);
    expect(find.text('Open word 1'), findsNothing);
    expect(prefs.getString(ownerKey), before);
    expect(await FlashcardProgressService().getDeckProgress(id), isNull);
    expect(tester.takeException(), isNull);
  });

  const openId = 1081683338144;
  Future<FlashcardProgressService> seedDue() async {
    final service = FlashcardProgressService();
    await service.recordDeckCardStudied('IELTS_OPEN_TEST', 3, 0, false);
    await service.updateCardAnswerGlobal(openId, false, targetDeckId: 'IELTS_OPEN_TEST');
    return service;
  }

  test('SM2 opens approved expanded IELTS and CEFR due words only', () async {
    final service = FlashcardProgressService();
    final lease = UserScope.instance.capture();
    topics['expanded_cefr'] = [
      {
        'id': 'CEFR_A1',
        'title': 'CEFR A1',
        'words': [
          {...word(882000, 'Expanded A1', 'A1'), 'review_status': 'pending'},
        ],
      },
    ];
    addTearDown(() {
      topics['expanded_cefr'] = [];
    });
    await service.updateCardAnswerGlobal(882000, false, targetDeckId: 'A1');
    await service.recordDeckCardStudied('EXPANDED_TOPIC_TEST', 2, 0, false);
    await service.updateCardAnswerGlobal(881000, false,
        targetDeckId: 'EXPANDED_TOPIC_TEST');
    final before = (await service.getCardStats('EXPANDED_TOPIC_TEST'))[881000]!.toJson();
    Future<List<int>> ids() async =>
        (await smartReviewQueue(service, lease)).map((word) => word.id).toList();

    bindExpanded = true;
    expansionReviews.addAll({
      'expanded_cefr-0-882000': 'approved',
      'expanded_topic-0-881000': 'approved',
      'expanded_topic-0-881001': 'approved',
    });
    expect(await ids(), [882000, 881000]);
    expansionReviews['expanded_topic-0-881001'] = 'pending';
    expect(await ids(), [882000]);
    expansionReviews['expanded_topic-0-881001'] = 'rejected';
    expect(await ids(), [882000]);
    expansionReviews['expanded_topic-0-881001'] = 'approved';
    expansionReviews.remove('expanded_cefr-0-882000');
    expect(await ids(), [881000]);
    bindExpanded = false;
    await expectLater(ids(), throwsFormatException);
    expect((await service.getCardStats('EXPANDED_TOPIC_TEST'))[881000]!.toJson(), before);
    expect((await service.getGlobalDueFlashcardsSummary()).totalDueCount, 2);
  });

  test('SM2 rejects expanded collision even if sibling is unapproved', () async {
    final service = await seedDue();
    final lease = UserScope.instance.capture();
    bindOpen = true;
    openReview = 'approved';
    final expanded = (topics['expanded_topic']!.single['words'] as List).first as Map;
    expanded['id'] = openId;
    addTearDown(() {
      expanded['id'] = 881000;
    });
    await expectLater(smartReviewQueue(service, lease), throwsFormatException);
    await service.updateCardAnswerGlobal(1000, false, targetDeckId: 'A1');
    expect((await smartReviewQueue(service, lease)).single.id, 1000);
    expect((await service.getGlobalDueFlashcardsSummary()).totalDueCount, 2);
  });

  test('SM2 historical reading sample is retained but never reopened', () async {
    final service = FlashcardProgressService();
    final lease = UserScope.instance.capture();
    final sampleIds = ReadingSampleWords.words.map((word) => word.id).toSet();
    for (final id in sampleIds) {
      await service.updateCardAnswerGlobal(id, false, targetDeckId: 'A1');
    }
    final before = await service.getCardStats('A1');
    await expectLater(smartReviewQueue(service, lease), throwsFormatException);
    await service.updateCardAnswerGlobal(1000, false, targetDeckId: 'A1');
    expect((await smartReviewQueue(service, lease)).single.id, 1000);
    final after = await service.getCardStats('A1');
    for (final id in sampleIds) {
      expect(after[id]!.toJson(), before[id]!.toJson());
    }
    expect((await service.getGlobalDueFlashcardsSummary()).totalDueCount,
        sampleIds.length + 1);
  });

  test('SM2 revalidates Open on each entry and keeps the old due ID', () async {
    final service = await seedDue();
    final lease = UserScope.instance.capture();
    final before = (await service.getCardStats('IELTS_OPEN_TEST'))[openId]!.toJson();
    bindOpen = true;
    openReview = 'approved';
    expect((await smartReviewQueue(service, lease)).single.id, openId);
    for (final status in ['pending', 'rejected', null]) {
      openReview = status;
      await expectLater(smartReviewQueue(service, lease), throwsFormatException);
    }
    bindOpen = false;
    openReview = 'approved';
    await expectLater(smartReviewQueue(service, lease), throwsFormatException);
    expect((await service.getCardStats('IELTS_OPEN_TEST'))[openId]!.toJson(), before);
    bindOpen = true;
    expect((await smartReviewQueue(service, lease)).single.id, openId);
    expect(calls.where((path) => path.endsWith('/vocabulary')), hasLength(5));
  });

  test('SM2 keeps due order, ignores missing IDs and reads each matched approval once', () async {
    final service = await seedDue();
    await service.updateCardAnswerGlobal(openId - 1, false, targetDeckId: 'IELTS_OPEN_TEST');
    await service.updateCardAnswerGlobal(99112233, false, targetDeckId: 'A1');
    bindOpen = true;
    openReview = 'approved';
    final queue = await smartReviewQueue(service, UserScope.instance.capture());
    expect(queue.map((word) => word.id), [openId, openId - 1]);
    expect(calls.where((path) => path.endsWith('/vocabulary')), hasLength(1));
    expect((await service.getGlobalDueFlashcardsSummary()).totalDueCount, 3);
  });

  test('SM2 preserves unbound base CEFR and legacy in due order', () async {
    final service = await seedDue();
    final lease = UserScope.instance.capture();
    await service.updateCardAnswerGlobal(800001, false, targetDeckId: 'A1');
    await service.updateCardAnswerGlobal(1000, false, targetDeckId: 'A1');
    Future<List<int>> ids() async =>
        (await smartReviewQueue(service, lease)).map((w) => w.id).toList();

    expect(await ids(), [800001, 1000]);
    bindOpen = true;
    openReview = 'approved';
    expect(await ids(), [800001, 1000, openId]);
    bindLegacy = true;
    for (final status in ['pending', 'rejected', null]) {
      legacyReview = status;
      expect(await ids(), [1000, openId]);
    }
    legacyReview = 'approved';
    expect(await ids(), [800001, 1000, openId]);
    expect((await service.getGlobalDueFlashcardsSummary()).totalDueCount, 3);
  });

  test('SM2 excludes a pending sibling and ambiguous catalog IDs', () async {
    final service = await seedDue();
    final lease = UserScope.instance.capture();
    await service.updateCardAnswerGlobal(1000, false, targetDeckId: 'A1');
    final sibling = (topics['cefr']!.first['words'] as List)[1] as Map;
    final legacy = (topics['ielts_legacy']!.single['words'] as List).single as Map;
    addTearDown(() {
      sibling.remove('review_status');
      legacy['id'] = 800001;
    });
    sibling['review_status'] = 'pending';
    await expectLater(smartReviewQueue(service, lease), throwsFormatException);
    sibling.remove('review_status');
    legacy['id'] = openId;
    expect((await smartReviewQueue(service, lease)).single.id, 1000);
    expect((await service.getGlobalDueFlashcardsSummary()).totalDueCount, 2);
  });

  Future<FlashcardProgressService> seedPrivate(int id, List<String> titles) async {
    final storage = UserScopedStorage();
    await storage.run(() async {
      final prefs = await storage.open();
      await prefs.setString('studydeck_custom_flashcards_v1', jsonEncode([
        for (final title in titles) {'id': id, 'title': title},
      ]));
    });
    final service = FlashcardProgressService();
    await service.updateCardAnswerGlobal(id, false, targetDeckId: 'A1');
    return service;
  }

  for (final (source, id, titles) in [
    ('CEFR', 1000, ['private']),
    for (final word in ReadingSampleWords.words)
      ('sample ${word.id}', word.id, ['private']),
    ('private', 99112233, ['first', 'second']),
  ]) {
    test('SM2 rejects private ID shared with $source and preserves stats', () async {
      final service = await seedPrivate(id, titles);
      final lease = UserScope.instance.capture();
      final before = (await service.getCardStats('A1'))[id]!.toJson();
      await expectLater(smartReviewQueue(service, lease), throwsFormatException);
      expect((await service.getCardStats('A1'))[id]!.toJson(), before);
      expect(calls.where((path) => path.endsWith('/vocabulary')), isEmpty);
      await service.updateCardAnswerGlobal(800001, false, targetDeckId: 'A1');
      final queue = await smartReviewQueue(service, lease);
      expect(queue.single.id, 800001);
      expect((await service.getGlobalDueFlashcardsSummary()).totalDueCount, 2);
    });
  }

  test('SM2 keeps unique private card without fetching topic details', () async {
    final service = await seedPrivate(99112233, ['private']);
    final queue = await smartReviewQueue(service, UserScope.instance.capture());
    expect(queue.single.id, 99112233);
    expect(queue.single.title, 'private');
    // Three original bulk indexes plus the expanded topic page/index. The
    // fixture's empty expanded CEFR namespace has no lesson rows to request.
    expect(calls.where((path) => path.endsWith('/lessons')), hasLength(5));
    expect(topicDetailReads, 0);
    offline = true;
    await expectLater(smartReviewQueue(service, UserScope.instance.capture()),
        throwsA(isA<PostgrestException>()));
    expect(calls.where((path) => path.endsWith('/vocabulary')), isEmpty);
  });

  test('SM2 expanded approval cannot complete under a switched owner', () async {
    final service = FlashcardProgressService();
    await service.recordDeckCardStudied('EXPANDED_TOPIC_TEST', 2, 0, false);
    await service.updateCardAnswerGlobal(881000, false,
        targetDeckId: 'EXPANDED_TOPIC_TEST');
    final before = (await service.getCardStats('EXPANDED_TOPIC_TEST'))[881000]!.toJson();
    bindExpanded = true;
    expansionReviews.addAll({
      'expanded_topic-0-881000': 'approved',
      'expanded_topic-0-881001': 'approved',
    });
    final lease = UserScope.instance.capture();
    reviewGate = Completer<void>();
    final request = smartReviewQueue(service, lease);
    final check = expectLater(request, throwsA(isA<UserScopeException>()));
    try {
      for (var i = 0; i < 200 && !calls.contains('/rest/v1/vocabulary'); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(calls, contains('/rest/v1/vocabulary'));
      expect((await service.getCardStats('EXPANDED_TOPIC_TEST'))[881000]!.toJson(), before);
      await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
      expect(lease.isCurrent, isFalse);
    } finally {
      reviewGate!.complete();
    }
    await check;
  });

  test('SM2 loses its lease during an approval read', () async {
    final service = await seedDue();
    bindOpen = true;
    openReview = 'approved';
    reviewGate = Completer<void>();
    final request = smartReviewQueue(service, UserScope.instance.capture());
    for (var i = 0; i < 200 && !calls.contains('/rest/v1/vocabulary'); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(calls, contains('/rest/v1/vocabulary'));
    final check = expectLater(request, throwsA(isA<UserScopeException>()));
    await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
    reviewGate!.complete();
    await check;
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('SM2 approved subset, retry and revocation at $width', (tester) async {
      await tester.runAsync(() async {
        final font = FontLoader('BeVietnamPro');
        for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
          font.addFont(rootBundle.load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
        }
        await font.load();
      });
      final service = await seedDue();
      await service.updateCardAnswerGlobal(800001, false, targetDeckId: 'A1');
      expect((await service.getGlobalDueFlashcardsSummary()).totalDueCount, 2);
      bindLegacy = true;
      legacyReview = 'rejected';
      bindOpen = true;
      openReview = 'approved';
      reviewOffline = width == 390;
      if (!reviewOffline) reviewGate = Completer<void>();
      final router = await open(tester, '/learning');
      tester.view.physicalSize = Size(width, 844);
      const args = {'level': 'SM2_REVIEW', 'mode': 'smart_review', 'levelTitle': 'Ôn đến hạn'};
      router.push('/flashcard-review', extra: args);
      if (reviewGate != null) {
        for (var i = 0; i < 120 && !calls.contains('/rest/v1/vocabulary'); i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
          await tester.pump(const Duration(milliseconds: 25));
        }
        expect(calls, contains('/rest/v1/vocabulary'));
        await tester.pump(const Duration(seconds: 21));
        reviewGate!.complete();
        reviewGate = null;
      }
      await settle(tester);
      expect(find.text('Không thể tải bộ thẻ'), findsOneWidget);
      expect(find.text('Không có thẻ cần học hoặc ôn'), findsNothing);
      reviewOffline = false;
      await tester.tap(find.text('Thử lại'));
      await settle(tester);
      expect(find.text('Đang xem 1/1'), findsOneWidget);
      expect(find.text('Open word 1'), findsOneWidget);
      expect(find.text('legacy'), findsNothing);
      expect(tester.takeException(), isNull);
      router.pop();
      await settle(tester);
      openReview = 'rejected';
      router.push('/flashcard-review', extra: args);
      await settle(tester);
      expect(find.text('Open word 1'), findsNothing);
      expect(find.text('Không thể tải bộ thẻ'), findsOneWidget);
      expect((await service.getGlobalDueFlashcardsSummary()).totalDueCount, 2);
    });
  }

  testWidgets('empty due review never displays starter/sample cards',
      (tester) async {
    final router = await open(tester, '/learning/vocabulary');
    router.push('/flashcard-review',
        extra: {'level': 'SM2_REVIEW', 'mode': 'smart_review'});
    await settle(tester);
    expect(find.text('Không có thẻ cần học hoặc ôn'), findsOneWidget);
    expect(find.text('A1 word 0'), findsNothing);
  });

  for (final destination in [
    'list',
    'detail',
    'review',
    'quiz',
    'grammar',
    'grammar-detail'
  ]) {
    testWidgets(
        '$destination Cloud failure stops spinner; retry uses Cloud successfully',
        (tester) async {
      final router = await open(tester, '/learning');
      offline = true;
      CloudLearningCatalog.instance.clearCache();
      switch (destination) {
        case 'list':
          router.go('/learning/vocabulary');
        case 'detail':
          router.push('/deck-detail', extra: {'deckId': 'A1'});
        case 'review':
          router.push('/flashcard-review', extra: {'level': 'A1'});
        case 'quiz':
          router.push('/deck-quiz', extra: {'deckId': 'A1'});
        case 'grammar':
          router.go('/grammar');
        case 'grammar-detail':
          router.push('/grammar/lesson', extra: {'lessonId': 'grm_test'});
      }
      await settle(tester);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Thử lại'), findsOneWidget);
      expect(find.text('A1 word 0'), findsNothing);
      offline = false;
      final before = calls.length;
      await tester.tap(find.text('Thử lại'));
      await settle(tester);
      expect(calls.length, greaterThan(before));
      expect(find.text('Thử lại'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Deck detail quiz advances once and records once at $width',
        (tester) async {
      final router = await open(tester, '/learning');
      tester.view.physicalSize = Size(width, 844);
      router.push('/deck-detail', extra: {'deckId': 'A1'});
      await settle(tester);
      final quiz = find.text('Làm bài kiểm tra');
      await tester.ensureVisible(quiz);
      await tester.pumpAndSettle();
      await tester.tap(quiz);
      await settle(tester);

      Future<void> answer() async {
        final option = find.textContaining('Nghĩa A1 word').first;
        await tester.ensureVisible(option);
        await tester.tap(option);
        await tester.pump();
      }

      Future<void> advance(String label, {bool doubleTap = false}) async {
        final button = find.text(label);
        final point = tester.getCenter(button.hitTestable());
        await tester.tapAt(point);
        if (doubleTap) await tester.tapAt(point);
        await tester.pump();
      }

      expect(find.text('Câu 1 / 3'), findsOneWidget);
      await answer();
      await tester.pump(const Duration(milliseconds: 600));
      await advance('Câu tiếp theo');
      expect(find.text('Câu 2 / 3'), findsOneWidget);

      await answer();
      // Only the previous question's deadline has elapsed.
      await tester.pump(const Duration(milliseconds: 850));
      expect(find.text('Câu 2 / 3'), findsOneWidget);
      await advance('Câu tiếp theo', doubleTap: true);
      expect(find.text('Câu 3 / 3'), findsOneWidget);
      expect(find.text('Xem kết quả kiểm tra'), findsNothing);

      await answer();
      await advance('Xem kết quả kiểm tra', doubleTap: true);
      await tester.pump(const Duration(milliseconds: 1500));
      await settle(tester);
      expect(
          await FlashcardProgressService().getQuizSessions('A1'), hasLength(1));
    });
  }

  testWidgets('missing grammar ID displays empty, not the first fixture lesson',
      (tester) async {
    final router = await open(tester, '/learning');
    router.push('/grammar/lesson', extra: {'lessonId': 'missing-real-id'});
    await settle(tester);
    expect(find.text('Không tìm thấy bài học'), findsOneWidget);
    expect(find.text('Grammar test'), findsNothing);
  });
  for (final viaDeck in [true, false]) {
    for (final width in [320.0, 390.0]) {
      testWidgets('Entry result keeps route actions and shell Back at $width viaDeck=$viaDeck',
          (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.reset);
        await tester.runAsync(() async {
          final font = FontLoader('BeVietnamPro');
          for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
            font.addFont(rootBundle.load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
          }
          await font.load();
        });
        final scope = UserScope.instance;
        final entry = EntryCheckService(scope: scope);
        await entry.start(EntryCheckForms.twelve.id);
        for (final question in EntryCheckForms.twelve.questions) {
          await entry.answer(question.id, question.correctChoiceId);
        }
        await entry.complete();
        final before = (await entry.load())!.toJson();
        final catalog = CloudLearningCatalog.instance;
        final summary = (await tester.runAsync(catalog.combinedCefrPage))!
            .items.singleWhere((item) => item.cefrLevel == 'A1');
        final topic = (await tester.runAsync(() => catalog.vocabularyTopic(summary)))!;
        final ids = (topic['words'] as List).map((row) => (row as Map)['id'] as int).toList();
        expect(ids.length, 3);
        final progress = FlashcardProgressService();
        await tester.runAsync(() => progress.saveDeckCheckpoint('A1',
            wordIds: ids, index: 1, title: 'A1 fixture'));
        final lesson = FirstLessonSuggestion(id: 'A1', title: summary.title,
            route: '/ielts-topic', extra: summary);
        final repo = FixtureRepository();
        final router = GoRouter(initialLocation: '/', routes: [
          GoRoute(path: '/entry-check', builder: (_, __) => EntryCheckScreen(
            service: entry, scope: scope, formId: EntryCheckForms.twelve.id,
            recommender: EntryCheckRecommender(
              catalog: (_) async => [],
              firstLesson: FirstLessonService(load: (_) async => lesson),
            ),
          )),
          GoRoute(path: '/profile/roadmap', builder: (_, __) =>
              MaterialRoadmapScreen(repository: repo)),
          ...userRoutes.where((route) => route is! GoRoute ||
              !const {'/entry-check', '/profile/roadmap'}.contains(route.path)),
        ]);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          theme: (width == 320 ? AppTheme.lightTheme : AppTheme.darkTheme)
              .copyWith(platform: TargetPlatform.android),
          routerConfig: router,
        ));
        await settle(tester);
        Future<void> tap(Finder target) async {
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          await tester.tap(target);
          await settle(tester);
        }
        Future<void> doubleTap(Finder target) async {
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          await tester.tap(target);
          await tester.tap(target);
          await settle(tester);
        }
        String path() => router.routerDelegate.currentConfiguration.last.matchedLocation;
        unawaited(router.push<void>('/entry-check'));
        await settle(tester);
        expect(find.byType(EntryCheckScreen), findsOneWidget);
        expect(find.text('Mở bài đề xuất'), findsOneWidget);
        if (viaDeck) {
          // Actual production topic loader replaces itself with the real deck.
          // Back must resume the completed result, not leave a stale push guard.
          for (var visit = 0; visit < 2; visit++) {
            if (visit == 0) {
              await doubleTap(find.text('Mở bài đề xuất'));
            } else {
              await tap(find.text('Mở bài đề xuất'));
            }
            expect(find.byType(FlashcardReviewScreen), findsOneWidget, reason: 'visit $visit');
            expect(path(), '/flashcard-review');
            expect((await tester.runAsync(() => progress.getDeckProgress('A1')))!.lastStudiedIndex, 1);
            await tester.binding.handlePopRoute();
            await settle(tester);
            expect(find.byType(EntryCheckScreen), findsOneWidget);
            expect(path(), '/entry-check');
            expect((await entry.load())!.toJson(), before);
            await tap(find.text('Xem lộ trình'));
            expect(find.byType(MaterialRoadmapScreen), findsOneWidget,
                reason: 'Roadmap action after replacement deck Back, visit $visit');
            expect(path(), '/profile/roadmap');
            await tester.binding.handlePopRoute();
            await settle(tester);
            expect(find.byType(EntryCheckScreen), findsOneWidget);
            expect(path(), '/entry-check');
          }
        }
        await tap(find.text('Xem lộ trình'));
        expect(find.byType(MaterialRoadmapScreen), findsOneWidget);
        expect(path(), '/profile/roadmap');
        if (!viaDeck) {
          // This is a root overlay above an already-mounted Home shell.
          // Pushing another shell child must not duplicate navigator keys.
          await tap(find.text('Học liệu'));
          for (var visit = 0; visit < 2; visit++) {
            final tile = find.byWidgetPredicate((widget) => widget is ListTile &&
                widget.title is Text && (widget.title as Text).data == 'Từ vựng CEFR');
            if (visit == 0) {
              await doubleTap(tile);
            } else {
              await tap(tile);
            }
            expect(tester.takeException(), isNull);
            expect(find.byType(LearningRoadmapScreen), findsOneWidget);
            expect(find.text('Từ vựng · CEFR'), findsOneWidget);
            await tester.binding.handlePopRoute();
            await settle(tester);
            expect(find.byType(MaterialRoadmapScreen), findsOneWidget);
            expect(path(), '/profile/roadmap');
          }
        }
        await tester.binding.handlePopRoute();
        await settle(tester);
        expect(find.byType(EntryCheckScreen), findsOneWidget);
        expect((await entry.load())!.toJson(), before);
        await tap(find.text('Về Trang chủ'));
        expect(path(), '/');
        expect(find.byType(EntryCheckScreen), findsNothing);
        expect((await entry.load())!.toJson(), before);
        // Existing account can reopen the result and use Android Back as well.
        unawaited(router.push<void>('/entry-check'));
        await settle(tester);
        expect(find.byType(EntryCheckScreen), findsOneWidget);
        await tester.binding.handlePopRoute();
        await settle(tester);
        expect(path(), '/');
        expect((await entry.load())!.toJson(), before);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
}
