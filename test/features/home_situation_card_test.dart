import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/home/screens/home_screen.dart';
import 'package:studydeck_ai/features/home/widgets/home_situation_card.dart';
import 'package:studydeck_ai/features/home/widgets/home_daily_challenge_card.dart';
import 'package:studydeck_ai/features/home/widgets/home_needs_review_card.dart';
import 'package:studydeck_ai/services/entry_check_recommendation.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';
import 'package:studydeck_ai/shared/widgets/learning_ui.dart';
import 'package:studydeck_ai/shared/widgets/learn_hub.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('local authored choices rotate stably by civil date', () {
    final start = DateTime(2026, 1, 1);
    final ids = <String>{};
    for (var day = 0; day < 4; day++) {
      final d = DateTime(start.year, start.month, start.day + day);
      final situation = HomeSituation.forDate(d);
      expect(HomeSituation.forDate(DateTime(d.year, d.month, d.day, 23)),
          same(situation));
      expect(HomeSituation.forDate(DateTime(d.year, d.month, d.day + 4)),
          same(situation));
      expect(situation.choices.map((c) => c.id).toSet(), hasLength(3));
      expect(situation.choices.where((c) => c.id == situation.id),
          hasLength(1));
      expect(situation.phrase, isNotEmpty);
      expect(situation.translation, isNotEmpty);
      ids.add(situation.id);
    }
    expect(ids, hasLength(4));
    expect(HomeSituation.examples.first.phrase, 'I’d like the chicken, please.');
    expect(HomeSituation.source, 'StudyDeck AI tự biên soạn');
  });

  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('Home situation actual entry at $width, scale $scale',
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
          theme: AppTheme.lightTheme,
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
        expect(find.byType(HomeSituationCard), findsOneWidget);
        expect(find.byType(HomeDailyChallengeCard), findsOneWidget);
        expect(find.byType(HomeNeedsReviewCard), findsOneWidget);
        expect(tester.widget<HomeNeedsReviewCard>(find.byType(HomeNeedsReviewCard)).state,
            HomeReviewState.unavailable);
        final situation = HomeSituation.forDate(DateTime.now());
        expect(find.text(situation.phrase), findsOneWidget);
        final practice = find.text('Luyện tình huống');
        await tester.ensureVisible(practice);
        await tester.tap(practice);
        await tester.pumpAndSettle();
        final sheet = find.byType(BottomSheet);
        Finder answer(String phrase) => find.descendant(
              of: sheet,
              matching: find.text(phrase),
            );
        expect(sheet, findsOneWidget);
        expect(answer(situation.translation), findsOneWidget);
        final wrong =
            situation.choices.firstWhere((c) => c.id != situation.id);
        await tester.ensureVisible(answer(wrong.phrase));
        await tester.tap(answer(wrong.phrase));
        await tester.pumpAndSettle();
        expect(find.descendant(of: sheet, matching: find.byIcon(Icons.cancel_outlined)),
            findsOneWidget);
        expect(find.descendant(of: sheet, matching: find.byIcon(Icons.check_circle_outline)),
            findsOneWidget);
        final retry = answer('Luyện lại');
        await tester.ensureVisible(retry);
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expect(find.descendant(of: sheet, matching: find.byIcon(Icons.cancel_outlined)),
            findsNothing);
        final correct = answer(situation.phrase);
        await tester.ensureVisible(correct);
        await tester.tap(correct);
        await tester.pumpAndSettle();
        expect(find.descendant(of: sheet, matching: find.byIcon(Icons.check_circle_outline)),
            findsOneWidget);
        expect(find.descendant(of: sheet, matching: find.byIcon(Icons.cancel_outlined)),
            findsNothing);
        expect(find.text('StudyDeck AI tự biên soạn · Không tính điểm kỹ năng'),
            findsOneWidget);
        final done = answer('Xong');
        await tester.ensureVisible(done);
        await tester.tap(done);
        await tester.pumpAndSettle();
        expect(sheet, findsNothing);
        expect(find.byType(HomeSituationCard), findsOneWidget);
        expect(find.text('0/30 phút'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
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

  testWidgets('checked audio request releases on failure and can retry',
      (tester) async {
    final calls = <String>[];
    var pending = Completer<void>();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(
        body: HomeSituationCard(
          now: () => DateTime(2026, 1, 1),
          playback: (phrase) {
            calls.add(phrase);
            return pending.future;
          },
        ),
      ),
    ));
    await tester.tap(find.byTooltip('Nghe câu tiếng Anh'));
    await tester.pump();
    expect(calls, ['I’d like the chicken, please.']);
    expect(tester.widget<IconButton>(find.byType(IconButton)).onPressed, isNull);
    expect(find.byTooltip('Đang phát câu'), findsOneWidget);
    pending.completeError(StateError('fixture playback unavailable'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa phát được âm thanh. Hãy thử lại.'), findsOneWidget);
    pending = Completer<void>();
    await tester.tap(find.byTooltip('Nghe câu tiếng Anh'));
    await tester.pump();
    pending.complete();
    await tester.pumpAndSettle();
    expect(calls, ['I’d like the chicken, please.', 'I’d like the chicken, please.']);
    expect(find.text('Chưa phát được âm thanh. Hãy thử lại.'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
