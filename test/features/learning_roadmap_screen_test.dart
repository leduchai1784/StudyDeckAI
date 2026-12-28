import 'package:studydeck_ai/features/learning/screens/ielts_topic_screen.dart';
import 'catalog_fixture.dart';
import 'package:studydeck_ai/models/vocabulary_catalog.dart';
import 'package:studydeck_ai/features/learning/screens/vocabulary_topic_loader.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/features/learning/screens/learning_roadmap_screen.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/services/eduwords_service.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';

void main() {
  useCatalogFixture();
  setUp(() => UserScope.instance.selectForTesting('owner-a'));
  testWidgets('IELTS legacy grouping retains history without exposing raw Cloud cards',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final progress = FlashcardProgressService();
    await progress.toggleFavoriteWordId(800001);
    await progress.recordDeckCardStudied('IELTS_EDUCATION', 20, 0, false);
    await progress.updateCardAnswerGlobal(800001, false,
        targetDeckId: 'IELTS_EDUCATION');
    final grouped =
        await tester.runAsync(() => EduwordsService().fetchWordsByLevel());
    if (CloudLearningCatalog.enabled) {
      expect(grouped!['IELTS'], isEmpty);
      expect(grouped['PERSONAL'], isEmpty);
      // The old raw fixture was never a current authorized study payload.
      // Keep its exact history and due identity, but never surface it through
      // the legacy grouped API. Current approved due resolution is covered by
      // the production SM2 navigation/approval fixtures.
      final summary = await progress.getGlobalDueFlashcardsSummary(groupedWords: grouped);
      expect(summary.orderedIds, contains(800001));
      expect(summary.totalDueCount, 1);
      expect(summary.dueWords, isEmpty);
      final raw = (await tester.runAsync(
          () => CloudLearningCatalog().load('ielts_open')))!;
      final open = raw.firstWhere((topic) => topic['id'] == 'IELTS_OPEN_EDUCATION');
      final id = (open['words'] as List).first['id'] as int;
      await progress.toggleFavoriteWordId(id);
      await progress.recordDeckCardStudied('IELTS_OPEN_EDUCATION', 20, 0, false);
      await progress.updateCardAnswerGlobal(id, false,
          targetDeckId: 'IELTS_OPEN_EDUCATION');
      final reloaded = await tester.runAsync(() => EduwordsService().fetchWordsByLevel());
      expect(reloaded!['PERSONAL'], isEmpty);
      expect(reloaded['IELTS'], isEmpty);
      final openSummary = await progress.getGlobalDueFlashcardsSummary(groupedWords: reloaded);
      expect(openSummary.orderedIds, containsAll([800001, id]));
      expect(openSummary.totalDueCount, 2);
      expect(openSummary.dueWords, isEmpty);
      expect(await progress.getFavoriteWordIds(), containsAll([800001, id]));
      return;
    }
    expect(grouped!['IELTS']!.length, 680);
    expect(grouped['PERSONAL']!.any((word) => word.id == 800001), isTrue);
    final summary =
        await progress.getGlobalDueFlashcardsSummary(groupedWords: grouped);
    expect(summary.dueWords.any((word) => word.id == 800001), isTrue);
    final openWord = grouped['IELTS']!
        .firstWhere((word) => word.customDeckId == 'IELTS_OPEN_EDUCATION');
    await progress.toggleFavoriteWordId(openWord.id);
    await progress.recordDeckCardStudied('IELTS_OPEN_EDUCATION', 20, 0, false);
    await progress.updateCardAnswerGlobal(openWord.id, false,
        targetDeckId: 'IELTS_OPEN_EDUCATION');
    final reloaded =
        await tester.runAsync(() => EduwordsService().fetchWordsByLevel());
    expect(
        reloaded!['PERSONAL']!.any((word) => word.id == openWord.id), isTrue);
    final openSummary =
        await progress.getGlobalDueFlashcardsSummary(groupedWords: reloaded);
    expect(openSummary.dueWords.any((word) => word.id == openWord.id), isTrue);
  });

  testWidgets('IELTS list previews pending topics or resumes bundled study',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    const topicId = 'IELTS_OPEN_EDUCATION';
    await FlashcardProgressService()
        .recordDeckCardStudied(topicId, 20, 4, false);
    final router = GoRouter(initialLocation: '/learning', routes: [
      GoRoute(
          path: '/learning',
          builder: (context, state) =>
              const LearningRoadmapScreen(initialTab: 'ielts')),
      GoRoute(
          path: '/ielts-topic',
          builder: (context, state) => state.extra is VocabularyTopicSummary
              ? VocabularyTopicLoader(
                  summary: state.extra! as VocabularyTopicSummary)
              : IeltsTopicScreen(topic: state.extra! as Map<String, dynamic>)),
      GoRoute(
          path: '/flashcard-review',
          builder: (context, state) {
            final extra = state.extra! as Map<String, dynamic>;
            final words = extra['customWords'] as List<EduWord>;
            return Scaffold(
                body: Text(
                    '${extra['level']} ${extra['startIndex']} ${words.length}'));
          }),
    ]);
    addTearDown(router.dispose);
    final tileTitle = find.text('Education & Learning');
    final loadingProgress = find.text('Đang tải tiến độ…', skipOffstage: false);

    // A route transition can settle before the real SDK decode isolate has
    // returned every mounted card's result. Wait for the rendered state, not
    // an arbitrary sleep or the production timeout, then verify the cards.
    Future<void> waitForCatalogCards() async {
      final elapsed = Stopwatch()..start();
      do {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)));
        await tester.pump();
        if (tileTitle.evaluate().length == 1 &&
            loadingProgress.evaluate().isEmpty) {
          return;
        }
      } while (elapsed.elapsed < const Duration(seconds: 6));
      expect(tileTitle, findsOneWidget);
      expect(loadingProgress, findsNothing);
    }

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await waitForCatalogCards();
    await tester.pumpAndSettle();
    expect(find.byType(SegmentedButton<int>), findsNothing);
    expect(find.text('IELTS Open · Chờ duyệt'), findsNothing);
    // The selected payload is decoded by the SDK on a real isolate.
    await tester.runAsync(() async {
      await tester.tap(find.text('Education & Learning'));
      await tester.pump();
    });
    for (var attempt = 0; attempt < 40; attempt++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 100));
      if (find.byType(IeltsTopicScreen).evaluate().isNotEmpty ||
          find.text('Thử lại').evaluate().isNotEmpty) {
        break;
      }
    }
    await tester.pumpAndSettle();
    if (CloudLearningCatalog.enabled) {
      expect(find.byType(VocabularyTopicLoader), findsOneWidget);
      expect(find.byType(IeltsTopicScreen), findsNothing);
      expect(find.text('Chủ đề chưa mở luyện tập.'), findsOneWidget);
      expect(find.byType(ExpansionTile), findsNothing);
      expect(find.text('Học bộ thẻ'), findsNothing);
      router.pop();
      await tester.pumpAndSettle();
      await waitForCatalogCards();
      expect(tileTitle, findsOneWidget);
      return;
    }
    await tester
        .tap(find.byWidgetPredicate((widget) => widget is FilledButton));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    expect(find.text('$topicId 4 20'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('Education & Learning'), findsOneWidget);
    expect(find.byType(SegmentedButton<int>), findsNothing);
  });
}
