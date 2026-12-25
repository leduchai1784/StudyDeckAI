import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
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
import 'package:studydeck_ai/core/widgets/custom_loading.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/placement_test/domain/entry_check.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/shared/widgets/foundation_buttons.dart';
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
    await tester.runAsync(() async {
      await tester.pump(Duration(seconds: seconds));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await tester.pump();
    });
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
      httpClient: MockClient((request) async {
        if (request.url.path.endsWith('/logout')) {
          return http.Response('', 204, request: request);
        }
        return http.Response('{"message":"Fixture unavailable"}', 400,
            request: request, headers: {'content-type': 'application/json'});
      }),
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
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.runAsync(() async {
        await session(owner);
        await LearnerSetup.instance.refresh();
      });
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
          userRoutes.whereType<GoRoute>().singleWhere(
              (item) => item.path == '/profile/roadmap'),
        ],
      );
      // Auth and SharedPreferences use the real clock. Pump in that same
      // zone and bound every wait; a perpetually animated loader must never
      // hang the test or be mistaken for a behavioral red.
      Future<void> render(FutureOr<void> Function() action, Finder ready) async {
        await tester.runAsync(() async {
          await action();
          for (var i = 0; i < 100; i++) {
            await tester.pump(const Duration(milliseconds: 20));
            await Future<void>.delayed(const Duration(milliseconds: 10));
            if (i >= 20 && ready.evaluate().isNotEmpty) break;
          }
        });
        expect(ready, findsOneWidget);
      }

      Future<void> open(Finder ready) =>
          render(() => router.go('/entry-check'), ready);
      Future<void> close() => render(() => router.go('/'), find.text('Home'));

      try {
        await render(() => tester.pumpWidget(MaterialApp.router(
          routerConfig: router,
          theme: AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(width == 320 ? 1.5 : 1)),
            child: StudyTimeTracking(
              active: observer.active, observer: observer,
              ledger: ledger, meter: meter, child: child!,
            ),
          ),
        )), find.text('Home'));

        // A legacy signed-in account has no invitation. Merely opening the
        // optional test must not write or count study time, but manual start
        // through the actual route must work without forcing a survey.
        await open(find.text('Bắt đầu kiểm tra'));
        expect(tester.getSize(find.byType(PrimaryButton)).width,
            greaterThan(width * 0.85));
        expect(observer.active.value, isFalse);
        expect(await tester.runAsync(() => store.load()), isNull);
        await clock.advance(tester, 10);
        await render(() => tester.tap(find.text('Bắt đầu kiểm tra')),
            find.text('Câu 1/10'));
        expect((await tester.runAsync(() => store.load()))?.status,
            EntryCheckStatus.inProgress);
        expect((await tester.runAsync(() => store.load()))?.score, isNull);
        await close();
        await tester.runAsync(() => storage.run(() async {
          final prefs = await storage.open();
          await prefs.remove(EntryCheckService.storageKey);
          await prefs.remove(EntryCheckService.syncKey);
        }));

        // Corrupt state and the retry screen cannot earn study time.
        await tester.runAsync(() => storage.run(() async {
          await (await storage.open()).setString(EntryCheckService.storageKey, 'invalid');
        }));
        await open(find.text('Thử lại'));
        expect(observer.active.value, isFalse);
        await clock.advance(tester, 10);
        await close();
        await tester.runAsync(() async {
          await storage.run(() async {
            await (await storage.open()).remove(EntryCheckService.storageKey);
          });
          await store.inviteIfAbsent(synchronize: false);
        });

        // The real store's serialized transaction blocks the actual route load.
        late Completer<void> release;
        late Future<void> blocked;
        await tester.runAsync(() async {
          final entered = Completer<void>();
          release = Completer<void>();
          blocked = storage.run(() async {
            entered.complete();
            await release.future;
          });
          // Pump any earlier screen's queued storage notification, too.
          for (var i = 0; i < 100 && !entered.isCompleted; i++) {
            await tester.pump(const Duration(milliseconds: 10));
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
          expect(entered.isCompleted, isTrue);
        });
        try {
          await open(find.byType(CustomLoading));
          expect(observer.active.value, isFalse);
          expect(find.text('Bắt đầu kiểm tra'), findsNothing);
          await clock.advance(tester, 5);
        } finally {
          await tester.runAsync(() async {
            release.complete();
            await blocked;
          });
        }
        await render(() {}, find.text('Bắt đầu kiểm tra'));
        expect(observer.active.value, isFalse);
        await clock.advance(tester, 20);

        await render(() => tester.tap(find.text('Bắt đầu kiểm tra')),
            find.text('Câu 1/10'));
        expect(observer.active.value, isTrue);
        await clock.advance(tester, 5);

        late Future<void> modal;
        await render(() {
          modal = showDialog<void>(
            context: tester.element(find.byType(EntryCheckScreen)),
            builder: (_) => const AlertDialog(content: Text('Covered')),
          ).then((_) {});
        }, find.text('Covered'));
        expect(observer.active.value, isFalse);
        await clock.advance(tester, 10);
        await render(() {
          Navigator.of(tester.element(find.text('Covered'))).pop();
        }, find.text('Câu 1/10'));
        await tester.runAsync(() => modal);
        expect(observer.active.value, isTrue);
        await clock.advance(tester, 5);
        await close();
        final original = await tester.runAsync(() => ledger.today());
        expect(original?.milliseconds, 10000);

        // Finish the same pinned form through the actual question widgets, not
        // by seeding an already completed attempt. Keep one deliberate mistake.
        await open(find.text('Câu 1/10'));
        final questions = EntryCheckForms.ten.questions;
        for (var i = 0; i < questions.length; i++) {
          final q = questions[i];
          final choiceId = i == 5
              ? q.choices.firstWhere((c) => c.id != q.correctChoiceId).id
              : q.correctChoiceId;
          final choice = find.byKey(ValueKey('entry-choice-${q.id}-$choiceId'));
          await render(() async {
            await tester.ensureVisible(choice);
            await tester.tap(choice);
          }, choice);
          expect((await tester.runAsync(() => store.load()))?.answers[q.id],
              choiceId);
          final action = i == questions.length - 1 ? 'Xem kết quả' : 'Tiếp tục';
          await render(() => tester.tap(find.text(action)),
              i == questions.length - 1
                  ? find.text('Bài kiểm tra không ghi hoàn thành bài học.')
                  : find.text('Câu ${i + 2}/10'));
        }
        // Score-only summary does not add study minutes or completion.
        expect(find.text('9/10'), findsOneWidget);
        expect(tester.getSize(find.byType(PrimaryButton)).width,
            greaterThan(width * 0.85));
        expect(find.text('Chưa đánh giá'), findsOneWidget);
        expect(tester.widget<PrimaryButton>(find.byType(PrimaryButton)).label,
            anyOf('Chọn bài trong Học tập', 'Mở bài đề xuất'));
        expect(observer.active.value, isFalse);
        await clock.advance(tester, 10);
        await render(() => tester.tap(find.text('Xem lộ trình')),
            find.byType(MaterialRoadmapScreen));
        expect(router.canPop(), isTrue);
        await render(() => router.pop(), find.text('9/10'));
        expect((await tester.runAsync(() => store.load()))?.score?.correct, 9);
        await close();
        final afterSummary = await tester.runAsync(() => ledger.today());
        expect(afterSummary?.milliseconds, 10000);

        // A route retained across the SDK account switch cannot keep studying.
        await tester.runAsync(() async {
          await storage.run(() async {
            await (await storage.open()).remove(EntryCheckService.storageKey);
          });
          await store.start(EntryCheckForms.ten.id);
        });
        await open(find.text('Câu 1/10'));
        expect(observer.active.value, isTrue);
        await render(() => session(other),
            find.textContaining('Tài khoản đã thay đổi'));
        expect(observer.active.value, isFalse);
        await clock.advance(tester, 15);
        final otherTime = await tester.runAsync(
            () => StudyTimeLedger(now: () => clock.now).today());
        expect(otherTime?.milliseconds, 0);
        await render(() => session(owner),
            find.textContaining('Tài khoản đã thay đổi'));
        expect(observer.active.value, isFalse);
        final restored = await tester.runAsync(
            () => StudyTimeLedger(now: () => clock.now).today());
        expect(restored?.milliseconds, 10000);
      } finally {
        try {
          await tester.runAsync(() async {
            await tester.pumpWidget(const SizedBox());
            router.dispose();
            observer.active.dispose();
            observer.revision.dispose();
            await db.client.auth.signOut(scope: SignOutScope.local);
            await LearnerSetup.instance.refresh();
            await tester.pump();
          });
        } finally {
          // Widget-test invariants run before addTearDown callbacks.
          debugDefaultTargetPlatformOverride = null;
        }
      }
    });
  }
}
