import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/routes/study_time_tracking.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/placement_test/domain/entry_check.dart';
import 'package:studydeck_ai/features/placement_test/screens/entry_check_screen.dart';
import 'package:studydeck_ai/services/entry_check_service.dart';
import 'package:studydeck_ai/services/learner_setup.dart';
import 'package:studydeck_ai/services/study_time_service.dart';

class _Clock {
  DateTime now = DateTime(2026, 12, 25, 21);
  int elapsed = 0;

  Future<void> advance(WidgetTester tester, int seconds) async {
    elapsed += seconds * 1000;
    now = now.add(Duration(seconds: seconds));
    await tester.pump(Duration(seconds: seconds));
    await tester.pump();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Supabase db;
  var sessionRevision = 0;
  const owner = '22222222-2222-4222-8222-222222222222';
  const other = '33333333-3333-4333-8333-333333333333';

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    db = await Supabase.initialize(
      url: 'https://entry-study-time.invalid',
      publishableKey: 'fixture-public',
      authOptions: const FlutterAuthClientOptions(
          autoRefreshToken: false, detectSessionInUri: false),
      // All requests are isolated. No actual login, API, or learner records.
      httpClient: MockClient((request) async => http.Response(
          '{"message":"Fixture unavailable"}', 400,
          request: request, headers: {'content-type': 'application/json'})),
    );
    await LearnerSetup.instance.refresh();
  });
  tearDownAll(() async {
    LearnerSetup.instance.dispose();
    UserScope.instance.dispose();
    await db.dispose();
  });

  Future<void> session(String id) async {
    final expiry = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
    final payload = base64Url.encode(utf8.encode(jsonEncode({
      'sub': id, 'exp': expiry, 'revision': ++sessionRevision,
    })));
    await db.client.auth.setInitialSession(jsonEncode({
      'access_token': 'e30.$payload.test',
      'refresh_token': 'test-refresh',
      'token_type': 'bearer',
      'expires_at': expiry,
      'expires_in': 3600,
      'user': {
        'id': id, 'aud': 'authenticated',
        'created_at': '2026-01-01T00:00:00Z',
        'app_metadata': {}, 'user_metadata': {},
      },
    }));
    expect(UserScope.instance.owner, id);
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('entry check counts only actual questions at $width', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await session(owner);
      final store = EntryCheckService();
      final storage = UserScopedStorage();
      final clock = _Clock();
      final ledger = StudyTimeLedger(now: () => clock.now);
      final observer = StudyTimeNavigatorObserver();
      final meter = StudyTimeMeter(
          elapsedMilliseconds: () => clock.elapsed, wallNow: () => clock.now);
      final route = userRoutes.whereType<GoRoute>().singleWhere(
          (item) => item.path == '/entry-check');
      final router = GoRouter(
        initialLocation: '/',
        observers: [observer],
        routes: [
          GoRoute(path: '/', builder: (context, _) => const Scaffold(body: Text('Home'))),
          route,
        ],
      );
      await tester.pumpWidget(MaterialApp.router(
        routerConfig: router,
        theme: AppTheme.lightTheme,
        builder: (_, child) => StudyTimeTracking(
          active: observer.active, observer: observer,
          ledger: ledger, meter: meter, child: child!,
        ),
      ));
      await tester.pumpAndSettle();

      Future<void> open() async {
        router.go('/entry-check');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }
      Future<void> close() async {
        router.go('/');
        await tester.pumpAndSettle();
      }

      // No invitation must not be treated as learning.
      await open();
      await tester.pumpAndSettle();
      expect(find.textContaining('chưa có lời mời'), findsOneWidget);
      expect(observer.active.value, isFalse);
      await clock.advance(tester, 10);
      await close();

      // Corrupt state and the retry screen cannot earn study time.
      await storage.run(() async {
        await (await storage.open()).setString(EntryCheckService.storageKey, 'invalid');
      });
      await open();
      await tester.pumpAndSettle();
      expect(find.text('Thử lại'), findsOneWidget);
      expect(observer.active.value, isFalse);
      await clock.advance(tester, 10);
      await close();
      await storage.run(() async {
        await (await storage.open()).remove(EntryCheckService.storageKey);
      });
      await store.inviteIfAbsent(synchronize: false);
      // The real store's serialized transaction blocks the actual route load.
      final entered = Completer<void>();
      final release = Completer<void>();
      final blocked = storage.run(() async {
        entered.complete();
        await release.future;
      });
      await entered.future;
      try {
        await open();
        expect(observer.active.value, isFalse);
        expect(find.text('Bắt đầu kiểm tra'), findsNothing);
        await clock.advance(tester, 5);
      } finally {
        release.complete();
        await blocked;
      }
      await tester.pumpAndSettle();
      expect(find.text('Bắt đầu kiểm tra'), findsOneWidget);
      expect(observer.active.value, isFalse);
      await clock.advance(tester, 20);

      await tester.tap(find.text('Bắt đầu kiểm tra'));
      await tester.pumpAndSettle();
      expect(find.text('Câu 1/10'), findsOneWidget);
      expect(observer.active.value, isTrue);
      await clock.advance(tester, 5);

      final modal = showDialog<void>(
        context: tester.element(find.byType(EntryCheckScreen)),
        builder: (_) => const AlertDialog(content: Text('Covered')),
      );
      await tester.pumpAndSettle();
      expect(observer.active.value, isFalse);
      await clock.advance(tester, 10);
      Navigator.of(tester.element(find.text('Covered'))).pop();
      await tester.pumpAndSettle();
      await modal;
      expect(observer.active.value, isTrue);
      await clock.advance(tester, 5);
      await close();
      await tester.runAsync(() async {
        expect((await ledger.today()).milliseconds, 10000);
      });
      await tester.pump();

      // Score-only summary is not a lesson. It retains the original result.
      for (final q in EntryCheckForms.ten.questions) {
        await store.answer(q.id, q.correctChoiceId);
      }
      await store.complete();
      await open();
      await tester.pumpAndSettle();
      expect(find.text('Bài kiểm tra không ghi hoàn thành bài học.'), findsOneWidget);
      expect(observer.active.value, isFalse);
      await clock.advance(tester, 10);
      await close();
      expect((await ledger.today()).milliseconds, 10000);

      // A route retained across the SDK account switch cannot keep studying.
      await storage.run(() async {
        await (await storage.open()).remove(EntryCheckService.storageKey);
      });
      await store.start(EntryCheckForms.ten.id);
      await open();
      await tester.pumpAndSettle();
      expect(observer.active.value, isTrue);
      await session(other);
      await tester.pumpAndSettle();
      expect(find.textContaining('Tài khoản đã thay đổi'), findsOneWidget);
      expect(observer.active.value, isFalse);
      await clock.advance(tester, 15);
      expect((await StudyTimeLedger(now: () => clock.now).today()).milliseconds, 0);
      await session(owner);
      await tester.pumpAndSettle();
      expect(observer.active.value, isFalse);
      expect((await StudyTimeLedger(now: () => clock.now).today()).milliseconds, 10000);

      await tester.pumpWidget(const SizedBox());
      router.dispose();
      observer.active.dispose();
      observer.revision.dispose();
      await tester.runAsync(() => db.client.auth.signOut(scope: SignOutScope.local));
      await tester.pump();
    });
  }
}
