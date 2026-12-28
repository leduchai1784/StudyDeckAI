import 'catalog_fixture.dart';
import 'dart:convert';
import 'dart:io';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/features/grammar/data/grammar_lessons_repository.dart';
import 'package:studydeck_ai/features/grammar/models/grammar_lesson_model.dart';
import 'package:studydeck_ai/features/skills/reading/data/reading_sample_cluster.dart';
import 'package:studydeck_ai/features/skills/reading/data/retired_reading_sample_ids.dart';
import 'package:studydeck_ai/features/skills/reading/models/reading_result_model.dart';
import 'package:studydeck_ai/features/skills/reading/models/reading_test_model.dart';
import 'package:studydeck_ai/features/skills/reading/screens/reading_hub_screen.dart';
import 'package:studydeck_ai/features/skills/reading/screens/reading_practice_screen.dart';
import 'package:studydeck_ai/features/skills/reading/screens/reading_result_screen.dart';
import 'package:studydeck_ai/features/skills/reading/services/reading_progress_service.dart';
import 'package:studydeck_ai/services/eduwords_service.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';

void main() {
  useCatalogFixture();
  setUp(() => UserScope.instance.selectForTesting('owner-a'));
  test('Retired Reading tombstones match every archived word ID exactly', () {
    expect(retiredReadingSampleWordIds,
        const {2100000001, 2100000002, 2100000003, 2100000004});
    expect(ReadingSampleCluster.words.map((word) => word.id),
        unorderedEquals(retiredReadingSampleWordIds));
  });
  testWidgets(
      'draft grammar keeps completion without counting towards the daily goal',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final service = RoadmapProgressService();
    await service.recordLessonCompleted('sample_a2_comparatives',
        countForDailyGoal: false);
    expect(await service.getAllCompletedLessonIds(),
        contains('sample_a2_comparatives'));
    expect(await service.getTodayCompletedLessonsCount(), 0);
    await service.recordLessonCompleted('ordinary_lesson');
    expect(await service.getTodayCompletedLessonsCount(), 1);
  });

  testWidgets('sample vocabulary resumes from saved position', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await FlashcardProgressService()
        .recordDeckCardStudied('SAMPLE_LIBRARY', 4, 2, true);
    final router = GoRouter(initialLocation: '/hub', routes: [
      GoRoute(
          path: '/hub', builder: (context, state) => const ReadingHubScreen()),
      GoRoute(
          path: '/flashcard-review',
          builder: (context, state) {
            final extra = state.extra! as Map<String, dynamic>;
            return Scaffold(body: Text('start ${extra['startIndex']}'));
          }),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('2. Từ vựng trong bài đọc'));
    await tester.tap(find.text('2. Từ vựng trong bài đọc'));
    await tester.pumpAndSettle();
    expect(find.text('start 2'), findsOneWidget);
  });

  testWidgets('retired sample history survives without Cloud favorite or due content',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final progress = FlashcardProgressService();
    final word = ReadingSampleCluster.words.first;
    await progress.toggleFavoriteWordId(word.id);
    await progress.recordDeckCardStudied('SAMPLE_LIBRARY', 4, 0, false);
    await progress.updateCardAnswerGlobal(word.id, false,
        targetDeckId: 'SAMPLE_LIBRARY');
    final grouped =
        await tester.runAsync(() => EduwordsService().fetchWordsByLevel());
    const active = !CloudLearningCatalog.enabled;
    // Debug/archive fixture can still exercise the original content, but
    // Cloud learners must not be offered retired locally authored words.
    expect(grouped!['PERSONAL']!.any((item) => item.id == word.id), active);
    final summary =
        await progress.getGlobalDueFlashcardsSummary(groupedWords: grouped);
    expect(summary.dueWords.any((item) => item.id == word.id), active);
    // The original saved star, due ID and response history are untouched.
    expect(await progress.getFavoriteWordIds(), contains(word.id));
    expect(summary.orderedIds, contains(word.id));
    expect(summary.totalDueCount, 1);
    final stats = await progress.getCardStats('SAMPLE_LIBRARY', strict: true);
    expect(stats[word.id]!.incorrectCount, 1);
  });

  testWidgets('reading hub opens each part of the sample cluster',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final router = GoRouter(initialLocation: '/hub', routes: [
      GoRoute(
          path: '/hub', builder: (context, state) => const ReadingHubScreen()),
      GoRoute(
          path: '/reading/practice',
          builder: (context, state) {
            final extra = state.extra! as Map<String, dynamic>;
            return Scaffold(body: Text((extra['test'] as ReadingTest).id));
          }),
      GoRoute(
          path: '/flashcard-review',
          builder: (context, state) =>
              const Scaffold(body: Text('sample cards'))),
      GoRoute(
          path: '/grammar/lesson',
          builder: (context, state) =>
              const Scaffold(body: Text('sample grammar'))),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    for (final entry in {
      '1. Bài đọc: Thư viện cộng đồng': 'sample_library_assessment_v1',
      '2. Từ vựng trong bài đọc': 'sample cards',
      '3. Ngữ pháp: So sánh hơn': 'sample grammar',
      '4. Luyện đọc tiếp: Công viên khu phố': 'sample_park_followup_v1',
    }.entries) {
      await tester.ensureVisible(find.text(entry.key));
      await tester.tap(find.text(entry.key));
      await tester.pumpAndSettle();
      expect(find.text(entry.value), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('archived sample grammar is preserved but not bundled',
      (tester) async {
    final source = jsonDecode(
            File('assets/data/grammar_sample_cluster.json').readAsStringSync())
        as List;
    final lesson =
        GrammarLessonModel.fromJson(source.single as Map<String, dynamic>);
    expect(lesson.subtopics.single.questions.length, 3);
    expect(
        lesson.subtopics.single.questions
            .every((q) => q.explanation.isNotEmpty),
        isTrue);
    final bundled = await tester.runAsync(() => GrammarLessonsRepository
        .instance
        .getLessonById(ReadingSampleCluster.grammarId));
    expect(bundled, isNull);
  });

  testWidgets(
      'sample reading submits and stores answers without IELTS band display',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final router = GoRouter(initialLocation: '/practice', routes: [
      GoRoute(
          path: '/practice',
          builder: (context, state) => const ReadingPracticeScreen(
              test: ReadingSampleCluster.assessment)),
      GoRoute(
          path: '/reading/result',
          builder: (context, state) {
            final extra = state.extra! as Map<String, dynamic>;
            return ReadingResultScreen(
                test: ReadingSampleCluster.assessment,
                result: extra['result'] as ReadingTestResult);
          }),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump();
    expect(find.text('A community library'), findsOneWidget);
    await tester.tap(find.text('Nộp bài'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vẫn nộp bài'));
    await tester.pumpAndSettle();
    expect(find.text('Band '), findsNothing);
    final saved = await ReadingProgressService()
        .getLatestResult(ReadingSampleCluster.assessment.id);
    expect(saved?.totalQuestions, 3);
    expect(saved?.bandScore, 0);
    expect(ReadingSampleCluster.practice.id,
        isNot(ReadingSampleCluster.assessment.id));
  });
}
