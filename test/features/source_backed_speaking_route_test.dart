import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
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
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const Text('Start fixture')),
      route,
      GoRoute(path: '/speaking', builder: (_, __) => const Text('Speaking catalog')),
    ]);
    addTearDown(router.dispose);
    final lease = UserScope.instance.capture();
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    router.push('/speaking/practice', extra: {
      'topic': forged, 'launchLease': lease,
    });
    await tester.pumpAndSettle();
    final practice = tester.widget<SpeakingPracticeScreen>(
        find.byType(SpeakingPracticeScreen));
    expect(practice.topic, same(canonical));
    expect(find.text('Untrusted old topic'), findsNothing);
    router.pop();
    await tester.pumpAndSettle();
    UserScope.instance.selectForTesting('speaking-route-b');
    router.push('/speaking/practice', extra: {
      'topic': canonical, 'launchLease': lease,
    });
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/speaking');
    expect(find.byType(SpeakingPracticeScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
