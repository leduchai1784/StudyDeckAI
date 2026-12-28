import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/routes/study_time_tracking.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/flashcard/screens/flashcard_review_screen.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_study_card.dart';
import 'package:studydeck_ai/features/flashcard/screens/ielts_vocabulary_practice_screen.dart';
import 'package:studydeck_ai/services/vocabulary_practice_score_repository.dart';
import 'package:studydeck_ai/features/learning/screens/ielts_topic_screen.dart';
import 'package:studydeck_ai/features/learning/screens/vocabulary_topic_loader.dart';
import 'package:studydeck_ai/features/learning/widgets/vocabulary_catalog_browser.dart';
import 'package:studydeck_ai/features/learning/topic_flashcard_entry.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/models/vocabulary_catalog.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';

class _IeltsTopicsFixture extends CloudLearningCatalog {
  bool revoked = false;
  bool fail = false;
  int detailCalls = 0;
  Completer<Map<String, dynamic>>? detailHold;

  @override
  Future<VocabularyCatalogPage> vocabularyPage(
    VocabularyCollection collection, {
    int offset = 0,
  }) async =>
      VocabularyCatalogPage(
        items: [
          for (var i = 0; i < 2; i++)
            VocabularyTopicSummary(
              collection: collection,
              courseId: 'test-course',
              lessonId: 'test-lesson-$i',
              title: i == 0 ? 'Môi trường' : 'Chủ đề chỉ xem',
              orderIndex: i,
              releaseDescription: 'fixture',
            ),
        ],
        totalTopics: 2,
        nextOffset: null,
        releaseDescription: 'fixture',
      );

  @override
  Future<Map<String, dynamic>> vocabularyTopic(
    VocabularyTopicSummary summary,
  ) async {
    detailCalls++;
    if (fail) throw StateError('Catalog unavailable');
    if (detailHold != null) {
      final hold = detailHold!;
      detailHold = null;
      return hold.future;
    }
    return topic(summary);
  }

  Map<String, dynamic> topic(VocabularyTopicSummary summary) {
    final approved = !revoked && summary.orderIndex == 0;
    return {
      'id': 'IELTS_FIXTURE_${summary.orderIndex}',
      'title': summary.title,
      'catalog_owner_approved': approved,
      'catalog_preview': !approved,
      'catalog_collection': summary.collection.name,
      'catalog_lesson_id': summary.lessonId,
      'words': [
        for (var i = 0; i < 2; i++)
          {
            'id': 100 + i,
            'title': 'fixture-term-$i',
            'viword': 'nghĩa từ $i',
            'review_status': approved ? 'approved' : 'pending',
          },
      ],
    };
  }
}

// Synthetic reviewed payload for direct interaction/layout fixtures. A
// fresh current lease on a raw list no longer constitutes source proof.
Map<String, Object> fixtureVocabularyLaunch(String deckId, List<EduWord> words) {
  final lease = UserScope.instance.capture();
  final launch = bindReviewedVocabularyTopic({
    'id': deckId,
    'catalog_preview': false,
    'words': words.map((word) => word.toJson()).toList(),
  }, lease);
  return {
    'customWords': words,
    'sourceLease': lease,
    'reviewedVocabularyLaunch': launch,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    // This catalog/navigation fixture mocks only native device speech. The
    // independent bundled-word tests exercise the real asset bank and player.
    SharedPreferences.setMockInitialValues({'studydeck_word_audio_source_v1':'device'});
    UserScope.instance.selectForTesting('catalog-study-fixture');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (
      call,
    ) async {
      if (call.method == 'getEngines') return ['com.google.android.tts'];
      if (call.method == 'getDefaultEngine') return 'com.google.android.tts';
      return 1;
    });
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  for (final deck in ['A1', 'IELTS_ENVIRONMENT']) {
    testWidgets(
      '$deck opens existing flip cards with selected words and resumes',
      (tester) async {
        await tester.runAsync(
          () => FlashcardProgressService().saveDeckProgress(
            UserDeckProgress(
              deckId: deck,
              totalCards: 2,
              completedCards: 1,
              status: DeckStatus.inProgress,
              lastStudiedIndex: 1,
            ),
          ),
        );
        final topic = <String, dynamic>{
          'id': deck,
          'title': deck == 'A1' ? 'CEFR A1' : 'Environment',
          'catalog_preview': false,
          'catalog_owner_approved': true,
          'catalog_collection': deck == 'A1' ? 'cefr' : 'expandedTopic',
          'words': [
            for (var i = 0; i < 2; i++)
              {
                'id': 100 + i,
                'title': 'fixture-card-$i',
                'viword': 'nghĩa thẻ $i',
                'description': 'Definition $i',
                'part_of_speech': 'noun',
                'transcription': '/test/',
                'example': 'Example $i',
                'review_status': 'approved',
                'level': deck,
              },
          ],
        };
        final timeObserver = StudyTimeNavigatorObserver();
        final router = GoRouter(
          observers: [timeObserver],
          routes: [
            GoRoute(
              path: '/',
              builder: (_, __) => IeltsTopicScreen(topic: topic),
            ),
            userRoutes.whereType<GoRoute>().singleWhere(
                  (route) => route.path == '/flashcard-review',
                ),
          ],
        );
        await tester.pumpWidget(
          MaterialApp.router(
            routerConfig: router,
            theme: AppTheme.lightTheme,
            // Production phases need the inherited tracker scope, not just a
            // NavigatorObserver attached to static route names. This fixture
            // checks route activity only and gives no measured time.
            builder: (_, child) => StudyTimeTracking(
              active: timeObserver.active,
              observer: timeObserver,
              meter: StudyTimeMeter(
                elapsedMilliseconds: () => 0,
                wallNow: () => DateTime(2026, 12, 24, 9),
              ),
              child: child!,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Học bộ thẻ'), findsOneWidget);
        // This detail already displays actual vocabulary material.
        expect(timeObserver.active.value, isTrue);
        await tester.tap(find.text('Học bộ thẻ'));
        await tester.pumpAndSettle();
        final screen = tester.widget<FlashcardReviewScreen>(
          find.byType(FlashcardReviewScreen),
        );
        expect(screen.level, deck);
        expect(timeObserver.active.value, isTrue);
        expect(screen.ieltsPractice, deck == 'IELTS_ENVIRONMENT');
        // Legacy generic routes retain previous controls; IELTS uses the
        // same truthful binary recall actions as approved CEFR practice.
        expect(screen.cefrPractice, isFalse);
        for (final label in ['Lặp lại', 'Khó', 'Tốt', 'Dễ']) {
          expect(find.text(label), deck == 'IELTS_ENVIRONMENT'
              ? findsNothing : findsOneWidget);
        }
        expect(find.byTooltip(topic['title'] as String), findsOneWidget);
        expect(find.textContaining('Từ vựng - '), findsNothing);
        expect(screen.customWords!.map((w) => w.id), [100, 101]);
        expect(screen.startIndex, 1);
        expect(find.byType(FlashcardStudyCard), findsOneWidget);
        expect(find.text('fixture-card-1'), findsOneWidget);
        await tester.tap(find.byType(FlashcardStudyCard));
        await tester.pumpAndSettle();
        expect(find.text('nghĩa thẻ 1'), findsOneWidget);
        expect(tester.takeException(), isNull);
        if (deck == 'IELTS_ENVIRONMENT') {
          await tester.tap(find.text('Đổi chế độ'));
          await tester.pumpAndSettle();
          expect(timeObserver.active.value, isFalse);
          expect(find.textContaining('Card Blast'), findsNothing);
          await tester.ensureVisible(find.text('Quiz trắc nghiệm'));
          expect(find.text('2–4 đáp án'), findsOneWidget);
          await tester.tap(find.text('Quiz trắc nghiệm'));
          await tester.pumpAndSettle();
          final start = find.text('Bắt đầu với Quiz trắc nghiệm');
          await tester.ensureVisible(start);
          await tester.tap(start);
          await tester.pumpAndSettle();
          expect(find.byType(IeltsVocabularyPracticeScreen), findsOneWidget);
          expect(timeObserver.active.value, isTrue);
          expect(tester.widget<IeltsVocabularyPracticeScreen>(find.byType(IeltsVocabularyPracticeScreen)).deckId, deck);
          // Opening a route alone has no score.
          final before = await tester.runAsync(() =>
              VocabularyPracticeScoreRepository().readHistory(VocabularyPracticeKind.ielts));
          expect(before, isEmpty);
          for (var i = 0; i < 2; i++) {
            final correctId = find.text('fixture-card-0').evaluate().isNotEmpty ? 0 : 1;
            final choice = find.text('nghĩa thẻ $correctId');
            await tester.ensureVisible(choice);
            await tester.tap(choice);
            await tester.pumpAndSettle();
            final submit = find.text('Nộp đáp án');
            await tester.ensureVisible(submit);
            await tester.tap(submit);
            await tester.pumpAndSettle();
            final advance = find.text(i == 0 ? 'Tiếp tục' : 'Tổng kết');
            await tester.ensureVisible(advance);
            await tester.tap(advance);
            await tester.pumpAndSettle();
          }
          expect(find.text('Đúng 2 / 2'), findsOneWidget);
          final after = await tester.runAsync(() =>
              VocabularyPracticeScoreRepository().readHistory(VocabularyPracticeKind.ielts));
          expect(after!.single.deckId, deck);
          expect(after.single.correct, 2);
          Navigator.of(
            tester.element(find.byType(IeltsVocabularyPracticeScreen)),
          ).pop();
          await tester.pumpAndSettle();
          expect(find.byType(FlashcardStudyCard), findsOneWidget);
          expect(timeObserver.active.value, isTrue);
          final progress = await tester.runAsync(
            () => FlashcardProgressService().getDeckProgress(deck),
          );
          expect(progress!.completedCards, 1);
          expect(progress.lastStudiedIndex, 1);
        }
        router.pop();
        await tester.pumpAndSettle();
        // Back to the visible vocabulary detail, not the catalog list.
        expect(timeObserver.active.value, isTrue);
        expect(find.text('Học bộ thẻ'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        router.dispose();
        timeObserver.active.dispose();
        timeObserver.revision.dispose();
      },
    );
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('IELTS topic opens approved deck directly and rechecks approval on return at ${width.toInt()}dp',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 880);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      const deckId = 'IELTS_FIXTURE_0';
      await tester.runAsync(() async {
        final progress = FlashcardProgressService();
        await progress.updateCardAnswer(deckId, 101, true);
        await progress.updateCardAnswer(deckId, 999, true);
        await progress.saveDeckCheckpoint(
          deckId,
          wordIds: [100, 101],
          index: 1,
        );
      });
      final fixture = _IeltsTopicsFixture();
      Object? reviewArguments;
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => Scaffold(
            body: VocabularyCatalogBrowser(cefr: false, catalog: fixture),
          ),
        ),
        GoRoute(
          path: '/ielts-topic',
          builder: (_, state) => VocabularyTopicLoader(
            summary: state.extra! as VocabularyTopicSummary,
            catalog: fixture,
          ),
        ),
        GoRoute(
          path: '/flashcard-review',
          builder: (_, state) {
            reviewArguments = state.extra;
            return const Scaffold(body: Text('Phiên bộ thẻ'));
          },
        ),
      ]);
      await tester.pumpWidget(
        MaterialApp.router(routerConfig: router, theme: AppTheme.lightTheme),
      );
      await tester.pumpAndSettle();
      expect(find.text('1/2 từ đã học'), findsOneWidget);
      expect(find.text('Chỉ xem trước'), findsOneWidget);
      expect(find.text('Học bộ thẻ'), findsNothing);
      expect(tester.takeException(), isNull);

      // A playable topic opens its deck directly from one catalogue tap.
      final beforeStudy = fixture.detailCalls;
      await tester.tap(find.text('Môi trường'));
      await tester.pumpAndSettle();
      expect(fixture.detailCalls, greaterThan(beforeStudy));
      expect(find.text('Phiên bộ thẻ'), findsOneWidget);
      expect(find.text('Học bộ thẻ'), findsNothing);
      expect(find.text('fixture-term-0'), findsNothing);
      final args = reviewArguments! as Map<String, dynamic>;
      expect(args['level'], deckId);
      expect(args['ieltsPractice'], true);
      expect(args['cefrPractice'], isNull);
      expect(args['startIndex'], 1);
      expect((args['customWords'] as List).map((w) => w.id), [100, 101]);

      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('Môi trường'), findsOneWidget);
      expect(find.text('Phiên bộ thẻ'), findsNothing);
      expect(find.text('Học bộ thẻ'), findsNothing);
      // A later tap must re-read approval rather than using the old deck.
      fixture.revoked = true;
      reviewArguments = null;
      final beforeRevoked = fixture.detailCalls;
      await tester.tap(find.text('Môi trường'));
      await tester.pumpAndSettle();
      expect(fixture.detailCalls, greaterThan(beforeRevoked));
      expect(reviewArguments, isNull);
      expect(find.text('Phiên bộ thẻ'), findsNothing);
      expect(find.text('fixture-term-0'), findsNothing);
      expect(find.text('Chủ đề chưa mở luyện tập.'), findsOneWidget);
      expect(find.text('Học bộ thẻ'), findsNothing);
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('Chỉ xem trước'), findsWidgets);
      expect(find.text('Học bộ thẻ'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      router.dispose();
    });
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('Approved IELTS entrance opens the real deck in one tap $width dark=$dark', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.reset);
        final fixture = _IeltsTopicsFixture();
        final router = GoRouter(routes: [
          GoRoute(path: '/', builder: (_, __) => Scaffold(
            body: VocabularyCatalogBrowser(cefr: false, catalog: fixture),
          )),
          GoRoute(path: '/ielts-topic', builder: (_, state) => VocabularyTopicLoader(
            summary: state.extra! as VocabularyTopicSummary, catalog: fixture,
          )),
          userRoutes.whereType<GoRoute>().singleWhere((route) => route.path == '/flashcard-review'),
        ]);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
        ));
        await tester.pumpAndSettle();
        final title = find.text('Môi trường');
        await tester.ensureVisible(title);
        final point = tester.getCenter(title);
        await tester.tapAt(point);
        await tester.tapAt(point);
        await tester.pumpAndSettle();
        expect(find.byType(FlashcardReviewScreen), findsOneWidget);
        expect(find.byType(IeltsTopicScreen), findsNothing);
        expect(find.text('Học bộ thẻ'), findsNothing);
        final deck = tester.widget<FlashcardReviewScreen>(find.byType(FlashcardReviewScreen));
        expect(deck.ieltsPractice, isTrue);
        expect(deck.cefrPractice, isFalse);
        expect(deck.level, 'IELTS_FIXTURE_0');
        expect(deck.customWords!.map((word) => word.id), [100, 101]);
        expect(deck.sourceLease?.owner, 'catalog-study-fixture');
        expect(deck.sourceLease?.isCurrent, isTrue);
        expect(find.text('Đổi chế độ'), findsOneWidget);
        expect(find.byType(FlashcardStudyCard), findsOneWidget);
        final remember = find.text('Đã nhớ');
        await tester.ensureVisible(remember);
        await tester.tap(remember);
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(VocabularyCatalogBrowser), findsOneWidget);
        expect(find.text('1/2 từ đã học'), findsOneWidget);
        expect(find.byType(VocabularyTopicLoader), findsNothing);
        expect(find.byType(FlashcardReviewScreen), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('CEFR binary recall has no duplicate schedule controls at $width',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
      addTearDown(tester.view.reset);
      final words = [
        for (var i = 0; i < 2; i++)
          EduWord.fromJson({
            'id': 100 + i,
            'title': 'fixture-card-$i',
            'viword': 'nghĩa thẻ $i',
            'level': 'A1',
          }),
      ];
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: TextButton(
              onPressed: () => context.push('/flashcard-review', extra: {
                'level': 'A1',
                'levelTitle': 'CEFR A1',
                ...fixtureVocabularyLaunch('A1', words),
                'cefrPractice': true,
              }),
              child: const Text('Mở bộ thẻ'),
            ),
          ),
        ),
        userRoutes.whereType<GoRoute>().singleWhere(
              (route) => route.path == '/flashcard-review',
            ),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(width == 320 ? 1.5 : 1)),
          child: child!,
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mở bộ thẻ'));
      await tester.pumpAndSettle();
      expect(tester.widget<FlashcardReviewScreen>(
          find.byType(FlashcardReviewScreen)).cefrPractice, isTrue);
      expect(find.text('Chưa nhớ').hitTestable(), findsOneWidget);
      expect(find.text('Đã nhớ').hitTestable(), findsOneWidget);
      for (final label in [
        'Lặp lại', 'Khó', 'Tốt', 'Dễ', '< 1 ngày', '3 ngày', '5 ngày', '8 ngày'
      ]) {
        expect(find.text(label), findsNothing, reason: 'Binary recall: $label');
      }
      final before = await tester.runAsync(
          () => FlashcardProgressService().getCardStats('A1'));
      expect(before, isEmpty);
      await tester.tap(find.text('Chưa nhớ'));
      await tester.pumpAndSettle();
      final missed = await tester.runAsync(
          () => FlashcardProgressService().getCardStats('A1'));
      expect(missed!.keys, [100]);
      expect(missed[100]!.isMastered, isFalse);
      expect(find.text('Đang xem 2/2'), findsOneWidget);
      await tester.tap(find.text('Đã nhớ'));
      await tester.pumpAndSettle();
      expect(find.text('Hoàn thành lượt học'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
      final after = await tester.runAsync(
          () => FlashcardProgressService().getCardStats('A1'));
      expect(after!.keys.toSet(), {100, 101});
      expect(after[100]!.isMastered, isFalse);
      expect(after[101]!.isMastered, isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  Future<void> openCefrRound(WidgetTester tester, {int startIndex = 0}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1280);
    addTearDown(tester.view.reset);
    final words = [
      EduWord.fromJson({'id': 100, 'title': 'apple', 'viword': 'quả táo', 'level': 'A1'}),
      EduWord.fromJson({'id': 101, 'title': 'book', 'viword': 'quyển sách', 'level': 'A1'}),
    ];
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (context, _) => Scaffold(
          body: TextButton(
            onPressed: () => context.push('/flashcard-review', extra: {
              'level': 'A1',
              'levelTitle': 'CEFR A1',
              'startIndex': startIndex,
              ...fixtureVocabularyLaunch('A1', words),
              'cefrPractice': true,
            }),
            child: const Text('Mở bộ thẻ'),
          ),
        ),
      ),
      userRoutes.whereType<GoRoute>().singleWhere(
        (route) => route.path == '/flashcard-review',
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: AppTheme.lightTheme,
      routerConfig: router,
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mở bộ thẻ'));
    await tester.pumpAndSettle();
  }

  Future<void> tapRound(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('CEFR repeated recall counts each word once and restart resets evidence',
      (tester) async {
    await openCefrRound(tester);
    await tapRound(tester, find.text('Đã nhớ'));
    await tapRound(tester, find.widgetWithIcon(IconButton, AppIcons.back));
    await tapRound(tester, find.text('Đã nhớ'));
    await tapRound(tester, find.text('Đã nhớ'));
    expect(find.text('Hoàn thành lượt học'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('150%'), findsNothing);
    expect(find.text('2/2 từ đã ôn trong lượt'), findsOneWidget);
    await tapRound(tester, find.text('Học lại'));
    await tapRound(tester, find.text('Đã nhớ'));
    await tapRound(tester, find.widgetWithIcon(IconButton, AppIcons.back));
    await tapRound(tester, find.text('Chưa nhớ'));
    await tapRound(tester, find.text('Đã nhớ'));
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('2/2 từ đã ôn trong lượt'), findsOneWidget);
    expect(find.text('Ôn lại 1 từ chưa nhớ'), findsOneWidget);
    final stats = await tester.runAsync(
        () => FlashcardProgressService().getCardStats('A1'));
    expect(stats!.keys.toSet(), {100, 101});
    expect(stats[100]!.isMastered, isFalse);
    expect(stats[101]!.isMastered, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('CEFR resumed round does not claim prior reviewed cards as this round',
      (tester) async {
    await tester.runAsync(() => FlashcardProgressService()
        .updateCardAnswer('A1', 100, true));
    await openCefrRound(tester, startIndex: 1);
    expect(find.text('Đang xem 2/2'), findsOneWidget);
    await tapRound(tester, find.text('Đã nhớ'));
    expect(find.text('Hoàn thành lượt học'), findsOneWidget);
    expect(find.text('1/2 từ đã ôn trong lượt'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    final stats = await tester.runAsync(
        () => FlashcardProgressService().getCardStats('A1'));
    expect(stats!.keys.toSet(), {100, 101});
    expect(stats.values.every((stat) => stat.isMastered), isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('CEFR switching from recall to typing reports modes without aggregate score',
      (tester) async {
    await openCefrRound(tester);
    await tapRound(tester, find.text('Đã nhớ'));
    await tapRound(tester, find.text('Đổi chế độ'));
    await tapRound(tester, find.text('Gõ từ'));
    final start = find.text('Bắt đầu với Gõ từ');
    await tester.ensureVisible(start);
    await tester.tap(start);
    // Typing has a repeating cursor until an actual answer is checked.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'book');
    await tester.pump();
    await tester.tap(find.text('Kiểm tra'));
    await tester.pumpAndSettle();
    await tapRound(tester, find.text('Tiếp tục'));
    expect(find.text('Hoàn thành lượt học'), findsOneWidget);
    expect(find.text('2/2 từ đã ôn trong lượt'), findsOneWidget);
    expect(find.text('Thẻ ghi nhớ'), findsOneWidget);
    expect(find.text('Đã nhớ 1/1'), findsOneWidget);
    expect(find.text('Gõ từ'), findsOneWidget);
    expect(find.text('Đúng 1/1'), findsOneWidget);
    expect(find.text('100%'), findsNothing);
    expect(find.text('Tỷ lệ đã nhớ'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('IELTS binary recall has no duplicate schedule controls at $width',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
      addTearDown(tester.view.reset);
      final words = [
        for (var i = 0; i < 2; i++)
          EduWord.fromJson({
            'id': 100 + i,
            'title': 'fixture-card-$i',
            'viword': 'nghĩa thẻ $i',
            'level': 'IELTS_ENVIRONMENT',
          }),
      ];
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: TextButton(
              onPressed: () => context.push('/flashcard-review', extra: {
                'level': 'IELTS_ENVIRONMENT',
                'levelTitle': 'Environment',
                ...fixtureVocabularyLaunch('IELTS_ENVIRONMENT', words),
                'ieltsPractice': true,
              }),
              child: const Text('Mở bộ thẻ'),
            ),
          ),
        ),
        userRoutes.whereType<GoRoute>().singleWhere(
              (route) => route.path == '/flashcard-review',
            ),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(width == 320 ? 1.5 : 1)),
          child: child!,
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mở bộ thẻ'));
      await tester.pumpAndSettle();
      expect(tester.widget<FlashcardReviewScreen>(
          find.byType(FlashcardReviewScreen)).ieltsPractice, isTrue);
      expect(find.text('Chưa nhớ').hitTestable(), findsOneWidget);
      expect(find.text('Đã nhớ').hitTestable(), findsOneWidget);
      for (final label in [
        'Lặp lại', 'Khó', 'Tốt', 'Dễ', '< 1 ngày', '3 ngày', '5 ngày', '8 ngày'
      ]) {
        expect(find.text(label), findsNothing, reason: 'Binary recall: $label');
      }
      final before = await tester.runAsync(
          () => FlashcardProgressService().getCardStats('IELTS_ENVIRONMENT'));
      expect(before, isEmpty);
      await tester.tap(find.text('Chưa nhớ'));
      await tester.pumpAndSettle();
      final missed = await tester.runAsync(
          () => FlashcardProgressService().getCardStats('IELTS_ENVIRONMENT'));
      expect(missed!.keys, [100]);
      expect(missed[100]!.isMastered, isFalse);
      expect(find.text('Đang xem 2/2'), findsOneWidget);
      await tester.tap(find.text('Đã nhớ'));
      await tester.pumpAndSettle();
      expect(find.text('Hoàn thành lượt học'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
      final after = await tester.runAsync(
          () => FlashcardProgressService().getCardStats('IELTS_ENVIRONMENT'));
      expect(after!.keys.toSet(), {100, 101});
      expect(after[100]!.isMastered, isFalse);
      expect(after[101]!.isMastered, isTrue);
      final history = await tester.runAsync(() => VocabularyPracticeScoreRepository()
          .readHistory(VocabularyPracticeKind.ielts));
      expect(history, isEmpty, reason: 'Recall must not create a quiz receipt');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  Future<void> openIeltsRound(WidgetTester tester, {int startIndex = 0}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1280);
    addTearDown(tester.view.reset);
    final words = [
      EduWord.fromJson({'id': 100, 'title': 'apple', 'viword': 'quả táo', 'level': 'IELTS_ENVIRONMENT'}),
      EduWord.fromJson({'id': 101, 'title': 'book', 'viword': 'quyển sách', 'level': 'IELTS_ENVIRONMENT'}),
    ];
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (context, _) => Scaffold(
          body: TextButton(
            onPressed: () => context.push('/flashcard-review', extra: {
              'level': 'IELTS_ENVIRONMENT',
              'levelTitle': 'Environment',
              'startIndex': startIndex,
              ...fixtureVocabularyLaunch('IELTS_ENVIRONMENT', words),
              'ieltsPractice': true,
            }),
            child: const Text('Mở bộ thẻ'),
          ),
        ),
      ),
      userRoutes.whereType<GoRoute>().singleWhere(
        (route) => route.path == '/flashcard-review',
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: AppTheme.lightTheme,
      routerConfig: router,
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mở bộ thẻ'));
    await tester.pumpAndSettle();
  }

  testWidgets('IELTS repeated recall counts each word once and restart resets evidence',
      (tester) async {
    await openIeltsRound(tester);
    await tapRound(tester, find.text('Đã nhớ'));
    await tapRound(tester, find.widgetWithIcon(IconButton, AppIcons.back));
    await tapRound(tester, find.text('Đã nhớ'));
    await tapRound(tester, find.text('Đã nhớ'));
    expect(find.text('Hoàn thành lượt học'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('150%'), findsNothing);
    expect(find.text('2/2 từ đã ôn trong lượt'), findsOneWidget);
    await tapRound(tester, find.text('Học lại'));
    await tapRound(tester, find.text('Đã nhớ'));
    await tapRound(tester, find.widgetWithIcon(IconButton, AppIcons.back));
    await tapRound(tester, find.text('Chưa nhớ'));
    await tapRound(tester, find.text('Đã nhớ'));
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('2/2 từ đã ôn trong lượt'), findsOneWidget);
    expect(find.text('Ôn lại 1 từ chưa nhớ'), findsOneWidget);
    final stats = await tester.runAsync(
        () => FlashcardProgressService().getCardStats('IELTS_ENVIRONMENT'));
    expect(stats!.keys.toSet(), {100, 101});
    expect(stats[100]!.isMastered, isFalse);
    expect(stats[101]!.isMastered, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('IELTS resumed round does not claim prior reviewed cards as this round',
      (tester) async {
    await tester.runAsync(() => FlashcardProgressService()
        .updateCardAnswer('IELTS_ENVIRONMENT', 100, true));
    await openIeltsRound(tester, startIndex: 1);
    expect(find.text('Đang xem 2/2'), findsOneWidget);
    await tapRound(tester, find.text('Đã nhớ'));
    expect(find.text('Hoàn thành lượt học'), findsOneWidget);
    expect(find.text('1/2 từ đã ôn trong lượt'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    final stats = await tester.runAsync(
        () => FlashcardProgressService().getCardStats('IELTS_ENVIRONMENT'));
    expect(stats!.keys.toSet(), {100, 101});
    expect(stats.values.every((stat) => stat.isMastered), isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('IELTS direct deck rejects delayed approval from another owner',
      (tester) async {
    final fixture = _IeltsTopicsFixture();
    final summary = (await fixture.vocabularyPage(
        VocabularyCollection.expandedTopic)).items.first;
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, __) =>
            VocabularyTopicLoader(summary: summary, catalog: fixture),
      ),
      GoRoute(
        path: '/flashcard-review',
        builder: (_, __) => const Scaffold(body: Text('Phiên bộ thẻ')),
      ),
    ]);
    addTearDown(router.dispose);
    final pending = Completer<Map<String, dynamic>>();
    fixture.detailHold = pending;
    await tester.pumpWidget(MaterialApp.router(
        routerConfig: router, theme: AppTheme.lightTheme));
    await tester.pump();
    expect(fixture.detailHold, isNull);
    expect(find.text('Học bộ thẻ'), findsNothing);
    UserScope.instance.selectForTesting('other-study-owner');
    await tester.pumpAndSettle();
    pending.complete(fixture.topic(summary));
    await tester.pumpAndSettle();
    expect(find.text('Phiên bộ thẻ'), findsNothing);
    expect(find.text('Học bộ thẻ'), findsNothing);
    expect(await FlashcardProgressService().getDeckProgress('IELTS_FIXTURE_0'),
        isNull);
    UserScope.instance.selectForTesting('catalog-study-fixture');
    expect(await FlashcardProgressService().getDeckProgress('IELTS_FIXTURE_0'),
        isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('IELTS offline does not invent progress or offer study',
      (tester) async {
    final fixture = _IeltsTopicsFixture()..fail = true;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(
        body: VocabularyCatalogBrowser(cefr: false, catalog: fixture),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Chưa xác định tiến độ'), findsWidgets);
    expect(find.text('0/2 từ đã học'), findsNothing);
    expect(find.text('Học bộ thẻ'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
