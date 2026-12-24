import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/study_time_tracking.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/services/study_time_service.dart';
import 'package:studydeck_ai/shared/widgets/study_time_goal_progress.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    testWidgets('actual route coverage and time display at $width',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final scope = UserScope.forTesting()..selectForTesting('learner');
      addTearDown(scope.dispose);
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      var now = DateTime(2026, 12, 24, 9);
      var elapsed = 0;
      final ledger = StudyTimeLedger(scope: scope, now: () => now);
      final observer = StudyTimeNavigatorObserver();
      final meter = StudyTimeMeter(
          elapsedMilliseconds: () => elapsed, wallNow: () => now);
      final key = GlobalKey<NavigatorState>();
      await tester.pumpWidget(MaterialApp(
        navigatorKey: key,
        navigatorObservers: [observer],
        builder: (_, child) => StudyTimeTracking(
            active: observer.active, ledger: ledger, meter: meter,
            child: child!),
        home: const Scaffold(body: Text('Home')),
      ));
      Future<void> advance(int seconds) async {
        elapsed += seconds * 1000;
        now = now.add(Duration(seconds: seconds));
        await tester.pump(Duration(seconds: seconds));
        await tester.pump();
      }

      await advance(10); // not studying
      key.currentState!.push(MaterialPageRoute<void>(
          settings: activeStudyRouteSettings,
          builder: (_) => const Scaffold(body: Text('Learning'))));
      await tester.pumpAndSettle();
      await advance(20);
      key.currentState!.push(MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Settings'))));
      await tester.pumpAndSettle();
      await advance(20); // covered lesson does not count
      key.currentState!.pop();
      await tester.pumpAndSettle();
      await advance(20);
      key.currentState!.pop();
      await tester.pumpAndSettle();

      // Pump and read after the scoped store finishes the route-exit batch.
      await tester.runAsync(() async {
        final time = await ledger.today(goalMinutes: 30);
        expect(time.milliseconds, 40000);
      });

      await tester.pumpWidget(const MaterialApp(
          home: Scaffold(body: Padding(
            padding: EdgeInsets.all(16),
            child: StudyTimeGoalProgress(
              time: DailyStudyTime(milliseconds: 600000, goalMinutes: 30)),
          ))));
      expect(find.text('10/30 phút'), findsOneWidget);
      expect(tester.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator)).value, closeTo(1/3, .00001));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      observer.active.dispose();
      observer.revision.dispose();
    });
  }
  testWidgets('same route phase ignores catalog and covered content', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final scope = UserScope.forTesting()..selectForTesting('phase');
    addTearDown(scope.dispose);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    var now = DateTime(2026, 12, 24, 9);
    var elapsed = 0;
    var studying = false;
    final ledger = StudyTimeLedger(scope: scope, now: () => now);
    final observer = StudyTimeNavigatorObserver();
    final meter = StudyTimeMeter(
        elapsedMilliseconds: () => elapsed, wallNow: () => now);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: nav,
      navigatorObservers: [observer],
      builder: (_, child) => StudyTimeTracking(
          active: observer.active, observer: observer, ledger: ledger,
          meter: meter, child: child!),
      home: StatefulBuilder(builder: (_, update) => StudyTimeRoutePhase(
        active: studying,
        child: Scaffold(body: TextButton(
          onPressed: () => update(() => studying = !studying),
          child: Text(studying ? 'Return to catalog' : 'Open learning'),
        )),
      )),
    ));
    Future<void> advance(int seconds) async {
      elapsed += seconds * 1000;
      now = now.add(Duration(seconds: seconds));
      await tester.pump(Duration(seconds: seconds));
      await tester.pump();
    }
    expect(observer.active.value, isFalse);
    await advance(10);
    await tester.tap(find.text('Open learning'));
    await tester.pumpAndSettle();
    expect(observer.active.value, isTrue);
    await advance(10);
    nav.currentState!.push(MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: Text('Not learning')),
    ));
    await tester.pumpAndSettle();
    expect(observer.active.value, isFalse);
    await advance(20);
    nav.currentState!.pop();
    await tester.pumpAndSettle();
    expect(observer.active.value, isTrue);
    await advance(10);
    await tester.tap(find.text('Return to catalog'));
    await tester.pumpAndSettle();
    expect(observer.active.value, isFalse);
    await advance(10);
    await tester.runAsync(() async {
      expect((await ledger.today()).milliseconds, 20000);
    });
    await tester.pumpWidget(const SizedBox());
    observer.active.dispose();
  });

  testWidgets('Tutor chat excludes an opened but untouched chat', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final scope = UserScope.forTesting()..selectForTesting('chat');
    addTearDown(scope.dispose);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    var now = DateTime(2026, 12, 24, 9);
    var elapsed = 0;
    final ledger = StudyTimeLedger(scope: scope, now: () => now);
    final observer = StudyTimeNavigatorObserver();
    final meter = StudyTimeMeter(
        elapsedMilliseconds: () => elapsed, wallNow: () => now);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: nav,
      navigatorObservers: [observer],
      builder: (_, child) => StudyTimeTracking(
          active: observer.active, observer: observer, ledger: ledger,
          meter: meter, child: child!),
      home: const Scaffold(body: Text('AI overview')),
    ));
    Future<void> advance(int seconds) async {
      elapsed += seconds * 1000;
      now = now.add(Duration(seconds: seconds));
      await tester.pump(Duration(seconds: seconds));
      await tester.pump();
    }
    nav.currentState!.push(MaterialPageRoute<void>(
      settings: activeStudyInteractionRouteSettings,
      builder: (_) => Scaffold(body: TextButton(
          onPressed: () {}, child: const Text('Question'))),
    ));
    await tester.pumpAndSettle();
    await advance(20);
    await tester.tap(find.text('Question'));
    await advance(10);
    nav.currentState!.pop();
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      expect((await ledger.today()).milliseconds, 10000);
    });
    await tester.pumpWidget(const SizedBox());
    observer.active.dispose();
    observer.revision.dispose();
  });

  testWidgets('IME edits extend active time, focused but idle editor does not',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final scope = UserScope.forTesting()..selectForTesting('editor');
    addTearDown(scope.dispose);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    var now = DateTime(2026, 12, 24, 9);
    var elapsed = 0;
    final ledger = StudyTimeLedger(scope: scope, now: () => now);
    final observer = StudyTimeNavigatorObserver();
    final meter = StudyTimeMeter(
        elapsedMilliseconds: () => elapsed,
        wallNow: () => now,
        idleLimit: const Duration(seconds: 15));
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: nav,
      navigatorObservers: [observer],
      builder: (_, child) => StudyTimeTracking(
          observer: observer,
          active: observer.active,
          ledger: ledger,
          meter: meter,
          child: child!),
      home: const Scaffold(body: Text('Home')),
    ));
    nav.currentState!.push(MaterialPageRoute<void>(
      settings: activeStudyRouteSettings,
      builder: (_) => const Scaffold(body: TextField()),
    ));
    await tester.pumpAndSettle();
    await tester.showKeyboard(find.byType(TextField));
    await tester.pump();

    Future<void> advance(int seconds) async {
      elapsed += seconds * 1000;
      now = now.add(Duration(seconds: seconds));
      await tester.pump(Duration(seconds: seconds));
      await tester.pump();
    }

    // Send soft keyboard updates without further touch or hardware keys.
    for (final sample in ['a', 'ab', 'abc']) {
      await advance(10);
      tester.testTextInput.enterText(sample);
      await tester.pump();
    }
    // Controller stays focused but stops changing. Only the remaining 15s
    // idle window can be measured, rather than an indefinite focused editor.
    await advance(10);
    await advance(10);
    await advance(10);
    nav.currentState!.pop();
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      expect((await ledger.today()).milliseconds, 45000);
    });
    await tester.pumpWidget(const SizedBox());
    observer.active.dispose();
    observer.revision.dispose();
  });

}
