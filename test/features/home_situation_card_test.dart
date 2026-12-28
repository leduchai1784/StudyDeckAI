import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/home/screens/home_screen.dart';
import 'package:studydeck_ai/features/home/widgets/home_needs_review_card.dart';
import 'package:studydeck_ai/services/entry_check_recommendation.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';
import 'package:studydeck_ai/shared/widgets/learning_ui.dart';
import 'package:studydeck_ai/shared/widgets/learn_hub.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 1.5]) {
      for (final dark in [false, true]) {
      testWidgets('Home excludes embedded lesson entries at $width, scale $scale dark=$dark',
          (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final router = GoRouter(routes: [
          GoRoute(
            path: '/',
            builder: (_, __) => const LearningPage(
              title: 'Trang chủ',
              showAppBar: false,
              children: [
                HomeFoundation(
                  data: HomeSnapshot(
                    streak: 0,
                    dueCount: 0,
                    roadmap: RoadmapDailyGoalSummary(
                      studyTime: DailyStudyTime(goalMinutes: 30),
                      completedLessons: 0,
                      subtitle: '',
                      nextLessonId: '',
                      nextLessonTitle: '',
                      nextLessonRoute: '/learning',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ]);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
        ));
        await tester.pumpAndSettle();
        expect(find.text('Hôm nay học gì?'), findsOneWidget);
        expect(find.text('0/30 phút'), findsOneWidget);
        expect(find.text('Tình huống tiếng Anh hôm nay'), findsNothing);
        expect(find.text('Thử thách hôm nay'), findsNothing);
        expect(find.text('Luyện tình huống'), findsNothing);
        expect(find.text('I’d like the chicken, please.'), findsNothing);
        expect(find.byType(HomeNeedsReviewCard), findsOneWidget);
        expect(tester.widget<HomeNeedsReviewCard>(find.byType(HomeNeedsReviewCard)).state,
            HomeReviewState.unavailable);
        expect(find.text('Chọn bài'), findsOneWidget);
        await tester.ensureVisible(find.byType(HomeNeedsReviewCard));
        await tester.pumpAndSettle();
        expect(find.text('0/30 phút'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
      }
    }
  }

  testWidgets('Home passes exact review evidence and suppresses a duplicate CTA',
      (tester) async {
    final scope = UserScope.forTesting()..selectForTesting('review-fixture');
    addTearDown(scope.dispose);
    const lesson = FirstLessonSuggestion(
      id: 'fixture-grammar',
      title: 'Fixture grammar review',
      route: '/grammar/lesson',
      extra: {'lessonId': 'fixture-grammar', 'initialSubtopicIndex': 0},
    );
    const candidate = EntryCheckRecommendation(
      lesson, 'Fixture exact review reason');
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => LearningPage(
          title: 'Trang chủ',
          showAppBar: false,
          children: [
            HomeFoundation(
              data: HomeSnapshot(
                streak: 0,
                dueCount: 0,
                ownerLease: scope.capture(),
                firstLesson: lesson,
                reviewState: HomeReviewState.available,
                reviewRecommendation: candidate,
                roadmap: const RoadmapDailyGoalSummary(
                  studyTime: DailyStudyTime(goalMinutes: 30),
                  completedLessons: 0,
                  subtitle: '',
                  nextLessonId: '',
                  nextLessonTitle: '',
                  nextLessonRoute: '/learning',
                ),
              ),
            ),
          ],
        ),
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: AppTheme.lightTheme,
      routerConfig: router,
    ));
    await tester.pumpAndSettle();
    final card = tester.widget<HomeNeedsReviewCard>(
        find.byType(HomeNeedsReviewCard));
    expect(card.recommendation, same(candidate));
    expect(card.primaryLesson, same(lesson));
    final tile = find.descendant(
      of: find.byType(HomeNeedsReviewCard),
      matching: find.byType(HubTile),
    );
    expect(tester.widget<HubTile>(tile).onTap, isNull);
    expect(find.text('Học bài này'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

}
