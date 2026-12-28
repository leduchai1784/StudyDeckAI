import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/app/routes/study_time_tracking.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_test_screen.dart';


void main() {
  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      for (final switchOwner in [false,true]) {
        testWidgets('retired Listening suggestion never opens archived source $width dark=$dark switch=$switchOwner',
            (tester) async {
          SharedPreferences.setMockInitialValues({});
          final scope = UserScope.instance..selectForTesting('listener-a');
          addTearDown(() => scope.selectForTesting(null));
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
          addTearDown(tester.view.reset);
          final lease = scope.capture();
          const path = '/listening/studydeck-practice';
          final route = userRoutes.whereType<GoRoute>().singleWhere((r) => r.path == path);
          final observer = StudyTimeNavigatorObserver();
          final router = GoRouter(observers: [observer], routes: [
            GoRoute(path: '/', builder: (_, __) => const Scaffold(body: Text('Home fixture'))),
            route,
            GoRoute(path: '/listening', builder: (_, __) => const Scaffold(body: Text('Listening catalog'))),
          ]);
          addTearDown(() async {
            await tester.pumpWidget(const SizedBox.shrink());
            router.dispose();
            observer.active.dispose();
            observer.revision.dispose();
          });
          await tester.pumpWidget(MaterialApp.router(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            routerConfig: router,
            builder: (_, child) => MediaQuery(
              data: MediaQueryData.fromView(tester.view).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
          ));
          await tester.pumpAndSettle();
          router.push<void>(path, extra: lease);
          if (switchOwner) scope.selectForTesting('listener-b');
          await tester.pumpAndSettle();
          expect(router.state.uri.path, '/listening');
          expect(find.text('Listening catalog'), findsOneWidget);
          expect(find.byType(ListeningTestScreen), findsNothing);
          expect(find.text('Bản đọc máy có sẵn'), findsNothing);
          expect(observer.active.value, isFalse);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
