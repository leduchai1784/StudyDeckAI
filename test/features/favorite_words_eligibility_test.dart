import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/flashcard/screens/flashcard_review_screen.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/profile/screens/favorite_words_screen.dart';
import 'package:studydeck_ai/features/skills/reading/data/reading_sample_words.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/favorite_words_resolver.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> _word(int id, [String? title]) => {
      'id': id,
      'title': title ?? 'Word $id',
      'viword': 'Meaning $id',
      'description': 'Fixture definition $id',
      'part_of_speech': 'noun',
      'transcription': '/wɜːd/',
      'example': 'A fixture example.',
      'review_status': 'approved',
    };

// Raw source flags deliberately remain approved when server review changes.
class _FavoriteCatalogFixture {
  final words = <String, List<int>>{
    'cefr': [1, 2],
    'ielts_legacy': [3],
    'ielts_open': [4],
    'expanded_topic': [5],
    'expanded_cefr': [6],
  };
  final reviews = <int, String>{1: 'approved', 2: 'approved', 3: 'approved'};
  final hydrated = <String>[];
  String? failNamespace;
  bool duplicateDetail = false, changedDetail = false;
  Completer<void>? reviewHold;
  Completer<void>? reviewStarted;

  late final client = SupabaseClient(
      'https://favorite-fixture.invalid', 'public',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
    final q = request.url.queryParameters;
    Object response;
    if (request.url.path.endsWith('/courses')) {
      final ns = q['topic']!.split('.').last;
      if (failNamespace == ns) {
        return http.Response('{"message":"offline"}', 503, request: request);
      }
      response = [
        {
          'id': 'course-$ns',
          'description': jsonEncode({
            'format': 'studydeck.catalog.release.v1',
            'state': ns.startsWith('expanded') ? 'pending_review' : 'ready',
            'lesson_count': 1,
          }),
        }
      ];
    } else if (request.url.path.endsWith('/vocabulary')) {
      final ns = q['lesson_id']!.replaceFirst('eq.lesson-', '');
      hydrated.add(ns);
      expect(q['select'], 'id,review_status');
      if (reviewHold case final hold?) {
        reviewStarted?.complete();
        reviewHold = null;
        await hold.future;
      }
      response = [
        for (final id in words[ns]!)
          if (reviews.containsKey(id))
            {'id': 'v-$id', 'review_status': reviews[id]}
      ];
    } else {
      final ns = q['course_id']!.replaceFirst('eq.course-', '');
      final title = ns.contains('cefr') ? 'CEFR A1' : 'Topic $ns';
      final detailed = q.containsKey('id') && ns == 'cefr';
      final id = detailed && changedDetail
          ? 'changed-A1'
          : ns == 'cefr'
              ? 'A1'
              : ns == 'expanded_cefr'
                  ? 'CEFR_A1'
                  : ns;
      final detailWords = [
        ...words[ns]!,
        if (detailed && duplicateDetail) words[ns]!.first,
      ];
      response = [
        {
          'id': 'lesson-$ns',
          'title': title,
          'course_id': 'course-$ns',
          'order_index': 0,
          if (q['select']!.contains('content'))
            'content': jsonEncode({
              'format': 'studydeck.catalog.lesson.v1',
              'kind': 'vocabulary_topic',
              'external_id': id,
              'vocabulary_bindings': [
                for (final id in detailWords)
                  {'original_id': id, 'vocabulary_id': 'v-$id'}
              ],
              'payload': {
                'id': id,
                'title': title,
                'words': [for (final id in detailWords) _word(id)],
              },
            }),
        }
      ];
    }
    return http.Response(jsonEncode(response), 200,
        request: request,
        headers: {'content-type': 'application/json; charset=utf-8'});
  }));

  CloudLearningCatalog catalog() => CloudLearningCatalog(client: client);
}

Future<void> _seedPrivate(List<Map<String, dynamic>> words) async {
  final storage = UserScopedStorage();
  await storage.run(() async => (await storage.open()).setString(
      'studydeck_custom_flashcards_v1',
      jsonEncode([
        for (final word in words)
          {...word, 'level': 'PERSONAL', 'custom_deck_id': 'private-fixture'}
      ])));
}

Future<void> _settle(WidgetTester tester) async {
  // SDK JSON decoding uses the real event loop even with MockClient.
  // Bound the wait rather than spending Flutter's default 10 minutes.
  for (var i = 0; i < 100; i++) {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 100));
    if (i >= 8 &&
        find.byType(CircularProgressIndicator).evaluate().isEmpty &&
        find.text('Đang kiểm tra nguồn học…').evaluate().isEmpty &&
        !tester.binding.hasScheduledFrame) {
      break;
    }
  }
  expect(find.byType(CircularProgressIndicator), findsNothing);
  expect(find.text('Đang kiểm tra nguồn học…'), findsNothing);
  await tester.pumpAndSettle(
    const Duration(milliseconds: 100),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 3),
  );
}

Future<void> _waitReview(WidgetTester tester, Completer<void> started) async {
  for (var i = 0; i < 120 && !started.isCompleted; i++) {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)));
    await tester.pump(const Duration(milliseconds: 25));
  }
  expect(started.isCompleted, isTrue);
}

void main() {
  late FlashcardProgressService progress;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('favorite-owner');
    progress = FlashcardProgressService();
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  test('Current review gates, blocked-source collisions and private stars',
      () async {
    final f = _FavoriteCatalogFixture();
    addTearDown(f.client.dispose);
    final sampleIds = ReadingSampleWords.words.map((word) => word.id);
    final ids = {1, 3, 4, 5, 6, 7, 8, ...sampleIds};
    await _seedPrivate([
      _word(4, 'Colliding Open'),
      _word(5, 'Colliding expansion'),
      _word(7, 'Private seven'),
      _word(8, 'Private duplicate A'),
      _word(8, 'Private duplicate B'),
      for (final id in sampleIds) _word(id, 'Colliding sample $id'),
    ]);
    for (final id in ids) {
      await progress.toggleFavoriteWordId(id);
    }
    await progress.saveCardStats('FAVORITES', {
      1: CardLearningStat(wordId: 1, deckId: 'FAVORITES', incorrectCount: 2)
    });
    final before =
        (await progress.getCardStats('FAVORITES'))[1]!.toJson();
    final resolver = FavoriteWordsResolver(
        progress, UserScope.instance.capture(), catalogFactory: f.catalog);

    Future<Set<int>> resolved() async =>
        (await resolver.resolve(ids)).map((m) => m.word.id).toSet();

    expect(await resolved(), {1, 3, 7});
    expect(f.hydrated.toSet(), {'cefr', 'ielts_legacy', 'expanded_cefr'});
    f.reviews[2] = 'pending'; // Approved requested word, pending sibling.
    expect(await resolved(), {3, 7});
    f.reviews[2] = 'approved';
    f.reviews[1] = 'rejected'; // Source flag still says approved.
    expect(await resolved(), {3, 7});
    f.reviews[1] = 'approved';
    expect(await resolved(), {1, 3, 7});

    // The exact detail may have changed since the bulk ID index was read.
    f.changedDetail = true;
    await expectLater(resolved(), throwsFormatException);
    f.changedDetail = false;
    f.duplicateDetail = true;
    await expectLater(resolved(), throwsFormatException);
    f.duplicateDetail = false;

    // Unknown optional index must not substitute a colliding private card.
    f.failNamespace = 'expanded_topic';
    await expectLater(resolved(), throwsA(isA<PostgrestException>()));
    f.failNamespace = null;
    expect(await resolved(), {1, 3, 7});
    expect(await progress.getFavoriteWordIds(), ids);
    expect((await progress.getCardStats('FAVORITES'))[1]!.toJson(), before);
    expect(await progress.getDeckProgress('FAVORITES'), isNull);
  }, skip: !CloudLearningCatalog.enabled);


  test('Approved expansion stars open by exact source; revocation preserves IDs',
      () async {
    final f = _FavoriteCatalogFixture();
    addTearDown(f.client.dispose);
    f.words['expanded_topic'] = [5, 9];
    f.reviews.addAll({4: 'approved', 5: 'approved', 6: 'approved', 9: 'approved'});
    for (final id in [4, 5, 6]) {
      await progress.toggleFavoriteWordId(id);
    }
    final resolver = FavoriteWordsResolver(
        progress, UserScope.instance.capture(), catalogFactory: f.catalog);

    Future<Map<int, String>> resolved() async => {
      for (final match in await resolver.resolve({4, 5, 6}))
        match.word.id: match.source,
    };
    expect(await resolved(), {
      4: 'ieltsOpen:lesson-ielts_open:ielts_open',
      5: 'expandedTopic:lesson-expanded_topic:expanded_topic',
      6: 'expandedCefr:lesson-expanded_cefr:CEFR_A1',
    });
    f.reviews[9] = 'pending';
    expect((await resolved()).keys.toSet(), {4, 6}); // Whole source locked.
    f.reviews[9] = 'approved';
    f.reviews.remove(5); // Missing current review never uses raw source flag.
    expect((await resolved()).keys.toSet(), {4, 6});
    f.reviews[5] = 'rejected';
    expect((await resolved()).keys.toSet(), {4, 6});
    f.reviews[5] = 'approved';
    expect((await resolved()).keys.toSet(), {4, 5, 6});
    expect(await progress.getFavoriteWordIds(), {4, 5, 6});
    expect(await progress.getDeckProgress('FAVORITES'), isNull);
  }, skip: !CloudLearningCatalog.enabled);

  test('Bundled topics retain valid private cards and reject ambiguous IDs',
      () async {
    await _seedPrivate([
      _word(1, 'Conflicting private'),
      _word(7, 'Private seven'),
    ]);
    final resolver = FavoriteWordsResolver(
        progress, UserScope.instance.capture(), loadLocalCatalog: () async => [
              {
                'id': 'base',
                'words': [_word(1), _word(3)],
              },
              {
                'id': 'pending',
                'words': [
                  _word(4),
                  {..._word(5), 'review_status': 'pending'},
                ],
              },
            ]);
    final matches = await resolver.resolve({1, 3, 4, 7});
    expect(matches.map((m) => m.word.id), [3, 7]);
    expect(matches.last.word.title, 'Private seven');
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('Favorites private payload cannot mount under new owner at $width',
        (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
              const MethodChannel('flutter_tts'), (_) async => 1);
      addTearDown(() => TestDefaultBinaryMessengerBinding.instance
          .defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('flutter_tts'), null));
      final f = _FavoriteCatalogFixture();
      await tester.runAsync(() async => f.client);
      addTearDown(f.client.dispose);
      await _seedPrivate([_word(7, 'Private seven')]);
      await progress.toggleFavoriteWordId(7);
      final aLease = UserScope.instance.capture();
      final prefs = await SharedPreferences.getInstance();
      final aKey = UserScopedStorage().namespace!;
      final router = GoRouter(
        initialLocation: '/profile/favorites',
        routes: [
          GoRoute(
              path: '/profile/favorites',
              builder: (_, __) => FavoriteWordsScreen(catalogFactory: f.catalog)),
          userRoutes.whereType<GoRoute>().singleWhere(
              (route) => route.path == '/flashcard-review'),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
          theme: AppTheme.lightTheme, routerConfig: router));
      await _settle(tester);
      expect(find.text('Private seven'), findsOneWidget);
      await tester.tap(find.text('Private seven'));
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
      UserScope.instance.selectForTesting('other-favorite-owner');
      expect(aLease.isCurrent, isFalse);
      final bKey = UserScopedStorage().namespace!;
      final beforeB = prefs.getString(bKey);
      expect(await FlashcardProgressService().getDeckProgress('FAVORITES'), isNull);
      await _settle(tester);
      expect(prefs.getString(aKey), beforeA);
      expect(prefs.getString(bKey), beforeB);
      expect(await FlashcardProgressService().getDeckProgress('FAVORITES'), isNull);
      expect(find.byType(FlashcardReviewScreen), findsNothing);
      expect(find.text('Không thể tải bộ thẻ'), findsOneWidget);
      expect(find.text('Private seven'), findsNothing);
      expect(find.text('Thử lại'), findsNothing);
      expect(tester.takeException(), isNull);
    }, skip: !CloudLearningCatalog.enabled);

    testWidgets('Favorites rechecks opening and preserves stars at $width dp',
        (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      final f = _FavoriteCatalogFixture();
      // Start the SDK JSON-decode isolate in the real event loop, as the
      // existing app navigation fixture does in setUpAll.
      await tester.runAsync(() async => f.client);
      addTearDown(f.client.dispose);
      await _seedPrivate([_word(7, 'Private seven')]);
      for (final id in [1, 3, 7]) {
        await progress.toggleFavoriteWordId(id);
      }
      var opened = 0;
      List<EduWord>? routed;
      final router = GoRouter(
        initialLocation: '/profile/favorites',
        routes: [
          GoRoute(
              path: '/profile/favorites',
              builder: (_, __) => FavoriteWordsScreen(catalogFactory: f.catalog)),
          GoRoute(
            path: '/other',
            builder: (_, __) => const Scaffold(body: Text('Other route')),
          ),
          GoRoute(
            path: '/flashcard-review',
            builder: (_, state) {
              opened++;
              final args = state.extra! as Map;
              expect(args['level'], 'FAVORITES');
              expect(args['mode'], 'study');
              routed = args['customWords'] as List<EduWord>;
              return const Scaffold(body: Text('Review route'));
            },
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await _settle(tester);
      expect(find.text('Word 1'), findsOneWidget);
      expect(find.text('Word 3'), findsOneWidget);
      expect(find.text('Private seven'), findsOneWidget);

      await tester.tap(find.text('Private seven'));
      await _settle(tester);
      expect(find.text('Review route'), findsOneWidget);
      expect(routed!.single.id, 7);
      expect(opened, 1);
      router.pop();
      await _settle(tester);
      expect(find.text('Word 1'), findsOneWidget);

      // This already-rendered word cannot bypass a new owner revocation.
      f.reviews[1] = 'rejected';
      await tester.tap(find.text('Word 1'));
      await _settle(tester);
      expect(find.text('Review route'), findsNothing);
      expect(opened, 1);
      expect(find.text('Word 1'), findsNothing);
      expect(find.textContaining('1 từ đã lưu chưa xác nhận'), findsOneWidget);
      expect(await progress.getFavoriteWordIds(), {1, 3, 7});
      expect(await progress.getCardStats('FAVORITES'), isEmpty);
      expect(await progress.getDeckProgress('FAVORITES'), isNull);

      f.reviews[1] = 'approved';
      final retry = find.text('Tải lại danh sách');
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await _settle(tester);
      expect(find.text('Word 1'), findsOneWidget);
      await tester.tap(find.text('Word 1'));
      await _settle(tester);
      expect(find.text('Review route'), findsOneWidget);
      expect(routed!.single.id, 1);
      expect(opened, 2);
      router.pop();
      await _settle(tester);

      // Explicit user unstar remains an individual action.
      await tester.tap(find.byTooltip('Bỏ yêu thích Word 3'));
      await _settle(tester);
      expect(await progress.getFavoriteWordIds(), {1, 7});

      if (width == 390) {
        // Pushing another route keeps this screen mounted. Its delayed
        // response must not navigate on top of the user's new route.
        final leavingHold = Completer<void>();
        addTearDown(() {
          if (!leavingHold.isCompleted) leavingHold.complete();
        });
        f.reviewHold = leavingHold;
        f.reviewStarted = Completer<void>();
        await tester.tap(find.text('Word 1'));
        await tester.pump();
        await _waitReview(tester, f.reviewStarted!);
        unawaited(router.push<void>('/other'));
        await _settle(tester);
        expect(find.text('Other route'), findsOneWidget);
        leavingHold.complete();
        await _settle(tester);
        expect(opened, 2);
        expect(find.text('Other route'), findsOneWidget);
        router.pop();
        await _settle(tester);
        expect(find.text('Word 1'), findsOneWidget);

        final hold = Completer<void>();
        addTearDown(() {
          if (!hold.isCompleted) hold.complete();
        });
        f.reviewHold = hold;
        f.reviewStarted = Completer<void>();
        await tester.tap(find.text('Word 1'));
        await tester.pump();
        // Drive the mocked asynchronous request until its exact review step.
        await _waitReview(tester, f.reviewStarted!);
        UserScope.instance.selectForTesting('another-owner');
        await tester.pump();
        hold.complete();
        await _settle(tester);
        expect(opened, 2);
        expect(find.text('Review route'), findsNothing);
        expect(find.text('Word 1'), findsNothing);
        expect(await FlashcardProgressService().getFavoriteWordIds(), isEmpty);
        UserScope.instance.selectForTesting('favorite-owner');
        expect(await FlashcardProgressService().getFavoriteWordIds(), {1, 7});
      }
      expect(tester.takeException(), isNull);
    }, skip: !CloudLearningCatalog.enabled);
  }
}
