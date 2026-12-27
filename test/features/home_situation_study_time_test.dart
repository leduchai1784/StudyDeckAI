import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/study_time_tracking.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/home/widgets/home_daily_challenge_card.dart';
import 'package:studydeck_ai/features/home/widgets/home_situation_card.dart';
import 'package:studydeck_ai/features/skills/reading/screens/reading_original_practice_screen.dart';
import 'package:studydeck_ai/services/study_time_service.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    for (final situation in [true, false]) {
      testWidgets(
          'Home nested shell measures real ${situation ? "situation" : "Reading challenge"} at $width',
          (tester) async {
        SharedPreferences.setMockInitialValues({});
        final scope = UserScope.forTesting()..selectForTesting('daily-home');
        addTearDown(scope.dispose);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
        addTearDown(tester.view.reset);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        var now = DateTime(2026, 12, 27, 9);
        var elapsed = 0;
        final ledger = StudyTimeLedger(scope: scope, now: () => now);
        final observer = StudyTimeNavigatorObserver();
        final meter = StudyTimeMeter(
            elapsedMilliseconds: () => elapsed, wallNow: () => now);
        final root = GlobalKey<NavigatorState>();
        final router = GoRouter(
          navigatorKey: root,
          observers: [observer],
          routes: [
            StatefulShellRoute.indexedStack(
              builder: (_, __, navigationShell) => Scaffold(
                body: navigationShell,
                bottomNavigationBar: NavigationBar(
                  selectedIndex: navigationShell.currentIndex,
                  onDestinationSelected: navigationShell.goBranch,
                  destinations: const [
                    NavigationDestination(
                        icon: Icon(Icons.home), label: 'Trang chủ'),
                    NavigationDestination(
                        icon: Icon(Icons.school), label: 'Học tập'),
                  ],
                ),
              ),
              branches: [
                StatefulShellBranch(routes: [
                  GoRoute(
                    path: '/',
                    builder: (_, __) => Scaffold(
                      body: ListView(padding: const EdgeInsets.all(16), children: [
                        if (situation)
                          HomeSituationCard(now: () => now)
                        else
                          HomeDailyChallengeCard(scope: scope),
                      ]),
                    ),
                  ),
                ]),
                StatefulShellBranch(routes: [
                  GoRoute(
                      path: '/learning',
                      builder: (_, __) =>
                          const Scaffold(body: Text('Learning'))),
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
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                  textScaler: const TextScaler.linear(1.5)),
              child: StudyTimeTracking(
                active: observer.active,
                observer: observer,
                ledger: ledger,
                meter: meter,
                child: child!,
              ),
            ),
          ));
          await tester.pumpAndSettle();
          expect(observer.active.value, isFalse);
          await advance(10);
          final entry = find.text(situation ? 'Luyện tình huống' : 'Bắt đầu');
          await tester.ensureVisible(entry);
          await tester.tap(entry);
          await tester.pumpAndSettle();
          final exercise = situation
              ? find.byType(BottomSheet)
              : find.byType(ReadingOriginalPracticeScreen);
          expect(exercise, findsOneWidget);
          expect(observer.active.value, isTrue,
              reason: 'Home exercise must appear on the observed root Navigator');
          await advance(10);

          // A covering dialog is navigation, not active learning. On return
          // the existing exercise becomes active again, without fake credit.
          final cover = showDialog<void>(
            context: tester.element(exercise),
            builder: (_) => AlertDialog(
              content: const Text('Covered exercise'),
              actions: [
                TextButton(
                    onPressed: () => root.currentState!.pop(),
                    child: const Text('Close'))
              ],
            ),
          );
          await tester.pumpAndSettle();
          expect(observer.active.value, isFalse);
          await advance(10);
          await tester.tap(find.text('Close'));
          await tester.pumpAndSettle();
          await cover;
          expect(exercise, findsOneWidget);
          expect(observer.active.value, isTrue);
          await advance(10);

          if (situation) {
            final current = HomeSituation.forDate(now);
            final answer = find.descendant(
                of: exercise, matching: find.text(current.phrase));
            await tester.ensureVisible(answer);
            await tester.tap(answer);
            await tester.pumpAndSettle();
            expect(find.text('Xong'), findsOneWidget);
            expect(observer.active.value, isTrue);
            await tester.ensureVisible(find.text('Xong'));
            await tester.tap(find.text('Xong'));
            await tester.pumpAndSettle();
          } else {
            Future<void> tap(Finder target) async {
              await tester.ensureVisible(target);
              await tester.pumpAndSettle();
              expect(target.hitTestable(), findsOneWidget);
              await tester.tap(target.hitTestable());
              await tester.pumpAndSettle();
            }

            await tap(find.byKey(const ValueKey('reading-original-questions')));
            for (var i = 0; i < 5; i++) {
              await tap(find.text('Câu tiếp'));
            }
            await tap(find.text('Nộp bài'));
            expect(find.text('Còn 6 câu bỏ trống.'), findsOneWidget);
            expect(observer.active.value, isFalse);
            await advance(10);
            await tap(find.descendant(
                of: find.byType(AlertDialog), matching: find.text('Nộp bài')));
            expect(find.text('Tổng kết bài đọc'), findsOneWidget);
            expect(find.text('Đúng 0/6 câu'), findsOneWidget);
            expect(observer.active.value, isFalse,
                reason: 'Viewing only a score must not be credited as study');
            await advance(10);
            final review = find.byKey(
                const ValueKey('reading-original-review-question-0'));
            await tester.scrollUntilVisible(
              review.hitTestable(),
              120,
              scrollable: find.descendant(
                of: find.byKey(const PageStorageKey('reading-original-summary')),
                matching: find.byType(Scrollable),
              ).first,
            );
            await tap(review);
            expect(find.text('Ôn đáp án'), findsOneWidget);
            expect(observer.active.value, isTrue);
            await advance(10);
            final passage = find.text('Xem đoạn bài đọc');
            await tester.scrollUntilVisible(
              passage.hitTestable(),
              120,
              scrollable: find.descendant(
                of: find.byKey(
                    const ValueKey('reading-original-focused-review-0')),
                matching: find.byType(Scrollable),
              ).first,
            );
            await tap(passage);
            expect(find.text('Bài đọc'), findsOneWidget);
            expect(observer.active.value, isTrue);
            await advance(10);
            await tap(find.byTooltip('Quay lại'));
            expect(find.text('Ôn đáp án'), findsOneWidget);
            expect(observer.active.value, isTrue);
            await tap(find.byTooltip('Quay lại'));
            expect(find.text('Tổng kết bài đọc'), findsOneWidget);
            expect(observer.active.value, isFalse);
            await advance(10);
            root.currentState!.pop();
            await tester.pumpAndSettle();
          }
          expect(entry, findsOneWidget);
          expect(observer.active.value, isFalse);
          await advance(10);
          await tester.runAsync(() async {
            expect((await ledger.today()).milliseconds,
                situation ? 20000 : 40000);
            expect(await ledger.recordedDays(),
                {StudyTimeLedger.dateKey(now)});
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
}
