// Synthetic local transport. No live account, provider or data mutation.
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
import 'package:studydeck_ai/features/flashcard/screens/flashcard_review_screen.dart';
import 'package:studydeck_ai/features/grammar/data/grammar_lessons_repository.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';
import 'package:studydeck_ai/services/ielts_starter_resolver.dart';
import 'package:studydeck_ai/models/vocabulary_catalog.dart';
import 'package:studydeck_ai/services/survey_service.dart';
import 'package:studydeck_ai/services/vocabulary_practice_timebox_service.dart';

class _PlanRepo extends MaterialProgressRepository {
  _PlanRepo() : super(loadIpa: false);

  @override
  Future<RoadmapProgressSnapshot> loadRoadmapProgress() async =>
      RoadmapProgressSnapshot({});
}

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
  String? expandedReview;
  String? legacyReview;
  String? openReview;
  Completer<void>? reviewGate;
  var reviewOffline = false;
  var testCase = 0;
  var owner = 'vocabulary-plan-owner';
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
    topics['expanded_topic'] = [
      {
        'id': 'VOCAB_TOPIC_EDUCATION',
        'title': 'Education fixture',
        'words': [
          for (var i = 0; i < 3; i++)
            {
              ...word(230001 + i, 'Education word $i', 'IELTS',
                  deck: 'VOCAB_TOPIC_EDUCATION'),
              'review_status': 'pending',
            },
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
            final legacy = request.url.queryParameters['lesson_id'] == 'eq.ielts_legacy-0';
            final expanded = request.url.queryParameters['lesson_id'] ==
                'eq.expanded_topic-0';
            expect(request.url.queryParameters['lesson_id'],
                legacy ? 'eq.ielts_legacy-0' : expanded
                    ? 'eq.expanded_topic-0' : 'eq.ielts_open-0');
            expect(request.url.queryParameters['select'], 'id,review_status');
            await reviewGate?.future;
            if (reviewOffline) {
              return http.Response('{"message":"offline"}', 400, request: request);
            }
            result = [
              if (legacy && legacyReview != null)
                {'id': 'legacy-binding', 'review_status': legacyReview},
              if (expanded && expandedReview != null)
                for (var i = 0; i < 3; i++)
                  {'id': 'expanded-bound-$i', 'review_status': expandedReview},
              if (!legacy && !expanded && openReview != null)
                for (var i = 0; i < 3; i++)
                  {'id': 'bound-$i', 'review_status': openReview},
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
            if (isGet && params['id'] != null) {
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
                    if (bindExpanded && ns == 'expanded_topic')
                      'vocabulary_bindings': [
                        for (var n = 0; n < 3; n++)
                          {'original_id': 230001 + n, 'vocabulary_id': 'expanded-bound-$n'}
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
    bindLegacy = bindOpen = bindExpanded = reviewOffline = false;
    expandedReview = null;
    legacyReview = null;
    openReview = null;
    reviewGate = null;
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


  Future<GoRouter> openPlan(WidgetTester tester, double width) async {
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    // Same actual destination route, not a fake route displaying an ID only.
    final flashcards = userRoutes.whereType<GoRoute>()
        .singleWhere((route) => route.path == '/flashcard-review');
    final router = GoRouter(initialLocation: '/profile/roadmap', routes: [
      GoRoute(path: '/profile/roadmap', builder: (_, __) =>
        MaterialRoadmapScreen(
          repository: _PlanRepo(),
          planGrammarLoader: () async => const [],
          grammarCheckpointLoader: () async => null,
        ),
      ),
      flashcards,
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(
        MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router));
    await settle(tester);
    return router;
  }

  Future<void> setSkills(List<String> skills, {int minutes = 10}) async {
    final storage = UserScopedStorage();
    await storage.run(() async {
      final prefs = await storage.open();
      await prefs.setInt('roadmap.minutes', minutes);
      await prefs.setStringList('roadmap.skills', skills);
    });
  }

  Future<UserDeckProgress> seed(
      FlashcardProgressService progress, String id,
      {bool legacy = false, int? stable, List<int>? membership,
      bool fullyReviewed = false, bool due = true, DateTime? last}) async {
    final isCefr = id == 'A1';
    final isExpanded = id == 'VOCAB_TOPIC_EDUCATION';
    final ids = membership ?? (isCefr
        ? [1000, 1001, 1002]
        : isExpanded ? [230001, 230002, 230003]
            : [1081683338143, 1081683338144, 1081683338145]);
    final now = DateTime.now();
    final deck = UserDeckProgress(
      deckId: id,
      title: 'Saved fixture $id',
      catalogCollection: legacy ? null : (isCefr ? 'cefr' : isExpanded
          ? 'expandedTopic' : 'ieltsOpen'),
      catalogLessonId: isCefr || legacy ? null : isExpanded
          ? 'expanded_topic-0' : 'ielts_open-0',
      totalCards: ids.length,
      contentWordIds: ids,
      status: DeckStatus.inProgress,
      lastStudiedAt: last ?? now,
      lastViewedWordId: stable ?? ids[1],
      lastStudiedIndex: 1,
      completedCards: 1,
    );
    await progress.saveDeckProgress(deck);
    await progress.saveCardStats(id, {
      for (final wordId in fullyReviewed ? ids : ids.take(1))
        wordId: CardLearningStat(
          deckId: id, wordId: wordId,
          lastReviewedAt: now.subtract(const Duration(days: 1)),
          nextReviewDue: due
              ? now.subtract(const Duration(minutes: 1))
              : now.add(const Duration(days: 1)),
        )
    });
    return deck;
  }

  const proposeText = 'Xem gợi ý hôm nay';
  const practiceText = 'Gợi ý học trong 5 phút';

  Future<void> propose(WidgetTester tester) async {
    final button = find.text(proposeText);
    await tester.ensureVisible(button);
    await tester.tap(button);
    // The optional planner has a bounded 4-second deadline. Process actual
    // decoder/event-loop work before advancing the fake Flutter clock.
    for (var attempt = 0; attempt < 80; attempt++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 25));
      if (attempt >= 8 &&
          find.text('Đang tìm bài…').evaluate().isEmpty &&
          !tester.binding.hasScheduledFrame) {
        break;
      }
    }
    await settle(tester);
  }

  for (final (width, id, skill, title) in [
    (320.0, 'A1', 'cefr', 'A1 word 1'),
    (390.0, 'IELTS_OPEN_TEST', 'ielts', 'Open word 1'),
    (390.0, 'VOCAB_TOPIC_EDUCATION', 'ielts', 'Education word 1'),
  ]) {
    testWidgets('practice suggestion opens exact current deck at $width',
        (tester) async {
      await tester.runAsync(() async {
        final font = FontLoader('BeVietnamPro');
        for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
          font.addFont(rootBundle.load(
              'assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
        }
        await font.load();
      });
      bindOpen = true;
      openReview = 'approved';
      bindExpanded = id == 'VOCAB_TOPIC_EDUCATION';
      expandedReview = bindExpanded ? 'approved' : null;
      await setSkills([skill]);
      final progress = FlashcardProgressService();
      final deck = await seed(progress, id);
      final oldStats = (await progress.getCardStats(id))
          .map((k,v) => MapEntry(k,v.toJson()));
      await openPlan(tester, width);
      await propose(tester);
      expect(find.text('Ôn thẻ đến hạn'), findsOneWidget);
      expect(find.text('10/10 phút đề xuất'), findsOneWidget);
      expect(find.text(practiceText), findsOneWidget);
      expect((await progress.getDeckProgress(id))!.toJson(), deck.toJson());
      final action = find.text(practiceText);
      await tester.ensureVisible(action);
      await tester.tap(action);
      // A GoRouter imperative push need not change the base URL reported by
      // routeInformationProvider. Await the actual destination route/widget
      // and its asynchronous current-catalog load, then check the saved card.
      final destination = find.byType(FlashcardReviewScreen);
      for (var attempt = 0; attempt < 120; attempt++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)));
        await tester.pump(const Duration(milliseconds: 25));
        if (destination.evaluate().isNotEmpty ||
            find.textContaining('Chưa mở được bộ từ đã lưu').evaluate().isNotEmpty) {
          break;
        }
      }
      await settle(tester);
      expect(destination, findsOneWidget,
          reason: 'The approved checkpoint must open the actual flashcard route.');
      final screen = tester.widget<FlashcardReviewScreen>(destination);
      expect(screen.level, id);
      expect(screen.startIndex, 1);
      expect(screen.customWords, isNull);
      expect(find.text(title), findsOneWidget);
      expect((await progress.getDeckProgress(id))!.lastViewedWordId,
          deck.lastViewedWordId);
      expect((await progress.getCardStats(id))
          .map((k,v) => MapEntry(k,v.toJson())), oldStats);
      expect(tester.takeException(), isNull);
    }, skip: !CloudLearningCatalog.enabled);
  }

  testWidgets('revoked Open suggestion cannot navigate or rewrite checkpoint',
      (tester) async {
    bindOpen = true;
    openReview = 'approved';
    await setSkills(['ielts']);
    final progress = FlashcardProgressService();
    final original = await seed(progress, 'IELTS_OPEN_TEST');
    final router = await openPlan(tester, 390);
    await propose(tester);
    final action = find.text(practiceText);
    expect(action, findsOneWidget);
    openReview = 'rejected';
    await tester.ensureVisible(action);
    await tester.tap(action);
    await settle(tester);
    expect(router.routeInformationProvider.value.uri.path, '/profile/roadmap');
    expect(find.byType(FlashcardReviewScreen), findsNothing);
    expect(find.text(practiceText), findsNothing);
    expect((await progress.getDeckProgress(original.deckId))!.toJson(),
        original.toJson());
    expect(tester.takeException(), isNull);
  }, skip: !CloudLearningCatalog.enabled);

  testWidgets('explicit no preference selects latest exact practice; other skill excludes it',
      (tester) async {
    bindOpen = true;
    openReview = 'approved';
    await setSkills([]);
    final progress = FlashcardProgressService();
    final earlier = DateTime.now().subtract(const Duration(days: 1));
    await seed(progress, 'A1', last: earlier);
    await seed(progress, 'IELTS_OPEN_TEST');
    await openPlan(tester, 390);
    await propose(tester);
    expect(find.text(practiceText), findsOneWidget);
    expect(find.textContaining('Bộ đã lưu: Saved fixture IELTS_OPEN_TEST'),
        findsOneWidget);
  }, skip: !CloudLearningCatalog.enabled);

  for (final (skills, minutes) in [(['reading'], 10), (['ielts'], 5)]) {
    testWidgets('no optional practice when excluded or due uses entire quỹ: $skills/$minutes',
        (tester) async {
      bindOpen = true;
      openReview = 'approved';
      await setSkills(skills, minutes: minutes);
      await seed(FlashcardProgressService(), 'IELTS_OPEN_TEST');
      await openPlan(tester, 320);
      calls.clear();
      await propose(tester);
      expect(find.text(practiceText), findsNothing);
      expect(find.text('Ôn thẻ đến hạn'), findsOneWidget);
      expect(calls.where((path) => path.endsWith('/vocabulary')), isEmpty);
    }, skip: !CloudLearningCatalog.enabled);
  }

  test('timebox ignores legacy, completed, changed membership and pending decks',
      () async {
    final progress = FlashcardProgressService();
    final repo = _PlanRepo();
    final planner = VocabularyPracticeTimeboxService(
        progress, UserScope.instance.capture());
    bindOpen = true;
    openReview = 'approved';
    await seed(progress, 'IELTS_OPEN_TEST', legacy: true);
    expect(await planner.choose(await repo.load(), {'ielts'}), isNull);
    await seed(progress, 'IELTS_OPEN_TEST', fullyReviewed: true);
    expect(await planner.choose(await repo.load(), {'ielts'}), isNull);
    await seed(progress, 'IELTS_OPEN_TEST', membership: [1,2,3]);
    expect(await planner.choose(await repo.load(), {'ielts'}), isNull);
    await seed(progress, 'IELTS_OPEN_TEST');
    openReview = 'pending';
    final snapshot = await repo.load();
    expect(await planner.choose(snapshot, {'ielts'}), isNull);
    openReview = 'approved';
    final target = await planner.choose(snapshot, {'ielts'});
    expect(target?.deckId, 'IELTS_OPEN_TEST');
    // A different position is a different saved proposal, not auto-resumed.
    await seed(progress, 'IELTS_OPEN_TEST', stable: 1081683338145);
    expect(await planner.revalidate(target!), isNull);
  }, skip: !CloudLearningCatalog.enabled);


  test('timebox rechecks verified answer evidence after a saved snapshot', () async {
    const id = 'IELTS_OPEN_TEST';
    const key = 'studydeck_card_stats_v1_$id';
    final progress = FlashcardProgressService();
    final repo = _PlanRepo();
    final planner = VocabularyPracticeTimeboxService(
        progress, UserScope.instance.capture());
    bindOpen = true;
    openReview = 'approved';
    final deck = await seed(progress, id);
    final snapshot = await repo.load();
    final target = await planner.choose(snapshot, {'ielts'});
    expect(target?.deckId, id);
    final storage = UserScopedStorage();
    final raw = await storage.run(
        () async => (await storage.open()).getString(key));
    final answers = jsonDecode(raw!) as Map<String, dynamic>;
    final answer = answers.entries.single;
    final original = answer.value as Map<String, dynamic>;

    final invalid = <String?>[
      jsonEncode({answer.key: {...original, 'last_reviewed_at': 'bad date'}}),
      jsonEncode({'0${answer.key}': original}), // Same int, noncanonical identity.
      '{}', // Saved one completed, but no matching reviewed evidence.
      '', // Present but malformed ledger.
      null, // Removed ledger is not a truthful zero for this checkpoint.
    ];
    final rejected = <bool>[];
    for (final value in invalid) {
      await storage.run(() async {
        final prefs = await storage.open();
        if (value == null) {
          await prefs.remove(key);
        } else {
          await prefs.setString(key, value);
        }
      });
      final fromSnapshot = await planner.choose(snapshot, {'ielts'});
      final fromTarget = await planner.revalidate(target!);
      rejected.add(fromSnapshot == null && fromTarget == null);
      expect(await storage.run(
          () async => (await storage.open()).getString(key)), value);
      expect((await progress.getDeckProgress(id))!.toJson(), deck.toJson());
    }
    expect(rejected, everyElement(isTrue),
        reason: 'Unknown or contradictory answer evidence must not reopen a deck.');

    // A real unanswered row is valid, unlike a malformed review timestamp.
    final unansweredId = deck.contentWordIds![1];
    await storage.run(() async {
      await (await storage.open()).setString(key, jsonEncode({
        ...answers,
        '$unansweredId': CardLearningStat(deckId: id, wordId: unansweredId).toJson(),
      }));
    });
    expect((await planner.choose(snapshot, {'ielts'}))?.deckId, id);
    expect((await planner.revalidate(target!))?.deckId, id);

    // A checkpoint with a genuine zero can have no answer ledger yet.
    await progress.saveDeckProgress(deck.copyWith(completedCards: 0));
    await storage.run(() async { await (await storage.open()).remove(key); });
    final zeroSnapshot = await repo.load();
    final zero = await planner.choose(zeroSnapshot, {'ielts'});
    expect(zero?.deckId, id);
    expect((await planner.revalidate(zero!))?.deckId, id);
  }, skip: !CloudLearningCatalog.enabled);

  test('timebox proposal loses lease during current approval lookup', () async {
    final progress = FlashcardProgressService();
    await seed(progress, 'IELTS_OPEN_TEST');
    final snapshot = await _PlanRepo().load();
    bindOpen = true;
    openReview = 'approved';
    reviewGate = Completer<void>();
    calls.clear();
    final pending = VocabularyPracticeTimeboxService(
        progress, UserScope.instance.capture()).choose(snapshot, {'ielts'});
    final check = expectLater(pending, throwsA(isA<UserScopeException>()));
    for (var i = 0; i < 200 && !calls.contains('/rest/v1/vocabulary'); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(calls, contains('/rest/v1/vocabulary'));
    await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
    reviewGate!.complete();
    await check;
  }, skip: !CloudLearningCatalog.enabled);

  test('IELTS starter uses exact approved expanded topic despite pending legacy', () async {
    bindLegacy = true;
    legacyReview = 'pending';
    bindExpanded = true;
    expandedReview = 'approved';
    final resolver = IeltsStarterResolver();
    final starter = await resolver.resolve();
    expect(starter?.id, 'VOCAB_TOPIC_EDUCATION');
    final summary = starter!.extra as VocabularyTopicSummary;
    expect(summary.collection, VocabularyCollection.expandedTopic);
    expect(summary.lessonId, 'expanded_topic-0');
    expect(starter.route, '/ielts-topic');
    // Approval is mutable independently of the release revision.
    expandedReview = 'pending';
    expect(await resolver.resolve(), isNull);
    expandedReview = 'approved';
    bindExpanded = false;
    expect(await resolver.resolve(), isNull);
    legacyReview = 'approved';
    final fallback = await resolver.resolve();
    expect(fallback?.id, 'IELTS_TEST');
    expect((fallback?.extra as VocabularyTopicSummary?)?.collection,
        VocabularyCollection.ieltsLegacy);
  }, skip: !CloudLearningCatalog.enabled);

  test('timebox admits exact owner-approved expanded checkpoint and rechecks approval',
      () async {
    const id = 'VOCAB_TOPIC_EDUCATION';
    bindExpanded = true;
    expandedReview = 'approved';
    final progress = FlashcardProgressService();
    final deck = await seed(progress, id, due: false);
    final snapshot = await _PlanRepo().load();
    final planner = VocabularyPracticeTimeboxService(
        progress, UserScope.instance.capture());
    final target = await planner.choose(snapshot, {'ielts'});
    expect(target?.deckId, id);
    expect(target?.startIndex, 1);
    final selected = target!;
    expect((await planner.revalidate(selected))?.deckId, id);
    expect(await planner.choose(snapshot, {'cefr'}), isNull);
    expandedReview = 'pending';
    expect(await planner.choose(snapshot, {'ielts'}), isNull);
    expect(await planner.revalidate(selected), isNull);
    expect((await progress.getDeckProgress(id))?.toJson(), deck.toJson());
  }, skip: !CloudLearningCatalog.enabled);

  test('expanded starter does not return an old owner response', () async {
    bindExpanded = true;
    expandedReview = 'approved';
    reviewGate = Completer<void>();
    final pending = IeltsStarterResolver().resolve();
    for (var i = 0; i < 200 && !calls.contains('/rest/v1/vocabulary'); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(calls, contains('/rest/v1/vocabulary'));
    await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
    reviewGate!.complete();
    expect(await pending, isNull);
  }, skip: !CloudLearningCatalog.enabled);

}
