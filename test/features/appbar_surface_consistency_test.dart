import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tutor_chat_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_gateway.dart';
import 'package:studydeck_ai/features/profile/screens/settings_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final requests = <http.Request>[];
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://localhost:54321', publishableKey: 'test-public',
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response('{}', 200);
      }),
    );
  });
  tearDownAll(() => Supabase.instance.dispose());
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('surface-fixture');
    requests.clear();
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
    test('shared app bar has no permanent lower border: ${theme.brightness}', () {
      expect(theme.appBarTheme.shape, isNull);
      expect(theme.appBarTheme.backgroundColor, theme.scaffoldBackgroundColor);
      expect(theme.appBarTheme.elevation, 0);
      expect(theme.appBarTheme.surfaceTintColor, Colors.transparent);
    });

    for (final width in [320.0, 390.0]) {
      testWidgets('actual Settings and Tutor use same surface ${theme.brightness} $width at 150%',
          (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final aiCalls = <String>[];
        final gateway = AiGateway.forTesting(
          userId: () => UserScope.instance.owner,
          transport: (operation, _) async {
            aiCalls.add(operation);
            throw StateError('Unexpected provider call');
          },
        );
        final router = GoRouter(routes: [
          GoRoute(path: '/', builder: (context, _) => Scaffold(
            body: Column(children: [
              TextButton(onPressed: () => context.push('/settings'),
                  child: const Text('Mở cài đặt')),
              TextButton(onPressed: () => context.push('/tutor'),
                  child: const Text('Mở Tutor')),
            ]),
          )),
          GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen()),
          GoRoute(path: '/tutor', builder: (_, __) => AiTutorChatScreen(
              ragAccessCheck: () async => false, testGateway: gateway)),
        ]);
        addTearDown(router.dispose);
        await tester.pumpWidget(ProviderScope(child: MaterialApp.router(
          theme: theme, routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
        )));
        await tester.pumpAndSettle();

        void expectFlatBar(String title) {
          final barFinder = find.byType(AppBar);
          expect(barFinder, findsOneWidget);
          final bar = tester.widget<AppBar>(barFinder);
          final currentTheme = Theme.of(tester.element(barFinder));
          expect(currentTheme.appBarTheme.shape, isNull);
          expect(bar.shape, isNull);
          expect(bar.backgroundColor ?? currentTheme.appBarTheme.backgroundColor,
              currentTheme.scaffoldBackgroundColor);
          final color = bar.foregroundColor ?? currentTheme.appBarTheme.foregroundColor!;
          final background = currentTheme.scaffoldBackgroundColor;
          final a = color.computeLuminance(), b = background.computeLuminance();
          expect((a > b ? a + .05 : b + .05) / (a > b ? b + .05 : a + .05),
              greaterThanOrEqualTo(4.5));
          expect(find.descendant(of: barFinder, matching: find.text(title)), findsOneWidget);
          expect(find.byTooltip('Quay lại'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }

        await tester.tap(find.text('Mở cài đặt'));
        await tester.pumpAndSettle();
        expectFlatBar('Cài đặt');
        // Semantic card row separators must remain.
        expect(find.byType(Divider), findsWidgets);
        final scroll = find.byKey(const ValueKey('settings-content-scroll'));
        await tester.drag(scroll, const Offset(0, -240));
        await tester.pumpAndSettle();
        expectFlatBar('Cài đặt');
        await tester.tap(find.byTooltip('Quay lại'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Mở Tutor'));
        await tester.pumpAndSettle();
        expectFlatBar('AI Tutor');
        // The screen-specific bottom rule is handled independently; the
        // global Material shape must be absent in every real route.
        expect(find.byType(TextField), findsOneWidget);
        await tester.tap(find.byTooltip('Quay lại'));
        await tester.pumpAndSettle();
        expect(find.text('Mở Tutor'), findsOneWidget);
        expect(requests, isEmpty);
        expect(aiCalls, isEmpty);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
