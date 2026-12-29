import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/home/screens/home_screen.dart';
import 'package:studydeck_ai/features/skills/writing/models/writing_model.dart';
import 'package:studydeck_ai/services/entry_check_recommendation.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('new-action-home');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  for (final width in [320.0, 390.0]) {
    testWidgets('Home new-action callback guards primary not review at $width',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      final owner = UserScope.instance.capture();
      var checks = 0, opens = 0, returns = 0;
      var valid = false;
      const prompt = WritingPrompt(
          id: 'task2-next-fixture', taskType: WritingTaskType.task2,
          category: WritingCategory.opinion, categoryLabel: 'Opinion',
          title: 'New Writing fixture', promptText: 'Exact prompt fixture.',
          minWords: 250, timeMinutes: 40, sampleEssayBand8: '');
      final recommendation = EntryCheckRecommendation(
        FirstLessonSuggestion(id: prompt.id, title: prompt.title,
            route: '/writing/practice', extra: {'prompt': prompt}),
        'Hybrid theo tiến độ xác nhận.',
        revalidateHybrid: () async { checks++; return valid; },
      );
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => Scaffold(
          body: SingleChildScrollView(child: HomeFoundation(
            onActivityReturned: () async { returns++; },
            data: HomeSnapshot(
              streak: 0, dueCount: 0, ownerLease: owner,
              firstLesson: recommendation.lesson,
              primaryRecommendation: recommendation,
              entryCheckReason: recommendation.reason,
              roadmap: const RoadmapDailyGoalSummary(
                studyTime: DailyStudyTime(), completedLessons: 0, subtitle: '',
                nextLessonId: '', nextLessonTitle: '', nextLessonRoute: '/learning',
              ),
            ),
          )),
        )),
        GoRoute(path: '/writing/practice', builder: (_, state) {
          opens++;
          final payload = state.extra as Map;
          expect(payload['prompt'], same(prompt));
          expect(payload['launchLease'], same(owner));
          return const Scaffold(body: Text('Writing destination'));
        }),
        GoRoute(path: '/learning', builder: (_, __) => const Text('Catalog')),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
          theme: width == 320 ? AppTheme.lightTheme : AppTheme.darkTheme,
          routerConfig: router));
      await tester.pumpAndSettle();
      final action = find.text('Học bài này');
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(checks, 1);
      expect(returns, 1);
      expect(opens, 0);
      expect(find.textContaining('Gợi ý đã thay đổi'), findsOneWidget);
      valid = true;
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(checks, 2);
      expect(opens, 1);
      expect(find.text('Writing destination'), findsOneWidget);
    });
  }
}
