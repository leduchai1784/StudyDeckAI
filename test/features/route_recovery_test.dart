// Development fixtures only: no authenticated HTTP or AI/provider calls.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/ai_tutor/widgets/ai_center_overview.dart';
import 'package:studydeck_ai/features/learning/widgets/learning_overview.dart';
import 'package:studydeck_ai/shared/widgets/route_error_screen.dart';
import 'package:studydeck_ai/shared/layouts/mobile_scaffold.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('system Back from each root tab selects Home; detail pops first',
      (tester) async {
    final router = GoRouter(routes: [
      StatefulShellRoute.indexedStack(
        builder: (_, __, shell) => MobileScaffold(navigationShell: shell),
        branches: [
          for (final path in ['/', '/learning', '/ai', '/profile'])
            StatefulShellBranch(routes: [
              GoRoute(path: path, builder: (_, __) => Text('Body $path')),
            ]),
        ],
      ),
      GoRoute(
          path: '/detail', builder: (_, __) => const Text('Detail fixture')),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(
        MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router));
    for (final label in ['Học tập', 'AI', 'Cá nhân']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      final root = router.routeInformationProvider.value.uri.path;
      router.push('/detail');
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, root);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/');
      expect(find.text('Body /'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox());
  });

  const fallbacks = {
    '/ielts-topic': '/learning',
    '/flashcard-review': '/learning',
    '/deck-detail': '/learning',
    '/deck-quiz': '/learning',
    '/grammar/lesson': '/learning/grammar',
    '/listening/suggested': '/listening',
    '/speaking/practice': '/speaking',
    '/speaking/shadowing/practice': '/speaking/shadowing',
    '/writing/practice': '/writing',
    '/writing/translation/practice': '/writing/translation',
  };

  for (final entry in fallbacks.entries) {
    testWidgets('${entry.key} recovers missing and malformed learning identity',
        (tester) async {
      final production = userRoutes.whereType<GoRoute>().firstWhere(
            (route) => route.path == entry.key,
          );
      final router = GoRouter(initialLocation: '/start', routes: [
        GoRoute(path: '/start', builder: (_, __) => const SizedBox()),
        GoRoute(
            path: entry.key,
            redirect: production.redirect,
            builder: (_, __) => const Text('Unexpected detail')),
        GoRoute(path: entry.value, builder: (_, __) => const Text('Catalog')),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      for (final extra in [
        null,
        'restored link',
        {'level': 1, 'deckId': true, 'lessonId': [], 'exercise': 'stale'},
        {'level': ' ', 'deckId': ' ', 'lessonId': ' ', 'topic': 'stale'},
        {'id': 'topic', 'title': 'Title', 'words': 'wrong type'},
        {
          'id': 'topic',
          'title': 'Title',
          'words': [42]
        },
      ]) {
        router.go(entry.key, extra: extra);
        await tester.pumpAndSettle();
        expect(router.routeInformationProvider.value.uri.path, entry.value);
        expect(find.text('Unexpected detail'), findsNothing);
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  for (final scale in [1.0, 2.0]) {
    testWidgets('unknown route has working recovery at 320dp scale $scale',
        (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final router = GoRouter(
        initialLocation: '/missing',
        errorBuilder: (_, __) => const RouteErrorScreen(),
        routes: [
          GoRoute(path: '/', builder: (_, __) => const Text('Home fixture')),
          GoRoute(
              path: '/learning',
              builder: (_, __) => const Text('Catalog fixture')),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!),
        routerConfig: router,
      ));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Mở Học tập'));
      await tester.tap(find.text('Mở Học tập'));
      await tester.pumpAndSettle();
      expect(find.text('Catalog fixture'), findsOneWidget);
      router.go('/missing-again');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Về Trang chủ'));
      await tester.tap(find.text('Về Trang chủ'));
      await tester.pumpAndSettle();
      expect(find.text('Home fixture'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('Flashcards search opens the existing personal library',
      (tester) async {
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const LearningOverview()),
      GoRoute(
          path: '/personal-decks', builder: (_, __) => const Text('My decks')),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(
        MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router));
    await tester.enterText(find.byType(TextField), 'Flashcards');
    await tester.pumpAndSettle();
    expect(find.text('Bộ thẻ cá nhân'), findsOneWidget);
    await tester.ensureVisible(find.text('Bộ thẻ cá nhân'));
    await tester.tap(find.text('Bộ thẻ cá nhân'));
    await tester.pumpAndSettle();
    expect(find.text('My decks'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('AI empty prompt cannot navigate; valid text reaches chat route',
      (tester) async {
    Object? submitted;
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const AiCenterOverview()),
      GoRoute(
          path: '/ai-tutor/chat',
          builder: (_, state) {
            submitted = state.extra;
            return const Text('Chat fixture');
          }),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(
        MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router));
    final send = find.byWidgetPredicate(
        (widget) => widget is IconButton && widget.tooltip == 'Gửi câu hỏi');
    expect(tester.widget<IconButton>(send).onPressed, isNull);
    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();
    expect(tester.widget<IconButton>(send).onPressed, isNull);
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(submitted, isNull);
    await tester.enterText(find.byType(TextField), '  Explain this sentence  ');
    await tester.pump();
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect((submitted as Map)['initialPrompt'], 'Explain this sentence');
    expect(find.text('Chat fixture'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
