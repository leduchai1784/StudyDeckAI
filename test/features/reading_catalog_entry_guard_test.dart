import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/reading/screens/cloud_reading_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://reading-catalog-fixture.invalid',
      publishableKey: 'fixture-public-key',
      authOptions: const FlutterAuthClientOptions(
          autoRefreshToken: false, detectSessionInUri: false),
      httpClient: MockClient((request) async {
        // Only the production public list request is permitted by this fixture.
        expect(request.method, 'GET');
        expect(request.url.pathSegments.last, 'reading_tests');
        expect(request.url.queryParameters['category'],
            'eq.owner_reading_preview_v1');
        final rows = [
          {
            'id': 'fixture-reading-a',
            'title': 'Fixture catalogue A',
            'book_series': 15,
            'test_number': 4,
            'total_questions': 40,
          },
          {
            'id': 'fixture-reading-b',
            'title': 'Fixture catalogue B',
            'book_series': 16,
            'test_number': 1,
            'total_questions': 40,
          },
        ];
        return http.Response(jsonEncode(rows), 200,
            request: request,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }),
    );
  });
  tearDownAll(() => Supabase.instance.dispose());
  setUp(() {
    UserScope.instance.selectForTesting('reading-catalog-search-fixture');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  Future<void> waitFor(WidgetTester tester, Finder target) async {
    final elapsed = Stopwatch()..start();
    while (target.evaluate().isEmpty &&
        elapsed.elapsed < const Duration(seconds: 6)) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
    }
    expect(target, findsOneWidget);
  }

  Future<void> mount(WidgetTester tester, {required bool dark}) async {
    final router = GoRouter(
      initialLocation: '/reading',
      routes: [
        userRoutes.whereType<GoRoute>().singleWhere(
              (route) => route.path == '/reading',
            ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.5)),
        child: child!,
      ),
    ));
    expect(find.byType(CloudReadingScreen), findsOneWidget);
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets(
          'Reading competing book taps preserve first $width dark=$dark',
          (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await mount(tester, dark: dark);
        final first = find.byKey(const ValueKey('reading-book-15'));
        final second = find.byKey(const ValueKey('reading-book-16'));
        await waitFor(tester, first);
        await tester.pumpAndSettle();
        // Both visible before dispatching rapid taps on the same frame.
        final scroll = find.byType(Scrollable).first;
        for (var i = 0; i < 8 && second.hitTestable().evaluate().isEmpty; i++) {
          await tester.drag(scroll, const Offset(0, -35));
          await tester.pumpAndSettle();
        }
        expect(first.hitTestable(), findsOneWidget);
        expect(second.hitTestable(), findsOneWidget);
        await tester.tap(first);
        await tester.tap(second);
        await tester.pumpAndSettle();
        expect(
            find.descendant(
                of: find.byType(AppBar),
                matching: find.text('Cambridge IELTS 15')),
            findsOneWidget,
            reason:
                'Opened book title: ${tester.widget<AppBar>(find.byType(AppBar)).title}');
        expect(find.text('Fixture catalogue A'), findsOneWidget);
        expect(find.text('Fixture catalogue B'), findsNothing);
        // Back once returns to the catalogue; a deliberate second choice works.
        await tester.tap(find.descendant(
            of: find.byType(AppBar), matching: find.byType(IconButton)));
        await tester.pumpAndSettle();
        await tester.ensureVisible(second);
        await tester.tap(second);
        await tester.pumpAndSettle();
        expect(find.text('Fixture catalogue B'), findsOneWidget);
        expect(find.text('Fixture catalogue A'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
