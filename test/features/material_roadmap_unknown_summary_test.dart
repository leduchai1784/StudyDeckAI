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
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/skills/listening/models/ipa_practice_attempt.dart';
import 'package:studydeck_ai/services/ipa_progress_service.dart';
import 'package:studydeck_ai/services/listening_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/ipa_evidence_fixtures.dart';
import '../support/ipa_practice_fixtures.dart' show pair;

IpaPracticeAttempt _short({String? category}) => IpaPracticeAttempt(
      id: 'short',
      categoryId: category ?? pair.id,
      questionIds: const ['q1'],
      answers: const {'q1': 'bed'},
      targetWords: const {'q1': 'bad'},
      cursor: 0,
      startedAt: DateTime.utc(2026, 1, 1),
      completedAt: DateTime.utc(2026, 1, 1, 1),
    );

Future<String> _seed(List<IpaPracticeAttempt> rows) async {
  final storage = UserScopedStorage();
  final raw = jsonEncode({
    'version': 1,
    'attempts': [for (final row in rows) entry(row)],
  });
  await storage.run(
      () async => (await storage.open()).setString('ipa_practice_v1', raw));
  return raw;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SupabaseClient client;
  var requests = 0;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('owner-a');
    requests = 0;
    client = SupabaseClient('https://ipa.invalid', 'fixture', httpClient:
        MockClient((_) async {
      requests++;
      return http.Response('{}', 503);
    }));
    ListeningService.overrideForTesting = ListeningService(client: client);
  });
  tearDown(() async {
    ListeningService.overrideForTesting = null;
    UserScope.instance.selectForTesting(null);
    await client.dispose();
    expect(requests, 0);
  });

  const module = '/profile/roadmap/listening';
  Future<GoRouter> mount(WidgetTester tester, double width, bool dark,
      List<IpaPracticeAttempt> rows) async {
    await tester.runAsync(() => _seed(rows));
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final router = GoRouter(initialLocation: module, routes: [
      ...userRoutes.whereType<GoRoute>().where(
          (route) => route.path.startsWith('/profile/roadmap/:module')),
      // Capture the actual destination without opening the network catalog.
      GoRoute(
        path: '/listening/ipa',
        builder: (_, __) => const Scaffold(body: Text('IPA destination')),
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.5)),
        child: child!,
      ),
    ));
    await tester.pumpAndSettle();
    return router;
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final button = find.text(label);
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      final size = '$width dp dark=$dark';

      testWidgets('historical IPA has no module denominator at $size',
          (tester) async {
        await mount(tester, width, dark, [_short()]);
        expect(find.textContaining('0/1 học liệu'), findsNothing);
        expect(find.text('Chưa xác định số học liệu đã hoàn thành'), findsOneWidget);
        expect(find.textContaining('%'), findsNothing);
        expect(find.byType(LinearProgressIndicator), findsNothing);
        await tap(tester, 'Hoàn thành');
        expect(find.text('Xem tiến độ'), findsNothing);
        await tap(tester, 'Tất cả');
        expect(find.text('Xem tiến độ'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('historical IPA opens pair with original IDs at $size',
          (tester) async {
        final router = await mount(tester, width, dark, [_short()]);
        final prefs = await SharedPreferences.getInstance();
        final key = UserScopedStorage().namespace!;
        final original = prefs.getString(key);
        expect(original, isNotNull);
        await tap(tester, 'Xem tiến độ');
        expect(router.state.uri.path, '$module/short');
        expect(find.textContaining('1/1 câu đã làm'), findsOneWidget);
        expect(find.text('Tiếp tục học'), findsNothing);
        await tap(tester, 'Mở cặp âm');
        expect(router.state.uri.path, '/listening/ipa');
        expect(router.state.uri.queryParameters,
            {'pair': pair.id, 'attempt': 'short'});
        router.pop();
        await tester.pumpAndSettle();
        expect(find.text('Mở cặp âm'), findsOneWidget);
        final history = IpaProgressService();
        addTearDown(history.dispose);
        await history.load(synchronize: false);
        expect(history.localPracticeHistory.single.correct, 0);
        expect(history.localPracticeHistory.single.total, 1);
        expect(prefs.getString(key), original);
        UserScope.instance.selectForTesting('owner-b');
        await tester.pumpAndSettle();
        expect(find.textContaining('1/1 câu'), findsNothing);
        expect(find.text('Mở cặp âm'), findsNothing);
        // This retained nested route must show session expiry, not a
        // generic guest/login prompt after adopting the changed owner.
        expect(find.text('Phiên đăng nhập đã thay đổi'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('mixed IPA reports known rows separately at $size',
          (tester) async {
        await mount(tester, width, dark, [
          _short(category: 'older-pair'),
          attempt('draft', 2, completed: false),
        ]);
        expect(find.textContaining('0/1 học liệu đã hoàn thành'), findsOneWidget);
        expect(find.textContaining('1 học liệu chưa xác định'), findsOneWidget);
        expect(find.textContaining('0/2 học liệu'), findsNothing);
        expect(find.text('0%'), findsNothing);
        expect(find.text('Xem tiến độ'), findsNWidgets(2));
        expect(tester.takeException(), isNull);
      });

      testWidgets('unfinished IPA keeps verified zero and resume at $size',
          (tester) async {
        final router = await mount(tester, width, dark,
            [attempt('draft', 2, completed: false)]);
        expect(find.textContaining('0/1 học liệu'), findsOneWidget);
        expect(find.text('0%'), findsOneWidget);
        await tap(tester, 'Xem tiến độ');
        expect(find.text('Mở cặp âm'), findsNothing);
        await tap(tester, 'Tiếp tục học');
        expect(router.state.uri.path, '/listening/ipa');
        expect(router.state.uri.queryParameters,
            {'pair': pair.id, 'attempt': 'draft'});
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('empty and failed IPA reads never claim zero over zero',
      (tester) async {
    final router = await mount(tester, 320, true, []);
    expect(find.text('Chưa có dữ liệu theo dõi'), findsOneWidget);
    expect(find.textContaining('0/0'), findsNothing);
    final storage = UserScopedStorage();
    await storage.run(
        () async => (await storage.open()).setString('ipa_practice_v1', '{'));
    router.go('/listening/ipa');
    await tester.pumpAndSettle();
    router.go(module);
    await tester.pumpAndSettle();
    expect(find.text('Chưa đọc được tiến độ IPA.'), findsOneWidget);
    expect(find.textContaining('0/0'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
