import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/app/routes/study_time_tracking.dart';
import 'package:studydeck_ai/services/study_time_service.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_forecast_repository.dart';
import 'package:studydeck_ai/features/skills/speaking/models/speaking_model.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_practice_screen.dart';
import 'speaking_cloud_fixture.dart';

void main() {
  useSpeakingFixture();
  setUp(() => UserScope.instance.selectForTesting('speaking-route-a'));
  tearDown(() => UserScope.instance.selectForTesting(null));

  testWidgets('Speaking old typed payload opens only canonical cloud topic',
      (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    void channel(String name, Future<dynamic> Function(MethodCall) handler) {
      final method = MethodChannel(name);
      messenger.setMockMethodCallHandler(method, handler);
      addTearDown(() => messenger.setMockMethodCallHandler(method, null));
    }
    channel('flutter_tts', (_) async => 1);
    channel('xyz.luan/audioplayers.global', (_) async => null);
    channel('xyz.luan/audioplayers.global/events', (_) async => null);
    channel('xyz.luan/audioplayers', (call) async {
      if (call.method == 'create') {
        channel('xyz.luan/audioplayers/events/${call.arguments['playerId']}',
            (_) async => null);
      }
      return null;
    });
    channel('com.llfbandit.record/messages', (_) async => null);
    await tester.runAsync(() => SpeakingForecastRepository.ensureLoaded());
    final canonical = SpeakingForecastRepository.getAllTopics().first;
    final forged = SpeakingTopic(
      id: canonical.id,
      quarter: 'fixture',
      title: 'Untrusted old topic',
      titleVi: 'Untrusted',
      categoryTag: 'daily_life',
      bandTarget: '',
      questions: const [],
    );
    final route = userRoutes.whereType<GoRoute>().singleWhere(
        (route) => route.path == '/speaking/practice');
    var now = DateTime(2026, 12, 28, 10);
    var elapsed = 0;
    final observer = StudyTimeNavigatorObserver();
    final ledger = StudyTimeLedger(now: () => now);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final router = GoRouter(observers: [observer], routes: [
      GoRoute(path: '/', builder: (_, __) => const Text('Start fixture')),
      route,
      GoRoute(path: '/speaking', builder: (_, __) => const Text('Speaking catalog')),
    ]);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
      observer.active.dispose();
      observer.revision.dispose();
    });
    final lease = UserScope.instance.capture();
    await tester.pumpWidget(MaterialApp.router(routerConfig: router,
      builder: (_, child) => StudyTimeTracking(
        active: observer.active, observer: observer, ledger: ledger,
        meter: StudyTimeMeter(elapsedMilliseconds: () => elapsed, wallNow: () => now),
        child: child!,
      ),
    ));
    router.push('/speaking/practice', extra: {
      'topic': forged, 'launchLease': lease,
    });
    await tester.pumpAndSettle();
    final practice = tester.widget<SpeakingPracticeScreen>(
        find.byType(SpeakingPracticeScreen));
    expect(practice.topic, same(canonical));
    expect(find.text('Untrusted old topic'), findsNothing);
    expect(observer.active.value, isTrue);
    elapsed += 5000;
    now = now.add(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 5));
    router.pop();
    await tester.pumpAndSettle();
    expect(observer.active.value, isFalse);
    expect((await tester.runAsync(() => ledger.today()))!.milliseconds, 5000);
    UserScope.instance.selectForTesting('speaking-route-b');
    router.push('/speaking/practice', extra: {
      'topic': canonical, 'launchLease': lease,
    });
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/speaking');
    expect(find.byType(SpeakingPracticeScreen), findsNothing);
    expect(observer.active.value, isFalse);
    expect(tester.takeException(), isNull);
  });
}
