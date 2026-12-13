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

void main() {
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

  testWidgets('switches roadmap tabs and opens the selected CEFR deck',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final router = GoRouter(
      initialLocation: '/learning',
      routes: [
        GoRoute(
            path: '/ielts-topic',
            builder: (context, state) =>
                IeltsTopicScreen(topic: state.extra! as Map<String, dynamic>)),
        GoRoute(
          path: '/learning',
          builder: (context, state) => LearningRoadmapScreen(
            initialTab: state.uri.queryParameters['tab'],
          ),
        ),
        GoRoute(
          path: '/flashcard-review',
          builder: (context, state) {
            final extra = state.extra! as Map<String, dynamic>;
            final words = extra['customWords'] as List<EduWord>?;
            return Scaffold(
                body: Text(
                    '${extra['level']} ${extra['mode']}${words == null ? '' : ' ${words.length}'}'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pumpAndSettle();

    expect(find.text('Education & Learning'), findsOneWidget);
    await tester.tap(find.text('Education & Learning'));
    await tester.pumpAndSettle();
    expect(find.text('Học bộ thẻ'), findsOneWidget);
    await tester.tap(find.text('Học bộ thẻ'));
    await tester.pumpAndSettle();
    expect(find.text('IELTS_OPEN_EDUCATION study 20'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    router.pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('CEFR'));
    await tester.pump();
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pumpAndSettle();
    expect(find.text('Từ vựng A1'), findsOneWidget);
    await tester.tap(find.text('Từ vựng A1'));
    await tester.pumpAndSettle();
    expect(find.text('A1 study'), findsOneWidget);

    router.go('/learning?tab=grammar');
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(
        tester
            .widget<SegmentedButton<int>>(find.byType(SegmentedButton<int>))
            .selected,
        {2});
    await tester.tap(find.text('IELTS'));
    await tester.pump();
    expect(
        tester
            .widget<SegmentedButton<int>>(find.byType(SegmentedButton<int>))
            .selected,
        {0});
    router.go('/learning?tab=grammar');
    await tester.pump();
    expect(
        tester
            .widget<SegmentedButton<int>>(find.byType(SegmentedButton<int>))
            .selected,
        {2});
  });
}
