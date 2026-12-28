import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/study_time_tracking.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/skills/reading/screens/cloud_reading_screen.dart';
import 'package:studydeck_ai/features/skills/reading/screens/reading_original_practice_screen.dart';
import 'package:studydeck_ai/features/skills/reading/screens/original_reading_review_entry.dart';
import 'package:studydeck_ai/services/original_reading_review_recommendation.dart';
import 'package:studydeck_ai/services/practice_review_deadline.dart';
import 'package:studydeck_ai/services/reading_original_receipts.dart';
import 'package:studydeck_ai/services/study_time_service.dart';
import 'package:studydeck_ai/shared/widgets/learning_ui.dart';
import 'cloud_reading_screen_test.dart' show FixtureReadingService;

class _Clock {
  DateTime now = DateTime(2026, 12, 28, 10);
  int elapsed = 0;

  Future<void> advance(WidgetTester tester, int seconds) async {
    elapsed += seconds * 1000;
    now = now.add(Duration(seconds: seconds));
    await tester.pump(Duration(seconds: seconds));
    await tester.pump();
  }
}

class _Harness {
  _Harness(this.clock)
      : ledger = StudyTimeLedger(now: () => clock.now),
        meter = StudyTimeMeter(
          elapsedMilliseconds: () => clock.elapsed,
          wallNow: () => clock.now,
        );

  final _Clock clock;
  final StudyTimeNavigatorObserver observer = StudyTimeNavigatorObserver();
  final StudyTimeLedger ledger;
  final StudyTimeMeter meter;

  Future<void> mount(WidgetTester tester, double width,
      List<RouteBase> routes) async {
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final router = GoRouter(
      initialLocation: '/',
      observers: [observer],
      routes: routes,
    );
    // Unmount the tracking layer before disposing its observer.
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
      observer.active.dispose();
      observer.revision.dispose();
    });
    await tester.pumpWidget(MaterialApp.router(
      routerConfig: router,
      theme: AppTheme.lightTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.5)),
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
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<int> today(WidgetTester tester) async =>
      (await tester.runAsync(() => ledger.today()))!.milliseconds;
}

// Archived component regression only. The production URL is retired and
// never instantiates these screens; keep old receipt/timing mechanics tested
// without a runtime flag to enable authored lessons.
GoRoute _archivedReadingFixtureRoute() => GoRoute(
  path: '/reading/studydeck-practice',
  pageBuilder: (_, state) {
    final launch = state.extra;
    return MaterialPage<void>(key: state.pageKey,
      child: launch is OriginalReadingReviewLaunch
          ? OriginalReadingReviewEntry(launch: launch)
          : ReadingOriginalPracticeScreen(
              returnLabel: 'Quay lại',
              ownerLease: launch as UserLease? ?? UserScope.instance.capture(),
            ),
    );
  },
);

Widget _archivedCatalogFixture(BuildContext context) => Scaffold(
  body: Column(children: [
    TextButton(
      key: const ValueKey('reading-original-entry'),
      onPressed: () => Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => const ReadingOriginalPracticeScreen(),
      )),
      child: const Text('Archived six-question fixture'),
    ),
    TextButton(
      key: const ValueKey('reading-original-extended-entry'),
      onPressed: () {
        final lease = UserScope.instance.capture();
        Navigator.of(context).push<void>(MaterialPageRoute(
          builder: (_) => ReadingOriginalPracticeScreen(
            extended: true, ownerLease: lease),
        ));
      },
      child: const Text('Archived forty-question fixture'),
    ),
  ]),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('reading-time-owner');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  testWidgets('production retired Reading URL never counts learning or writes a receipt',
      (tester) async {
    final clock = _Clock();
    final harness = _Harness(clock);
    final route = userRoutes.whereType<GoRoute>().singleWhere(
        (route) => route.path == '/reading/studydeck-practice');
    await harness.mount(tester, 390, [
      GoRoute(path: '/', builder: (context, _) => Scaffold(
        body: TextButton(
          onPressed: () => context.push('/reading/studydeck-practice'),
          child: const Text('Retired reading URL'),
        ),
      )),
      route,
      GoRoute(path: '/reading', builder: (_, __) =>
          CloudReadingScreen(service: FixtureReadingService())),
    ]);
    await harness.tap(tester, find.text('Retired reading URL'));
    expect(find.byType(CloudReadingScreen), findsOneWidget);
    expect(find.byType(ReadingOriginalPracticeScreen), findsNothing);
    expect(harness.observer.active.value, isFalse);
    await clock.advance(tester, 20);
    expect(await harness.today(tester), 0);
    expect(await ReadingOriginalReceipts().read(), isEmpty);
    UserScope.instance.selectForTesting('reading-other');
    await tester.pumpAndSettle();
    await clock.advance(tester, 20);
    expect((await StudyTimeLedger(now: () => clock.now).today()).milliseconds, 0);
    expect(await ReadingOriginalReceipts().read(), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('archived Reading fixture excludes revalidation and blocked receipt save',
      (tester) async {
    final clock = _Clock();
    final harness = _Harness(clock);
    final observed = ReadingOriginalReceipt.fromAnswers(
      attemptId: ReadingOriginalReceipt.newAttemptId(),
      receivedAt: clock.now.toUtc().subtract(const Duration(minutes: 2)),
      answers: {0: 0, 1: 0, 2: 0},
    );
    Completer<List<ReadingOriginalReceipt>>? gate;
    final recommendation = OriginalReadingReviewRecommendation(
      now: () => clock.now,
      readHistory: () => gate?.future ?? Future.value([observed]),
    );
    final target = (await recommendation.resolve(observed,
        PracticeReviewDeadline(const Duration(seconds: 3))))!;
    final route = _archivedReadingFixtureRoute();
    await harness.mount(tester, 390, [
      GoRoute(path: '/', builder: (context, _) => Scaffold(
        body: TextButton(
          onPressed: () => context.push(target.lesson.route,
              extra: target.lesson.extra),
          child: const Text('Open exact reading'),
        ),
      )),
      route,
    ]);

    gate = Completer<List<ReadingOriginalReceipt>>();
    await tester.tap(find.text('Open exact reading'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byWidgetPredicate((widget) => widget is LearningStatePanel &&
        widget.kind == LearningStateKind.loading), findsOneWidget);
    expect(harness.observer.active.value, isFalse);
    await clock.advance(tester, 2);
    gate.complete([observed]);
    gate = null;
    await tester.pumpAndSettle();
    expect(find.text('Đã trả lời 0/40'), findsOneWidget);
    expect(harness.observer.active.value, isTrue);
    await clock.advance(tester, 5); // actual passage

    await harness.tap(tester,
        find.byKey(const ValueKey('reading-original-questions')));
    await harness.tap(tester,
        find.byKey(const ValueKey('reading-original-answer-0-0')));
    await harness.tap(tester,
        find.byKey(const ValueKey('reading-original-jump')));
    expect(find.text('Chọn câu hỏi'), findsOneWidget);
    expect(harness.observer.active.value, isFalse);
    await clock.advance(tester, 10); // question grid is not practice
    final last = find.byKey(const ValueKey('reading-original-jump-39'));
    if (last.evaluate().isEmpty) {
      await tester.scrollUntilVisible(last, 250,
          scrollable: find.descendant(of: find.byType(BottomSheet),
              matching: find.byType(Scrollable)).first);
    }
    await harness.tap(tester, last);
    expect(harness.observer.active.value, isTrue);
    await clock.advance(tester, 5); // actual question

    await harness.tap(tester, find.text('Nộp bài'));
    expect(find.text('Còn 39 câu bỏ trống.'), findsOneWidget);
    expect(harness.observer.active.value, isFalse);
    await clock.advance(tester, 10);

    // Hold the actual account storage queue, keeping the receipt write pending
    // after confirmation. No production backend or score is touched.
    final entered = Completer<void>();
    final release = Completer<void>();
    final storage = UserScopedStorage();
    final blocked = storage.run(() async {
      entered.complete();
      await release.future;
    });
    try {
      for (var i = 0; i < 40 && !entered.isCompleted; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(entered.isCompleted, isTrue);
      await harness.tap(tester, find.descendant(
        of: find.byType(AlertDialog), matching: find.text('Nộp bài'),
      ));
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(ReadingOriginalPracticeScreen), findsOneWidget);
      expect(find.text('Tổng kết bài đọc'), findsNothing);
      expect(harness.observer.active.value, isFalse);
      await clock.advance(tester, 20); // blocked save, not learning
    } finally {
      release.complete();
      await blocked;
    }
    await tester.pumpAndSettle();
    expect(find.text('Tổng kết bài đọc'), findsOneWidget);
    expect(find.text('Đã lưu kết quả luyện tập trên thiết bị này.'), findsOneWidget);
    expect(harness.observer.active.value, isFalse);
    expect(await harness.today(tester), 10000);

    final receipts = ReadingOriginalReceipts();
    final rows = await receipts.read();
    expect(rows.single.answered, 1);
    await clock.advance(tester, 15); // summary only
    final review = find.byKey(const ValueKey('reading-original-review-question-0'));
    if (review.evaluate().isEmpty) {
      await tester.scrollUntilVisible(review, 250,
          scrollable: find.descendant(
              of: find.byKey(const PageStorageKey('reading-original-summary')),
              matching: find.byType(Scrollable)).first);
    }
    await harness.tap(tester, review);
    expect(harness.observer.active.value, isTrue);
    await clock.advance(tester, 5); // actual answer/explanation review
    await harness.tap(tester, find.byTooltip('Quay lại'));
    expect(harness.observer.active.value, isFalse);
    expect(await harness.today(tester), 15000);
    expect((await receipts.read()).single.attemptId, rows.single.attemptId);

    final retry = find.text('Luyện lại');
    if (retry.evaluate().isEmpty) {
      await tester.scrollUntilVisible(retry, 400,
          maxScrolls: 50,
          scrollable: find.descendant(
              of: find.byKey(const PageStorageKey('reading-original-summary')),
              matching: find.byType(Scrollable)).first);
    }
    await harness.tap(tester, retry);
    expect(find.text('Đã trả lời 0/40'), findsOneWidget);
    expect(harness.observer.active.value, isTrue);
    await clock.advance(tester, 3);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(harness.observer.active.value, isFalse);
    expect(await harness.today(tester), 18000);
    expect((await receipts.read()).length, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('archived Reading components count only current account',
      (tester) async {
    final clock = _Clock();
    final harness = _Harness(clock);
    await harness.mount(tester, 320, [
      GoRoute(path: '/', builder: (context, _) => Scaffold(
        body: Column(children: [
          TextButton(
            onPressed: () => context.push('/reading/studydeck-practice'),
            child: const Text('Open direct reading'),
          ),
          TextButton(
            onPressed: () => context.push('/reading'),
            child: const Text('Open reading catalog'),
          ),
        ]),
      )),
      _archivedReadingFixtureRoute(),
      GoRoute(path: '/reading', builder: (context, _) =>
          _archivedCatalogFixture(context)),
    ]);

    await harness.tap(tester, find.text('Open direct reading'));
    expect(find.text('Đã trả lời 0/6'), findsOneWidget);
    expect(harness.observer.active.value, isTrue);
    await clock.advance(tester, 5);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(harness.observer.active.value, isFalse);
    await clock.advance(tester, 10);
    expect(await harness.today(tester), 5000);

    await harness.tap(tester, find.text('Open reading catalog'));
    expect(harness.observer.active.value, isFalse);
    await harness.tap(tester,
        find.byKey(const ValueKey('reading-original-entry')));
    expect(find.text('Đã trả lời 0/6'), findsOneWidget);
    expect(harness.observer.active.value, isTrue);
    await clock.advance(tester, 5);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(harness.observer.active.value, isFalse);
    expect(await harness.today(tester), 10000);

    final extended = find.byKey(const ValueKey('reading-original-extended-entry'));
    if (extended.evaluate().isEmpty) {
      await tester.scrollUntilVisible(extended, 300,
          scrollable: find.byType(Scrollable).first);
    }
    await harness.tap(tester, extended);
    expect(find.text('Đã trả lời 0/40'), findsOneWidget);
    expect(harness.observer.active.value, isTrue);
    await clock.advance(tester, 5);
    // Flush actual time by leaving the active phase before invalidating A.
    await harness.tap(tester,
        find.byKey(const ValueKey('reading-original-jump')));
    expect(harness.observer.active.value, isFalse);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(harness.observer.active.value, isTrue);
    expect(await harness.today(tester), 15000);

    UserScope.instance.selectForTesting('reading-other');
    await tester.pumpAndSettle();
    expect(find.text('Tài khoản đã thay đổi. Hãy mở lại bài.'), findsOneWidget);
    expect(harness.observer.active.value, isFalse);
    await clock.advance(tester, 20);
    final otherLedger = StudyTimeLedger(now: () => clock.now);
    expect((await otherLedger.today()).milliseconds, 0);
    UserScope.instance.selectForTesting('reading-time-owner');
    await tester.pumpAndSettle();
    expect(harness.observer.active.value, isFalse);
    expect(find.text('Tài khoản đã thay đổi. Hãy mở lại bài.'), findsOneWidget);
    final fresh = StudyTimeLedger(now: () => clock.now);
    expect((await fresh.today()).milliseconds, 15000);
    expect((await ReadingOriginalReceipts().read()), isEmpty);
    expect(tester.takeException(), isNull);
  });
  testWidgets('archived short practice expires its retained unscored route',
      (tester) async {
    final clock = _Clock();
    final harness = _Harness(clock);
    await harness.mount(tester, 390, [
      GoRoute(path: '/', builder: (context, _) =>
          _archivedCatalogFixture(context)),
    ]);
    await harness.tap(tester,
        find.byKey(const ValueKey('reading-original-entry')));
    expect(find.text('Đã trả lời 0/6'), findsOneWidget);
    expect(harness.observer.active.value, isTrue);
    await clock.advance(tester, 10);
    expect(await harness.today(tester), 10000);

    // This legacy catalog entry used to omit ownerLease. A retained route
    // must not remain active or reveal its old session to a new account.
    UserScope.instance.selectForTesting('reading-other');
    await tester.pumpAndSettle();
    expect(find.text('Tài khoản đã thay đổi. Hãy mở lại bài.'), findsOneWidget);
    expect(find.text('Đã trả lời 0/6'), findsNothing);
    expect(harness.observer.active.value, isFalse);
    await clock.advance(tester, 20);
    expect((await StudyTimeLedger(now: () => clock.now).today()).milliseconds, 0);
    UserScope.instance.selectForTesting('reading-time-owner');
    await tester.pumpAndSettle();
    expect(harness.observer.active.value, isFalse);
    expect((await StudyTimeLedger(now: () => clock.now).today()).milliseconds,
        10000);
    expect(await ReadingOriginalReceipts().read(), isEmpty);
    expect(tester.takeException(), isNull);
  });

}
