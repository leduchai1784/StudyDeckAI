import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/routes/study_time_tracking.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/flashcard/screens/cefr_vocabulary_practice_screen.dart';
import 'package:studydeck_ai/features/flashcard/screens/flashcard_review_screen.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_study_card.dart';
import 'package:studydeck_ai/features/learning/screens/vocabulary_topic_loader.dart';
import 'package:studydeck_ai/features/learning/widgets/vocabulary_catalog_browser.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/models/vocabulary_catalog.dart';
import 'package:studydeck_ai/models/vocabulary_completeness.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';
import 'package:studydeck_ai/services/vocabulary_practice_score_repository.dart';
import 'package:studydeck_ai/shared/widgets/material_progress_widgets.dart';
import 'package:studydeck_ai/shared/widgets/learn_hub.dart';

class _Catalog extends CloudLearningCatalog {
  bool fail = false;
  bool preview = false;
  bool empty = false;
  @override
  Future<VocabularyCatalogPage> combinedCefrPage({int offset = 0}) async =>
      VocabularyCatalogPage(
        items: [
          for (final level in cefrLevels)
            VocabularyTopicSummary(
              collection: VocabularyCollection.cefr,
              courseId: 'combined-cefr',
              lessonId: 'combined-cefr-$level',
              title: 'CEFR $level',
              orderIndex: cefrLevels.indexOf(level),
              releaseDescription: 'fixture',
              cefrLevel: level,
            ),
        ],
        totalTopics: 6,
        nextOffset: null,
        releaseDescription: 'fixture',
      );

  @override
  Future<Map<String, dynamic>> vocabularyTopic(
    VocabularyTopicSummary summary,
  ) async {
    if (fail) throw StateError('offline');
    return {
      'id': summary.cefrLevel,
      'title': summary.title,
      'catalog_preview': preview,
      'words': [
        if (!empty)
          for (var i = 0; i < 2; i++)
            {
              'id': 100 + i,
              'title': 'fixture-card-$i',
              'viword': 'nghĩa thẻ $i',
              'description': 'Definition $i',
              'transcription': '/test/',
              'example': 'Example $i',
              'review_status': 'approved',
              'level': summary.cefrLevel,
            },
      ],
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('cefr-direct');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('flutter_tts'),
      (_) async => 1,
    );
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  Future<GoRouter> build(WidgetTester tester, _Catalog catalog,
      {StudyTimeNavigatorObserver? timeObserver}) async {
    final router = GoRouter(
      observers: [if (timeObserver != null) timeObserver],
      routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => Scaffold(
            body: VocabularyCatalogBrowser(cefr: true, catalog: catalog),
          ),
        ),
        GoRoute(
          path: '/ielts-topic',
          builder: (_, state) => VocabularyTopicLoader(
            summary: state.extra! as VocabularyTopicSummary,
            catalog: catalog,
          ),
        ),
        userRoutes.whereType<GoRoute>().singleWhere(
              (route) => route.path == '/flashcard-review',
            ),
      ],
    );
    addTearDown(router.dispose);
    final observer = timeObserver;
    await tester.pumpWidget(
      MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
        // Match the production inherited phase scope when asserting route
        // activity. Freeze the measured clock: this test checks routes/score.
        builder: observer == null
            ? null
            : (_, child) => StudyTimeTracking(
                  active: observer.active,
                  observer: observer,
                  meter: StudyTimeMeter(
                    elapsedMilliseconds: () => 0,
                    wallNow: () => DateTime(2026, 12, 24, 9),
                  ),
                  child: child!,
                ),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  for (final width in [320.0, 390.0]) {
    testWidgets(
      'CEFR shows distinct icons at $width dp and goes straight to deck',
      (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 1280));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.runAsync(
          () => FlashcardProgressService().saveDeckProgress(
            UserDeckProgress(
              deckId: 'A2',
              totalCards: 2,
              completedCards: 1,
              status: DeckStatus.inProgress,
              lastStudiedIndex: 1,
            ),
          ),
        );
        final router = await build(tester, _Catalog());
        final tiles = tester.widgetList<HubTile>(find.byType(HubTile)).toList();
        expect(tiles.map((tile) => tile.badgeLabel), cefrLevels);
        expect(tiles.map((tile) => tile.tint).toSet(), hasLength(6));
        expect(tiles.map((tile) => tile.title), const [
          'Trình độ căn bản',
          'Trình độ sơ cấp',
          'Trình độ trung cấp',
          'Trình độ trung cao cấp',
          'Trình độ cao cấp',
          'Trình độ thành thạo',
        ]);
        await tester.tap(find.text('A2'));
        await tester.pumpAndSettle();
        final screen = tester.widget<FlashcardReviewScreen>(
          find.byType(FlashcardReviewScreen),
        );
        expect(screen.level, 'A2');
        expect(screen.startIndex, 1);
        expect(screen.customWords!.map((word) => word.id), [100, 101]);
        expect(find.text('Học bộ thẻ'), findsNothing);
        expect(tester.takeException(), isNull);
        router.pop();
        await tester.pumpAndSettle();
        expect(find.byType(VocabularyCatalogBrowser), findsOneWidget);
        expect(find.byType(VocabularyTopicLoader), findsNothing);
      },
    );
  }

  testWidgets('six CEFR levels fill the 390 × 844 viewport', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await build(tester, _Catalog());
    final tiles = find.byType(HubTile);
    expect(tiles, findsNWidgets(6));
    final cards = List.generate(6, (index) => tester.getRect(tiles.at(index)));
    expect(cards.every((rect) => rect.height >= 100), isTrue);
    final title = tester.widget<Text>(find.text('Trình độ căn bản'));
    final badge = tester.widget<Text>(find.text('A1'));
    expect(title.style?.fontSize, 18);
    expect(badge.style?.fontSize, 20);
    expect(tester.widgetList<HubTile>(tiles).every((tile) => tile.prominent),
        isTrue);
    expect(cards.last.bottom, inInclusiveRange(770.0, 835.0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('short CEFR viewport can scroll to the sixth level',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 450));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await build(tester, _Catalog());
    await tester.scrollUntilVisible(
      find.text('C2'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('C2').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('CEFR mode picker starts practice and returns to same deck',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1280));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final timeObserver = StudyTimeNavigatorObserver();
    addTearDown(() {
      timeObserver.active.dispose();
      timeObserver.revision.dispose();
    });
    await build(tester, _Catalog(), timeObserver: timeObserver);
    expect(timeObserver.active.value, isFalse);
    await tester.tap(find.text('A2'));
    await tester.pumpAndSettle();
    final deck = find.byType(FlashcardReviewScreen);
    expect(tester.widget<FlashcardReviewScreen>(deck).cefrPractice, isTrue);
    expect(timeObserver.active.value, isTrue);
    await tester.tap(find.text('Đổi chế độ'));
    await tester.pumpAndSettle();
    expect(timeObserver.active.value, isFalse);
    expect(find.text('Card Blast'), findsNothing);
    expect(find.text('Quiz trắc nghiệm'), findsNothing);
    expect(find.text('10/10 lượt'), findsNothing);
    expect(find.text('AI Pro'), findsNothing);
    await tester.ensureVisible(find.text('Luyện từ'));
    await tester.tap(find.text('Luyện từ'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Bắt đầu với Luyện từ'));
    await tester.tap(find.text('Bắt đầu với Luyện từ'));
    await tester.pumpAndSettle();
    expect(find.byType(CefrVocabularyPracticeScreen), findsOneWidget);
    expect(timeObserver.active.value, isTrue);
    expect(tester.widget<CefrVocabularyPracticeScreen>(find.byType(CefrVocabularyPracticeScreen)).deckId, 'A2');
    expect(find.text('Câu 1/2'), findsOneWidget);
    // The actual authorized deck route, not only an isolated practice widget.
    for (var i = 0; i < 2; i++) {
      final target = find.text('Fixture-card-0').evaluate().isNotEmpty ? 0 : 1;
      final correct = find.textContaining('Nghĩa thẻ $target');
      await tester.ensureVisible(correct);
      await tester.tap(correct);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kiểm tra'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(i == 0 ? 'Tiếp tục' : 'Xem kết quả'));
      await tester.pumpAndSettle();
    }
    expect(find.text('2/2 câu đúng'), findsOneWidget);
    final stored = await tester.runAsync(() =>
        VocabularyPracticeScoreRepository().readHistory(VocabularyPracticeKind.cefr));
    expect(stored!.single.deckId, 'A2');
    expect(stored.single.correct, 2);
    final cardStats = await tester.runAsync(() =>
        FlashcardProgressService().getCardStats('A2'));
    expect(cardStats, isEmpty);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(CefrVocabularyPracticeScreen), findsNothing);
    expect(timeObserver.active.value, isTrue);
    expect(tester.widget<FlashcardReviewScreen>(deck).level, 'A2');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'CEFR counts distinct reviewed words, not navigation, and restores local progress',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1280));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final router = await build(tester, _Catalog());
    expect(find.text('0/2 từ đã học'), findsNWidgets(6));
    await tester.tap(find.text('A1'));
    await tester.pumpAndSettle();

    void expectProgress(int done, int position) {
      final header = find.byType(LearningSessionProgressHeader);
      expect(find.text('$done/2 từ đã học'), findsOneWidget);
      expect(find.text('Đang xem $position/2'), findsOneWidget);
      final bar = find.descendant(
          of: header, matching: find.byType(LearningProgressBar));
      expect(tester.widget<LearningProgressBar>(bar).value, done / 2);
    }

    expectProgress(0, 1);
    expect(find.byIcon(Icons.bookmark_outline_rounded), findsOneWidget);
    expect(find.byTooltip('Yêu thích'), findsOneWidget);
    await tester.tap(find.byTooltip('Thẻ tiếp theo'));
    await tester.pumpAndSettle();
    expectProgress(0, 2);
    await tester.tap(find.byType(FlashcardStudyCard));
    await tester.pumpAndSettle();
    expectProgress(0, 2);
    expect(find.byIcon(Icons.bookmark_outline_rounded), findsOneWidget);
    await tester.tap(find.text('Đổi chế độ'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();
    expectProgress(0, 2);

    await tester.tap(find.widgetWithIcon(IconButton, AppIcons.back));
    await tester.pumpAndSettle();
    expectProgress(0, 1);
    await tester.tap(find.text('Đã nhớ'));
    await tester.pumpAndSettle();
    expectProgress(1, 2);
    final mastered = await tester
        .runAsync(() => FlashcardProgressService().getCardStats('A1'));
    expect(mastered![100]!.isMastered, isTrue);

    await tester.tap(find.widgetWithIcon(IconButton, AppIcons.back));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chưa nhớ'));
    await tester.pumpAndSettle();
    expectProgress(1, 2);
    final reviewed = await tester
        .runAsync(() => FlashcardProgressService().getCardStats('A1'));
    expect(reviewed!.keys, [100]);
    expect(reviewed[100]!.lastReviewedAt, isNotNull);
    expect(reviewed[100]!.isMastered, isFalse);

    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('1/2 từ đã học'), findsOneWidget);
    await tester.tap(find.text('A1'));
    await tester.pumpAndSettle();
    expectProgress(1, 2);
    router.pop();
    await tester.pumpAndSettle();
    UserScope.instance.selectForTesting('cefr-other-user');
    await tester.pumpAndSettle();
    expect(find.text('1/2 từ đã học'), findsNothing);
    expect(find.text('0/2 từ đã học'), findsNWidgets(6));
    expect(tester.takeException(), isNull);
  });

  testWidgets('CEFR completion shows summary and retries only missed words',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await build(tester, _Catalog());
    await tester.tap(find.text('A1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chưa nhớ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đã nhớ'));
    await tester.pumpAndSettle();
    expect(find.text('Hoàn thành lượt học'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('Học lại'), findsNothing);
    await tester.tap(find.text('Ôn lại 1 từ chưa nhớ'));
    await tester.pumpAndSettle();
    expect(find.text('Đang xem 1/1'), findsOneWidget);
    await tester.tap(find.text('Đã nhớ'));
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('Học lại'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Retry reopens the selected CEFR deck', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1280));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final catalog = _Catalog()..fail = true;
    await build(tester, catalog);
    await tester.tap(find.text('A1'));
    await tester.pumpAndSettle();
    expect(find.byType(FlashcardReviewScreen), findsNothing);
    catalog.fail = false;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FlashcardReviewScreen>(find.byType(FlashcardReviewScreen))
          .level,
      'A1',
    );
  });

  for (final preview in [true, false]) {
    testWidgets(
      'No direct open when CEFR level is ${preview ? "preview" : "empty"}',
      (tester) async {
        final catalog = _Catalog()
          ..preview = preview
          ..empty = !preview;
        await build(tester, catalog);
        await tester.tap(find.text('A1'));
        await tester.pumpAndSettle();
        expect(find.byType(FlashcardReviewScreen), findsNothing);
        expect(find.text('Học bộ thẻ'), findsNothing);
        expect(
          find.textContaining(
            preview ? 'Chờ duyệt nội dung' : 'Bộ thẻ chưa có từ vựng',
          ),
          findsOneWidget,
        );
      },
    );
  }
}
