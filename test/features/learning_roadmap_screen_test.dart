import 'catalog_fixture.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/features/learning/screens/learning_roadmap_screen.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/features/learning/screens/ielts_topic_screen.dart';
import 'package:studydeck_ai/services/eduwords_service.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';

void main() {
  useCatalogFixture();
  setUp(() => UserScope.instance.selectForTesting('owner-a'));
  testWidgets('IELTS cards are available for favorites and due reviews',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final progress = FlashcardProgressService();
    await progress.toggleFavoriteWordId(800001);
    await progress.recordDeckCardStudied('IELTS_EDUCATION', 20, 0, false);
    await progress.updateCardAnswerGlobal(800001, false,
        targetDeckId: 'IELTS_EDUCATION');
    final grouped =
        await tester.runAsync(() => EduwordsService().fetchWordsByLevel());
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

  testWidgets('dedicated IELTS list resumes its topic and returns to that list',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    // Cloud lists the legacy topic first; bundled mode lists open topics only.
    // Both have the same display title, so seed the topic this test opens.
    const topicId = CloudLearningCatalog.enabled
        ? 'IELTS_EDUCATION'
        : 'IELTS_OPEN_EDUCATION';
    await FlashcardProgressService()
        .recordDeckCardStudied(topicId, 20, 4, false);
    final router = GoRouter(initialLocation: '/learning', routes: [
      GoRoute(
          path: '/learning',
          builder: (context, state) =>
              const LearningRoadmapScreen(initialTab: 'ielts')),
      GoRoute(
          path: '/ielts-topic',
          builder: (context, state) =>
              IeltsTopicScreen(topic: state.extra! as Map<String, dynamic>)),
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
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pumpAndSettle();
    expect(find.byType(SegmentedButton<int>), findsNothing);
    await tester.tap(find.text('Education & Learning'));
    await tester.pumpAndSettle();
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
