import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/home/screens/home_screen.dart';
import 'package:studydeck_ai/features/home/widgets/home_needs_review_card.dart';
import 'package:studydeck_ai/features/skills/speaking/models/speaking_model.dart';
import 'package:studydeck_ai/features/skills/writing/models/writing_model.dart';
import 'package:studydeck_ai/services/entry_check_recommendation.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';
import 'package:studydeck_ai/shared/widgets/learning_ui.dart';
import 'package:studydeck_ai/shared/widgets/learn_hub.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final route in [
    '/reading/studydeck-practice',
    '/reading/studydeck-typed-practice',
    '/grammar/studydeck-practice',
    '/dictation/studydeck-practice',
    '/listening/studydeck-practice',
    '/writing/studydeck-practice',
    '/grammar/lesson',
    '/ielts-topic',
    '/speaking/practice',
    '/writing/practice',
  ]) {
    for (final width in [320.0, 390.0]) {
      testWidgets('Home retires local suggestion $route at $width',
          (tester) async {
        final scope = UserScope.forTesting()..selectForTesting('home-cloud');
        addTearDown(scope.dispose);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.reset);
        final lesson = FirstLessonSuggestion(
          id: 'retired-source',
          title: 'Retired local exercise',
          route: route,
        );
        final candidate = EntryCheckRecommendation(lesson, 'Retired local reason');
        var openedLocal = 0;
        final router = GoRouter(routes: [
          GoRoute(path: '/', builder: (_, __) => LearningPage(
            title: 'Trang chủ',
            showAppBar: false,
            children: [
              HomeFoundation(data: HomeSnapshot(
                ownerLease: scope.capture(),
                streak: 1,
                dueCount: 0,
                firstLesson: lesson,
                entryCheckReason: candidate.reason,
                reviewRecommendation: candidate,
                reviewState: HomeReviewState.available,
                roadmap: const RoadmapDailyGoalSummary(
                  studyTime: DailyStudyTime(milliseconds: 420000, goalMinutes: 30),
                  completedLessons: 2,
                  subtitle: '',
                  nextLessonId: '',
                  nextLessonTitle: '',
                  nextLessonRoute: '/learning',
                ),
              )),
            ],
          )),
          GoRoute(path: '/learning', builder: (_, __) =>
              const Scaffold(body: Text('Published catalog destination'))),
          GoRoute(path: route, builder: (_, __) {
            openedLocal++;
            return const Scaffold(body: Text('Retired destination'));
          }),
        ]);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          theme: width == 320 ? AppTheme.lightTheme : AppTheme.darkTheme,
          routerConfig: router,
        ));
        await tester.pumpAndSettle();
        expect(find.text('7/30 phút'), findsOneWidget);
        expect(find.text('Retired local exercise'), findsNothing);
        expect(find.textContaining('Retired local reason'), findsNothing);
        expect(find.text('Thử thách hôm nay'), findsNothing);
        expect(find.text('Luyện tình huống'), findsNothing);
        final reviewTile = find.descendant(
          of: find.byType(HomeNeedsReviewCard),
          matching: find.byType(HubTile),
        );
        expect(tester.widget<HubTile>(reviewTile).onTap, isNull);
        final choose = find.text('Chọn bài');
        await tester.ensureVisible(choose);
        await tester.tap(choose);
        await tester.pumpAndSettle();
        expect(find.text('Published catalog destination'), findsOneWidget);
        expect(openedLocal, 0);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final speaking in [false, true]) {
    for (final stale in [false, true]) {
      testWidgets('Home sends exact cloud practice owner speaking=$speaking stale=$stale',
          (tester) async {
        final scope = UserScope.forTesting()..selectForTesting('home-cloud-owner');
        addTearDown(scope.dispose);
        final lease = scope.capture();
        final route = speaking ? '/speaking/practice' : '/writing/practice';
        const topic = SpeakingTopic(id: 'cloud-topic', quarter: 'fixture',
            title: 'Published topic', titleVi: '', categoryTag: 'daily_life',
            bandTarget: '', questions: []);
        const prompt = WritingPrompt(id: 'cloud-prompt', taskType: WritingTaskType.task2,
            category: WritingCategory.opinion, categoryLabel: '',
            title: 'Published prompt', promptText: 'Fixture source text',
            sampleEssayBand8: '');
        final lesson = FirstLessonSuggestion(
          id: speaking ? topic.id : prompt.id,
          title: speaking ? topic.title : prompt.title,
          route: route,
          extra: speaking ? {'topic': topic} : {'prompt': prompt},
        );
        Map? received;
        final router = GoRouter(routes: [
          GoRoute(path: '/', builder: (_, __) => LearningPage(
            title: 'Trang chủ', showAppBar: false,
            children: [
              HomeFoundation(data: HomeSnapshot(
                ownerLease: lease, streak: 0, dueCount: 0, firstLesson: lesson,
                roadmap: const RoadmapDailyGoalSummary(
                  studyTime: DailyStudyTime(), completedLessons: 0,
                  subtitle: '', nextLessonId: '', nextLessonTitle: '',
                  nextLessonRoute: '/learning',
                ),
              )),
            ],
          )),
          GoRoute(path: route, builder: (_, state) {
            received = state.extra as Map;
            return const Scaffold(body: Text('Canonical practice entry'));
          }),
        ]);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(routerConfig: router));
        await tester.pumpAndSettle();
        final action = tester.widget<HubAction>(find.widgetWithText(HubAction, 'Học bài này'));
        if (stale) {
          scope.selectForTesting('other-owner');
        }
        action.onPressed();
        await tester.pumpAndSettle();
        if (stale) {
          expect(received, isNull);
          expect(router.canPop(), isFalse);
        } else {
          expect(find.text('Canonical practice entry'), findsOneWidget);
          expect(received?['launchLease'], same(lease));
          expect(received?[speaking ? 'topic' : 'prompt'],
              same(speaking ? topic : prompt));
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
