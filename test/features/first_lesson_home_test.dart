import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/home/screens/home_screen.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';

void main() {
  for (final scenario in [
    'preferred',
    'continuing',
    'due',
    'default',
    'warmup',
    'empty'
  ]) {
    testWidgets('Home start preserves $scenario priority', (tester) async {
      final router = GoRouter(routes: [
        GoRoute(
            path: '/',
            builder: (_, __) => Scaffold(
                    body: SingleChildScrollView(
                        child: HomeFoundation(
                            data: HomeSnapshot(
                  streak: 0,
                  dueCount:
                      (scenario == 'due' || scenario == 'continuing') ? 2 : 0,
                  continuingDeck: scenario == 'continuing' ? 'A1' : null,
                  warmup: scenario == 'warmup',
                  firstLesson: scenario == 'default' || scenario == 'empty'
                      ? null
                      : const FirstLessonSuggestion(
                          id: 'fixture-grammar',
                          title: 'Existing grammar fixture',
                          route: '/grammar/lesson',
                          extra: {'lessonId': 'fixture-grammar'}),
                  entryCheckReason: null,
                  roadmap: RoadmapDailyGoalSummary(
                      targetLessons:
                          scenario == 'warmup' || scenario == 'empty' ? 0 : 1,
                      completedLessons: 0,
                      remainingLessons: 1,
                      progressPercent: 0,
                      timeGoalLabel: '15 phút',
                      subtitle: '',
                      nextLessonId: '',
                      nextLessonTitle: '',
                      nextLessonRoute: '/learning'),
                ))))),
        GoRoute(
            path: '/grammar/lesson',
            builder: (_, state) =>
                Text('Selected ${(state.extra as Map)['lessonId']}')),
        GoRoute(
            path: '/flashcard-review',
            builder: (_, state) =>
                Text('Cards ${(state.extra as Map)['mode']}')),
        GoRoute(
            path: '/learning',
            builder: (_, __) => const Text('Default catalog')),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(
          MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router));
      await tester.pumpAndSettle();
      if (scenario == 'warmup') {
        expect(find.text('Thử một bài khởi động'), findsOneWidget);
        expect(find.text('Tự chọn bài'), findsOneWidget);
        expect(find.text('15 phút/ngày'), findsNothing);
      }
      await tester.ensureVisible(find.text('Bắt đầu học'));
      await tester.tap(find.text('Bắt đầu học'));
      await tester.pumpAndSettle();
      expect(
          find.text(switch (scenario) {
            'preferred' || 'warmup' => 'Selected fixture-grammar',
            'continuing' => 'Cards study',
            'due' => 'Cards smart_review',
            _ => 'Default catalog'
          }),
          findsOneWidget);
    });
  }
}
