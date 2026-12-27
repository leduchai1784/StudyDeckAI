import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/home/screens/home_screen.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';
import 'package:studydeck_ai/shared/widgets/learn_hub.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    for (final scenario in [
      'preferred',
      'continuing',
      'due',
      'unknown',
      'default',
      'warmup',
      'empty'
    ]) {
      testWidgets('Home $scenario action at ${width.toInt()} dp', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var returns = 0;
        final router = GoRouter(routes: [
          GoRoute(
              path: '/',
              builder: (_, __) => Scaffold(
                      body: SingleChildScrollView(
                          child: HomeFoundation(
                              onActivityReturned: () async {
                                returns++;
                              },
                              data: HomeSnapshot(
                    streak: 0,
                    dueCount: scenario == 'unknown'
                        ? null
                        : (scenario == 'due' || scenario == 'continuing') ? 2 : 0,
                    continuingDeck: scenario == 'continuing' ? 'A1' : null,
                    continuingIndex: scenario == 'continuing' ? 7 : 0,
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
                        studyTime: DailyStudyTime(goalMinutes:
                            scenario == 'warmup' || scenario == 'empty' ? null : 15),
                        completedLessons: 0,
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
                  Text('Cards ${(state.extra as Map)['mode']} at '
                      '${(state.extra as Map)['startIndex']}')),
          GoRoute(
              path: '/learning',
              builder: (_, __) => const Text('Default catalog')),
        ]);
        addTearDown(router.dispose);
        await tester.pumpWidget(
            MaterialApp.router(
                theme: AppTheme.lightTheme,
                routerConfig: router,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(width == 320 ? 1.4 : 1),
                  ),
                  child: child!,
                ),
            ));
        await tester.pumpAndSettle();
        if (scenario == 'warmup') {
          expect(find.text('Thử một bài khởi động'), findsOneWidget);
          expect(find.text('Tự chọn bài'), findsOneWidget);
          expect(find.text('Chưa đặt mục tiêu phút học.'), findsOneWidget);
          expect(find.text('0 phút'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        final action = switch (scenario) {
          'continuing' => 'Học tiếp',
          'due' => 'Ôn ngay',
          'preferred' || 'warmup' || 'unknown' => 'Học bài này',
          _ => 'Chọn bài',
        };
        expect(find.text('2 thẻ đến hạn đã lưu'),
            scenario == 'continuing' ? findsOneWidget : findsNothing);
        if (scenario == 'due') {
          expect(find.textContaining('2 thẻ đến hạn đã lưu'), findsOneWidget);
          expect(find.textContaining('kiểm tra thẻ nào có thể ôn'), findsOneWidget);
        }
        if (scenario == 'continuing') {
          expect(find.text('Kiểm tra thẻ có thể ôn khi mở.'), findsOneWidget);
        }
        if (scenario == 'unknown') {
          expect(find.text('Chưa đọc được lịch ôn'), findsOneWidget);
          expect(find.text('Chưa có thẻ đến hạn'), findsNothing);
          expect(find.text('Ôn ngay'), findsNothing);
          await tester.ensureVisible(find.text('Chưa đọc được lịch ôn'));
          await tester.tap(find.text('Chưa đọc được lịch ôn'));
          await tester.pumpAndSettle();
          expect(returns, 1);
          expect(router.canPop(), isFalse);
        } else if (scenario != 'due' && scenario != 'continuing') {
          expect(find.text('Chưa có thẻ đến hạn'), findsOneWidget);
          expect(find.text('Trên thiết bị này'), findsOneWidget);
        }
        await tester.ensureVisible(find.text(action));
        await tester.tap(find.text(action));
        await tester.pumpAndSettle();
        expect(
            find.text(switch (scenario) {
              'preferred' || 'warmup' || 'unknown' => 'Selected fixture-grammar',
              'continuing' => 'Cards study at 7',
              'due' => 'Cards smart_review at 0',
              _ => 'Default catalog'
            }),
            findsOneWidget);
        if (scenario != 'default' && scenario != 'empty') {
          expect(router.canPop(), isTrue);
          router.pop();
          await tester.pumpAndSettle();
          expect(returns, scenario == 'unknown' ? 2 : 1);
          expect(find.text(action), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      });
    }
  }

  for (final width in [320.0, 390.0]) {
    for (final competingReview in [false, true]) {
      testWidgets(
          'Home ${competingReview ? 'resume and due shortcut' : 'lesson CTA'} '
          'launches once at ${width.toInt()} dp', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var returns = 0;
        final router = GoRouter(routes: [
          GoRoute(
            path: '/',
            builder: (_, __) => Scaffold(
              body: SingleChildScrollView(
                child: HomeFoundation(
                  onActivityReturned: () async {
                    returns++;
                  },
                  data: HomeSnapshot(
                    streak: 0,
                    continuingDeck: competingReview ? 'A1' : null,
                    continuingIndex: 7,
                    dueCount: competingReview ? 2 : 0,
                    firstLesson: const FirstLessonSuggestion(
                      id: 'fixture-grammar',
                      title: 'Existing grammar fixture',
                      route: '/grammar/lesson',
                      extra: {'lessonId': 'fixture-grammar'},
                    ),
                    roadmap: const RoadmapDailyGoalSummary(
                      studyTime: DailyStudyTime(goalMinutes: 15),
                      completedLessons: 0,
                      subtitle: '',
                      nextLessonId: '',
                      nextLessonTitle: '',
                      nextLessonRoute: '/learning',
                    ),
                  ),
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/grammar/lesson',
            builder: (_, state) => const Scaffold(body: Text('Lesson opened')),
          ),
          GoRoute(
            path: '/flashcard-review',
            builder: (_, state) => Scaffold(
              body: Text('Cards ${(state.extra as Map)['mode']} at '
                  '${(state.extra as Map)['startIndex']}'),
            ),
          ),
        ]);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          theme: AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(width == 320 ? 1.4 : 1),
            ),
            child: child!,
          ),
        ));
        await tester.pumpAndSettle();

        final label = competingReview ? 'Học tiếp' : 'Học bài này';
        final action = find.text(label);
        await tester.ensureVisible(action);
        final primary = tester.widget<HubAction>(
          find.byWidgetPredicate((w) => w is HubAction && w.label == label),
        );
        final second = competingReview
            ? tester
                .widget<HubTile>(
                  find.byWidgetPredicate(
                    (w) => w is HubTile && w.title == '2 thẻ đến hạn đã lưu',
                  ),
                )
                .onTap!
            : primary.onPressed;

        // The next pointer/action can already be queued before the route
        // transition paints. Deliver both callbacks with no intervening frame.
        primary.onPressed();
        second();
        await tester.pumpAndSettle();
        final destination =
            competingReview ? 'Cards study at 7' : 'Lesson opened';
        expect(find.text(destination), findsOneWidget);
        expect(find.text('Cards smart_review at 0'), findsNothing);
        expect(router.canPop(), isTrue);
        router.pop();
        await tester.pumpAndSettle();
        expect(router.canPop(), isFalse);
        expect(find.text(label), findsOneWidget);
        expect(returns, 1);

        // A later deliberate launch remains possible after the first returns.
        await tester.ensureVisible(action);
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(find.text(destination), findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();
        expect(router.canPop(), isFalse);
        expect(returns, 2);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final roundTrip in [false, true]) {
    testWidgets('Home grammar launch retains the displayed owner generation '
        'during account change (roundTrip=$roundTrip)', (tester) async {
      final scope = UserScope.forTesting()..selectForTesting('owner-a');
      addTearDown(scope.dispose);
      final lease = scope.capture();
      const lesson = FirstLessonSuggestion(
        id: 'fixture-grammar',
        title: 'Grammar fixture',
        route: '/grammar/lesson',
        extra: {'lessonId': 'fixture-grammar', 'initialSubtopicIndex': 0},
      );
      Object? routeExtra;
      var returns = 0;
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => Scaffold(
            body: SingleChildScrollView(
              child: HomeFoundation(
                onActivityReturned: () async { returns++; },
                data: HomeSnapshot(
                  ownerLease: lease,
                  streak: 0,
                  dueCount: 0,
                  firstLesson: lesson,
                  roadmap: const RoadmapDailyGoalSummary(
                    studyTime: DailyStudyTime(goalMinutes: 15),
                    completedLessons: 0,
                    subtitle: '',
                    nextLessonId: '',
                    nextLessonTitle: '',
                    nextLessonRoute: '/learning',
                  ),
                ),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/grammar/lesson',
          builder: (_, state) {
            routeExtra = state.extra;
            return const Scaffold(body: Text('Grammar route mounted'));
          },
        ),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
      ));
      await tester.pumpAndSettle();
      final primary = tester.widget<HubAction>(
        find.byWidgetPredicate((w) => w is HubAction && w.label == 'Học bài này'),
      );
      primary.onPressed();
      // Switch before the next route paints, as a retained learner action
      // may be in the navigation queue when auth changes.
      scope.selectForTesting('owner-b');
      if (roundTrip) scope.selectForTesting('owner-a');
      await tester.pumpAndSettle();
      expect(find.text('Grammar route mounted'), findsOneWidget);
      final extra = routeExtra as Map;
      expect(extra['lessonId'], 'fixture-grammar');
      expect(extra['initialSubtopicIndex'], 0);
      expect(extra['launchLease'], same(lease));
      expect((extra['launchLease'] as UserLease).isCurrent, isFalse);
      expect((lesson.extra as Map).length, 2);
      router.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      // Stale Home intentionally renders an indeterminate loader until the
      // auth root replaces it. Do not wait for that animation to settle.
      expect(find.text('Học bài này'), findsNothing);
      expect(router.canPop(), isFalse);
      expect(returns, 0);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('stale saved due snapshot cannot launch a review for another owner',
      (tester) async {
    final scope = UserScope.forTesting()..selectForTesting('owner-a');
    addTearDown(scope.dispose);
    final lease = scope.capture();
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => Scaffold(
          body: SingleChildScrollView(
            child: HomeFoundation(
              data: HomeSnapshot(
                ownerLease: lease,
                streak: 0,
                dueCount: 2,
                roadmap: const RoadmapDailyGoalSummary(
                  studyTime: DailyStudyTime(goalMinutes: 15),
                  completedLessons: 0,
                  subtitle: '',
                  nextLessonId: '',
                  nextLessonTitle: '',
                  nextLessonRoute: '/learning',
                ),
              ),
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/flashcard-review',
        builder: (_, __) => const Text('Review launched'),
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: AppTheme.lightTheme,
      routerConfig: router,
    ));
    await tester.pumpAndSettle();
    final action = find.text('Ôn ngay');
    expect(action, findsOneWidget);
    await tester.ensureVisible(action);
    scope.selectForTesting('owner-b');
    // Even if a stale button were momentarily retained until the auth root
    // rebuilds, its captured lease must stop navigation.
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.text('Review launched'), findsNothing);
    expect(router.canPop(), isFalse);
    expect(tester.takeException(), isNull);
  });
}
