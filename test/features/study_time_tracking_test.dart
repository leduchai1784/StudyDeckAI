import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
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
  
  // No 10-second sampling tick: the only observed interval is flushed on
  // the marked practice route's exit. A transient storage failure retains it.
  Future<({
    UserScope scope,
    StudyTimeLedger ledger,
    StudyTimeNavigatorObserver observer,
    _TrackingClock clock,
    _FailingTrackingStore store,
  })> failedRouteExit(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final originalStore = SharedPreferencesStorePlatform.instance;
    final store = _FailingTrackingStore();
    SharedPreferencesStorePlatform.instance = store;
    addTearDown(() => SharedPreferencesStorePlatform.instance = originalStore);
    final scope = UserScope.forTesting()..selectForTesting('retry-A');
    addTearDown(scope.dispose);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final clock = _TrackingClock(DateTime(2026, 12, 24, 9));
    final ledger = StudyTimeLedger(scope: scope, now: () => clock.now);
    final observer = StudyTimeNavigatorObserver();
    final meter = StudyTimeMeter(
        elapsedMilliseconds: () => clock.elapsed, wallNow: () => clock.now);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: nav,
      navigatorObservers: [observer],
      builder: (_, child) => StudyTimeTracking(
          active: observer.active, observer: observer, ledger: ledger,
          meter: meter, child: child!),
      home: const Scaffold(body: Text('Home')),
    ));
    nav.currentState!.push(MaterialPageRoute<void>(
      settings: activeStudyRouteSettings,
      builder: (_) => const Scaffold(body: Text('Practice')),
    ));
    await tester.pumpAndSettle();
    await clock.advance(tester, const Duration(seconds: 5));
    expect(store.writeAttempts, 0);
    store.failures = 1;
    nav.currentState!.pop();
    await tester.pumpAndSettle();
    expect(observer.active.value, isFalse);
    expect(find.text('Home'), findsOneWidget);
    await tester.runAsync(() async {
      expect((await ledger.today()).milliseconds, 0);
    });
    await tester.pump();
    expect(store.writeAttempts, 1);
    return (scope: scope, ledger: ledger, observer: observer,
        clock: clock, store: store);
  }

  testWidgets('failed final route flush retries only observed time on idle Home',
      (tester) async {
    final f = await failedRouteExit(tester);
    // No navigation, lifecycle event, or pointer/keyboard input here.
    await f.clock.advance(tester, const Duration(minutes: 1));
    await tester.runAsync(() async {
      expect((await f.ledger.today()).milliseconds, 5000);
    });
    await tester.pump();
    expect(f.store.writeAttempts, 2);
    await f.clock.advance(tester, const Duration(minutes: 1));
    await tester.runAsync(() async {
      expect((await f.ledger.today()).milliseconds, 5000);
    });
    expect(f.store.writeAttempts, 2);
    await tester.pumpWidget(const SizedBox());
    f.observer.active.dispose();
    f.observer.revision.dispose();
  });

  testWidgets('failed pending flush does not retry while app is backgrounded',
      (tester) async {
    final f = await failedRouteExit(tester);
    // The pause transition makes one final best-effort save. Fail that too;
    // no periodic retry may happen while the browser/app stays backgrounded.
    f.store.failures = 1;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    await tester.runAsync(() async {
      expect((await f.ledger.today()).milliseconds, 0);
    });
    await tester.pump();
    expect(f.store.writeAttempts, 2);
    await f.clock.advance(tester, const Duration(minutes: 2));
    expect(f.store.writeAttempts, 2);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.runAsync(() async {
      expect((await f.ledger.today()).milliseconds, 5000);
    });
    expect(f.store.writeAttempts, 3);
    await f.clock.advance(tester, const Duration(minutes: 1));
    expect(f.store.writeAttempts, 3);
    await tester.pumpWidget(const SizedBox());
    f.observer.active.dispose();
    f.observer.revision.dispose();
  });

  testWidgets('old account pending interval cannot retry into a new account',
      (tester) async {
    final f = await failedRouteExit(tester);
    f.scope.selectForTesting('retry-B');
    await f.clock.advance(tester, const Duration(minutes: 1));
    await tester.runAsync(() async {
      final next = StudyTimeLedger(scope: f.scope, now: () => f.clock.now);
      expect((await next.today()).milliseconds, 0);
    });
    expect(f.store.writeAttempts, 1);
    f.scope.selectForTesting('retry-A');
    // Even signing back into A does not authorize the old generation.
    await tester.runAsync(() async {
      final fresh = StudyTimeLedger(scope: f.scope, now: () => f.clock.now);
      expect((await fresh.today()).milliseconds, 0);
    });
    await f.clock.advance(tester, const Duration(minutes: 1));
    await tester.pumpWidget(const SizedBox());
    expect(f.store.writeAttempts, 1);
    f.observer.active.dispose();
    f.observer.revision.dispose();
  });

  testWidgets('disposing tracker cancels any further pending retry',
      (tester) async {
    final f = await failedRouteExit(tester);
    // Disposal can attempt one final save but must not keep a retry timer.
    f.store.failures = 1;
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      expect((await f.ledger.today()).milliseconds, 0);
    });
    await tester.pump();
    expect(f.store.writeAttempts, 2);
    await f.clock.advance(tester, const Duration(minutes: 2));
    expect(f.store.writeAttempts, 2);
    f.observer.active.dispose();
    f.observer.revision.dispose();
  });

  testWidgets('untouched foreground Home refreshes only at local midnight', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final scope = UserScope.forTesting()..selectForTesting('midnight-home');
    addTearDown(scope.dispose);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final clock = _TrackingClock(DateTime(2026, 12, 24, 23, 59, 55));
    final ledger = StudyTimeLedger(scope: scope, now: () => clock.now);
    final observer = StudyTimeNavigatorObserver();
    final meter = StudyTimeMeter(
        elapsedMilliseconds: () => clock.elapsed, wallNow: () => clock.now);
    final previous = ledger.currentDateKey;

    await tester.runAsync(() => ledger.add({previous: 600000}));
    var refreshes = 0;
    void onRefresh() => refreshes++;
    StudyTimeLedger.changes.addListener(onRefresh);
    addTearDown(() => StudyTimeLedger.changes.removeListener(onRefresh));

    await tester.pumpWidget(MaterialApp(
      navigatorObservers: [observer],
      builder: (_, child) => StudyTimeTracking(
          active: observer.active, observer: observer, ledger: ledger,
          meter: meter, child: child!),
      home: const Scaffold(body: Text('Home')),
    ));
    expect(observer.active.value, isFalse);
    await clock.advance(tester, const Duration(seconds: 4));
    expect(refreshes, 0);
    await clock.advance(tester, const Duration(seconds: 1));
    expect(refreshes, 1);
    await tester.runAsync(() async {
      expect((await ledger.today(goalMinutes: 30)).label, '0/30 phút');
    });
    await clock.advance(tester, const Duration(minutes: 1));
    expect(refreshes, 1);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      expect((await ledger.today()).milliseconds, 0);
      clock.now = DateTime(2026, 12, 24, 23, 59, 55);
      expect((await ledger.today()).milliseconds, 600000);
    });
    observer.active.dispose();
    observer.revision.dispose();
  });

  testWidgets('date refresh never credits time or restarts an idle timer', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final scope = UserScope.forTesting()..selectForTesting('midnight-learning');
    addTearDown(scope.dispose);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final clock = _TrackingClock(DateTime(2026, 12, 24, 23, 59, 55));
    final ledger = StudyTimeLedger(scope: scope, now: () => clock.now);
    final active = ValueNotifier(true);
    final meter = StudyTimeMeter(
        elapsedMilliseconds: () => clock.elapsed, wallNow: () => clock.now,
        idleLimit: const Duration(seconds: 7));
    var refreshes = 0;
    void onRefresh() => refreshes++;
    StudyTimeLedger.changes.addListener(onRefresh);
    addTearDown(() => StudyTimeLedger.changes.removeListener(onRefresh));

    await tester.pumpWidget(MaterialApp(
      builder: (_, child) => StudyTimeTracking(
          active: active, ledger: ledger, meter: meter, child: child!),
      home: const Scaffold(body: Text('Learning')),
    ));
    await clock.advance(tester, const Duration(seconds: 5));
    expect(refreshes, 1); // display refresh, not a write or an interaction
    await tester.runAsync(() async {
      expect((await ledger.today()).milliseconds, 0);
    });
    await clock.advance(tester, const Duration(seconds: 5));
    await clock.advance(tester, const Duration(seconds: 10));
    active.value = false;
    await tester.pump();
    await tester.pumpWidget(const SizedBox());

    // Only seven seconds of activity, split across the civil dates.
    await tester.runAsync(() async {
      expect((await ledger.today()).milliseconds, 2000);
      clock.now = DateTime(2026, 12, 24, 23, 59, 55);
      expect((await ledger.today()).milliseconds, 5000);
    });
    active.dispose();
  });

  testWidgets('background stops date refresh; resume refreshes and stale scope does not', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final scope = UserScope.forTesting()..selectForTesting('old-owner');
    addTearDown(scope.dispose);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final clock = _TrackingClock(DateTime(2026, 12, 24, 23, 59, 55));
    final ledger = StudyTimeLedger(scope: scope, now: () => clock.now);
    final active = ValueNotifier(false);
    final meter = StudyTimeMeter(
        elapsedMilliseconds: () => clock.elapsed, wallNow: () => clock.now);
    var refreshes = 0;
    void onRefresh() => refreshes++;
    StudyTimeLedger.changes.addListener(onRefresh);
    addTearDown(() => StudyTimeLedger.changes.removeListener(onRefresh));

    await tester.pumpWidget(MaterialApp(
      builder: (_, child) => StudyTimeTracking(
          active: active, ledger: ledger, meter: meter, child: child!),
      home: const Scaffold(body: Text('Profile')),
    ));
    await clock.advance(tester, const Duration(seconds: 2));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    await clock.advance(tester, const Duration(seconds: 5));
    expect(refreshes, 0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(refreshes, 1);

    scope.selectForTesting('new-owner');
    clock.now = clock.now.add(const Duration(days: 1));
    await clock.advance(tester, const Duration(minutes: 1));
    expect(refreshes, 1);
    await tester.runAsync(() async {
      final next = StudyTimeLedger(scope: scope, now: () => clock.now);
      expect((await next.today()).milliseconds, 0);
    });
    await tester.pumpWidget(const SizedBox());
    active.dispose();
  });

  testWidgets('foreground civil date jump refreshes without creating minutes', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final scope = UserScope.forTesting()..selectForTesting('clock-home');
    addTearDown(scope.dispose);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final clock = _TrackingClock(DateTime(2026, 12, 24, 9));
    final ledger = StudyTimeLedger(scope: scope, now: () => clock.now);
    final active = ValueNotifier(false);
    final meter = StudyTimeMeter(
        elapsedMilliseconds: () => clock.elapsed, wallNow: () => clock.now);
    var refreshes = 0;
    void onRefresh() => refreshes++;
    StudyTimeLedger.changes.addListener(onRefresh);
    addTearDown(() => StudyTimeLedger.changes.removeListener(onRefresh));
    await tester.pumpWidget(MaterialApp(
      builder: (_, child) => StudyTimeTracking(
          active: active, ledger: ledger, meter: meter, child: child!),
      home: const Scaffold(body: Text('Home')),
    ));

    clock.now = clock.now.add(const Duration(days: 1));
    await clock.advance(tester, const Duration(minutes: 1));
    expect(refreshes, 1);
    await tester.runAsync(() async {
      expect((await ledger.today()).milliseconds, 0);
    });
    await tester.pumpWidget(const SizedBox());
    active.dispose();
  });

}

class _TrackingClock {
  _TrackingClock(this.now);
  DateTime now;
  int elapsed = 0;

  Future<void> advance(WidgetTester tester, Duration duration) async {
    elapsed += duration.inMilliseconds;
    now = now.add(duration);
    await tester.pump(duration);
    await tester.pump();
  }
}

class _FailingTrackingStore extends InMemorySharedPreferencesStore {
  _FailingTrackingStore() : super.empty();

  int failures = 0;
  int writeAttempts = 0;

  @override
  Future<bool> setValue(String type, String key, Object value) async {
    writeAttempts++;
    if (failures > 0) {
      failures--;
      return false;
    }
    return super.setValue(type, key, value);
  }
}
