import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/reading/screens/reading_original_practice_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/services/reading_original_receipts.dart';
import 'package:studydeck_ai/app/routes/study_time_tracking.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  for (final switchOwner in [false, true]) {
    testWidgets('production old Reading suggestion redirects without opening archived practice; switch=$switchOwner',
        (tester) async {
      final scope = UserScope.instance..selectForTesting('reading-a');
      addTearDown(() => scope.selectForTesting(null));
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final lease = scope.capture();
      const path = '/reading/studydeck-practice';
      final route = userRoutes.whereType<GoRoute>()
          .singleWhere((route) => route.path == path);
      final observer = StudyTimeNavigatorObserver();
      final router = GoRouter(observers: [observer], routes: [
        GoRoute(path: '/', builder: (_, __) => const Scaffold(body: Text('Home fixture'))),
        route,
        GoRoute(path: '/reading', builder: (_, __) => const Scaffold(body: Text('Reading catalog'))),
      ]);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        router.dispose();
        observer.active.dispose();
        observer.revision.dispose();
      });
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      // Push first, then switch before the next frame to test the captured
      // recommendation lease rather than just checking a route-time owner.
      router.push<void>(path, extra: lease);
      if (switchOwner) scope.selectForTesting('reading-b');
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/reading');
      expect(find.text('Reading catalog'), findsOneWidget);
      expect(find.byType(ReadingOriginalPracticeScreen), findsNothing);
      expect(find.text('A library for bicycles'), findsNothing);
      expect(observer.active.value, isFalse);
      expect(await ReadingOriginalReceipts().read(), isEmpty);
      expect(tester.takeException(), isNull);
    });
  }
}
