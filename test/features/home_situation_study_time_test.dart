import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/study_time_tracking.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/home/screens/home_screen.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';
import 'package:studydeck_ai/shared/widgets/learning_ui.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    testWidgets('Home retired local activities do not alter historical study time at $width',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final scope = UserScope.forTesting()..selectForTesting('daily-home');
      addTearDown(scope.dispose);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      var now = DateTime(2026, 12, 27, 9);
      var elapsed = 0;
      final ledger = StudyTimeLedger(scope: scope, now: () => now);
      await ledger.add({StudyTimeLedger.dateKey(now): 20000});
      final observer = StudyTimeNavigatorObserver();
      final meter = StudyTimeMeter(
          elapsedMilliseconds: () => elapsed, wallNow: () => now);
      final root = GlobalKey<NavigatorState>();
      final router = GoRouter(
        navigatorKey: root,
        observers: [observer],
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (_, __, shell) => Scaffold(body: shell),
            branches: [
              StatefulShellBranch(routes: [
                GoRoute(path: '/', builder: (_, __) => LearningPage(
                  title: 'Trang chủ',
                  showAppBar: false,
                  children: [
                    HomeFoundation(data: HomeSnapshot(
                      ownerLease: scope.capture(),
                      streak: 1,
                      dueCount: 0,
                      roadmap: const RoadmapDailyGoalSummary(
                        studyTime: DailyStudyTime(milliseconds: 20000, goalMinutes: 30),
                        completedLessons: 0,
                        subtitle: '',
                        nextLessonId: '',
                        nextLessonTitle: '',
                        nextLessonRoute: '/learning',
                      ),
                    )),
                  ],
                )),
              ]),
              StatefulShellBranch(routes: [
                GoRoute(path: '/learning', builder: (_, __) =>
                    const Scaffold(body: Text('Published catalog'))),
              ]),
            ],
          ),
        ],
      );
      Future<void> advance(int seconds) async {
        elapsed += seconds * 1000;
        now = now.add(Duration(seconds: seconds));
        await tester.pump(Duration(seconds: seconds));
        await tester.pump();
      }

      try {
        await tester.pumpWidget(MaterialApp.router(
          routerConfig: router,
          theme: width == 320 ? AppTheme.lightTheme : AppTheme.darkTheme,
          builder: (context, child) => StudyTimeTracking(
            active: observer.active,
            observer: observer,
            ledger: ledger,
            meter: meter,
            child: child!,
          ),
        ));
        await tester.pumpAndSettle();
        expect(observer.active.value, isFalse);
        expect(find.text('Thử thách hôm nay'), findsNothing);
        expect(find.text('Luyện tình huống'), findsNothing);
        await advance(30);
        final start = find.text('Chọn bài');
        await tester.ensureVisible(start);
        await tester.tap(start);
        await tester.pumpAndSettle();
        expect(find.text('Published catalog'), findsOneWidget);
        expect(observer.active.value, isFalse);
        await advance(30);
        router.go('/');
        await tester.pumpAndSettle();
        expect(observer.active.value, isFalse);
        await tester.runAsync(() async {
          expect((await ledger.today()).milliseconds, 20000);
          expect(await ledger.recordedDays(), {StudyTimeLedger.dateKey(now)});
        });
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        router.dispose();
        observer.active.dispose();
        observer.revision.dispose();
      }
    });
  }
}
