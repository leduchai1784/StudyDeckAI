// Actual Listening reference screen and tracker, synthetic transport/clock.
// No audio playback, external media, real account or score is claimed.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/study_time_tracking.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_test_screen.dart';
import 'package:studydeck_ai/services/study_time_service.dart';

import 'listening_reference_player_test.dart' show AudioFixture, fixture;

void main() {
  for (final (width, scenario) in [(390.0, 'advancing'), (320.0, 'paused')]) {
    testWidgets('current reference audio $scenario study time at $width dp',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final scope = UserScope.instance..selectForTesting('listening-time-A');
      addTearDown(() => scope.selectForTesting(null));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      var now = DateTime(2026, 12, 28, 9);
      var elapsed = 0;
      final ledger = StudyTimeLedger(scope: scope, now: () => now);
      final observer = StudyTimeNavigatorObserver();
      final meter = StudyTimeMeter(
          elapsedMilliseconds: () => elapsed, wallNow: () => now);
      final nav = GlobalKey<NavigatorState>();
      final audio = AudioFixture();
      await tester.pumpWidget(MaterialApp(
        navigatorKey: nav,
        navigatorObservers: [observer],
        theme: AppTheme.lightTheme,
        builder: (_, child) => StudyTimeTracking(
          active: observer.active, observer: observer, ledger: ledger,
          meter: meter, child: child!,
        ),
        home: const Scaffold(body: Text('Catalog')),
      ));
      Future<void> advance(int seconds, {int? position}) async {
        elapsed += seconds * 1000;
        now = now.add(Duration(seconds: seconds));
        await tester.pump(Duration(seconds: seconds));
        if (position != null) audio.positions.add(Duration(seconds: position));
        await tester.pump();
      }
      void background() {
        // Flutter models the real platform's ordered lifecycle transitions.
        // Sending resumed→paused directly asserts in AppLifecycleListener.
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
      }
      void foreground() {
        if (tester.binding.lifecycleState == AppLifecycleState.paused) {
          tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        }
        if (tester.binding.lifecycleState == AppLifecycleState.hidden) {
          tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        }
        if (tester.binding.lifecycleState != AppLifecycleState.resumed) {
          tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        }
      }
      Future<int> total() async => (await tester.runAsync(
          () async => (await ledger.today(goalMinutes: 30)).milliseconds))!;
      Future<void> tap(String tooltip) async {
        final button = find.byTooltip(tooltip);
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
      }
      try {
        nav.currentState!.push(MaterialPageRoute<void>(builder: (_) =>
            ListeningTestScreen(test: fixture(), audioFactory: () => audio)));
        await tester.pumpAndSettle();
        expect(observer.active.value, isTrue);
        await tap('Nghe bản ghi gốc');
        expect(audio.resumes, 1);
        audio.durations.add(const Duration(minutes: 20));
        audio.positions.add(Duration.zero);
        await tester.pump();
        if (scenario == 'advancing') {
          // No touch, keyboard or elapsed-time estimate from the catalogue.
          // Distinct media updates and independent wall/monotonic ticks.
          for (var i = 1; i <= 40; i++) {
            await advance(10, position: i * 10);
          }
          expect(await total(), 400000);
          // A stalled position cannot keep the five-minute idle grace alive.
          for (var i = 1; i <= 36; i++) {
            await advance(10, position: 400);
          }
          expect(await total(), 700000);
          // Invoke the existing seek callback with no pointer interaction:
          // a position jump followed by no progress is not a heartbeat.
          final seek = tester.widget<Slider>(find.byType(Slider));
          seek.onChanged!(600000);
          await tester.pumpAndSettle();
          expect(audio.seeks.last, const Duration(seconds: 600));
          for (var i = 1; i <= 6; i++) {
            await advance(10, position: 600);
          }
          expect(await total(), 700000);
          // The underlying route can still receive plugin notifications
          // after a dialog covers it; no background study credit.
          nav.currentState!.push(MaterialPageRoute<void>(builder: (_) =>
              const Scaffold(body: Text('Covered'))));
          await tester.pumpAndSettle();
          expect(observer.active.value, isFalse);
          for (var i = 1; i <= 6; i++) {
            await advance(10, position: 600 + i * 10);
          }
          expect(await total(), 700000);
          nav.currentState!.pop();
          await tester.pumpAndSettle();
          background();
          for (var i = 1; i <= 6; i++) {
            await advance(10, position: 660 + i * 10);
          }
          expect(await total(), 700000);
          foreground();
        } else {
          // Even an erroneously advancing plugin stream while paused cannot
          // renew the existing normal idle grace after the pause touch.
          await tap('Tạm dừng');
          expect(audio.pauses, 1);
          for (var i = 1; i <= 36; i++) {
            await advance(10, position: i * 10);
          }
          expect(await total(), 300000);
        }
        final prior = await total();
        scope.selectForTesting('listening-time-B');
        await tester.pumpAndSettle();
        await advance(10, position: 900);
        expect((await tester.runAsync(() => StudyTimeLedger(
            scope: scope, now: () => now).today()))!.milliseconds, 0);
        scope.selectForTesting('listening-time-A');
        await tester.pumpAndSettle();
        expect((await tester.runAsync(() => StudyTimeLedger(
            scope: scope, now: () => now).today()))!.milliseconds, prior);
        expect(tester.takeException(), isNull);
      } finally {
        foreground();
        await tester.pumpWidget(const SizedBox());
        observer.active.dispose();
        observer.revision.dispose();
        await audio.positions.close();
        await audio.durations.close();
        await audio.ends.close();
      }
    });
  }
}
