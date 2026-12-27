import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/profile/screens/profile_screen.dart';
import 'package:studydeck_ai/services/roadmap_preferences_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final requests = <http.Request>[];
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://settings.invalid',
      publishableKey: 'fixture-public',
      authOptions: const FlutterAuthClientOptions(
          autoRefreshToken: false, detectSessionInUri: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.url.path == '/auth/v1/logout') {
          return http.Response('', 200, request: request);
        }
        return http.Response('{}', 503, request: request);
      }),
    );
    UserScope.instance.attach(Supabase.instance.client);
  });
  tearDownAll(() => Supabase.instance.dispose());

  Future<void> signIn(String owner) async {
    final expiration = DateTime.now()
            .add(const Duration(hours: 1))
            .millisecondsSinceEpoch ~/
        1000;
    final payload = base64Url.encode(
        utf8.encode(jsonEncode({'sub': owner, 'exp': expiration})));
    await Supabase.instance.client.auth.setInitialSession(jsonEncode({
      'access_token': 'e30.$payload.test',
      'refresh_token': 'fixture-refresh',
      'token_type': 'bearer',
      'expires_in': 3600,
      'expires_at': expiration,
      'user': {
        'id': owner,
        'aud': 'authenticated',
        'role': 'authenticated',
        'created_at': '2026-01-01T00:00:00Z',
        'app_metadata': {},
        'user_metadata': {},
      },
    }));
    final storage = UserScopedStorage();
    await storage.run(() async {
      final prefs = await storage.open();
      await prefs.setString('user_name', 'Fixture learner');
    });
  }

  Future<GoRouter> open(WidgetTester tester,
      {String path = '/profile', bool dark = false, double scale = 1}) async {
    final router = GoRouter(initialLocation: path, routes: userRoutes);
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp.router(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!),
      ),
    ));
    await tester.pumpAndSettle();
    return router;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    // Sign out through the fixture SDK, not just block the lease: a genuine
    // auth event clears UserScope and cancels the session-expiry timer before
    // the next test. The MockClient handles this request, never a live server.
    await tester.runAsync(() => Supabase.instance.client.auth
        .signOut(scope: SignOutScope.local));
    expect(Supabase.instance.client.auth.currentSession, isNull);
    expect(UserScope.instance.owner, isNull);
    await tester.pumpAndSettle();
  }

  Finder sheetText(String value) => find.descendant(
      of: find.byType(BottomSheet), matching: find.text(value));
  final durationRow = find.text('Thời gian học mỗi ngày');

  for (final (width, dark, scale) in [
    (320.0, false, 2.0),
    (390.0, true, 1.5),
  ]) {
    testWidgets('Settings edits only daily minutes at $width (dark=$dark)',
        (tester) async {
      final prior = dark ? 15 : null;
      await tester.runAsync(() async {
        await signIn('daily-goal-$width');
        if (dark) {
          await RoadmapPreferencesService().save(
              goal: 'Xây nền tảng', minutes: 15, skills: {});
        }
      });
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final router = await open(tester, dark: dark, scale: scale);
      final profile = find.byType(ProfileFoundation);
      int? goal() => tester.widget<ProfileFoundation>(profile)
          .data.studyTime.goalMinutes;
      expect(goal(), prior);
      await tap(tester, find.byTooltip('Cài đặt'));
      expect(router.state.uri.path, '/settings');
      expect(find.text(prior == null ? 'Chưa đặt' : '$prior phút/ngày'),
          findsOneWidget);

      await tap(tester, durationRow);
      expect(sheetText('Thời gian học mỗi ngày'), findsOneWidget);
      for (final minutes in [5, 10, 15, 30]) {
        expect(sheetText('$minutes phút'), findsOneWidget);
      }
      expect(sheetText('60 phút'), findsNothing);
      await tap(tester, sheetText('30 phút'));
      await tap(tester, sheetText('Hủy'));
      expect((await RoadmapPreferencesService().load()).minutes, prior);

      await tap(tester, durationRow);
      await tap(tester, sheetText('30 phút'));
      final before = requests.length;
      await tap(tester, sheetText('Lưu mục tiêu'));
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('30 phút/ngày'), findsOneWidget);
      // The mounted Profile can refresh its existing read-only account
      // presentation when the shared preference notifier fires. The edit
      // itself has no backend write (the direct Settings test checks zero
      // requests during the same save, without a mounted Profile).
      expect(requests.skip(before).every((r) => r.method == 'GET'), isTrue);
      final updated = await RoadmapPreferencesService().load();
      expect(updated.minutes, 30);
      expect(updated.savedGoal, dark ? 'Xây nền tảng' : null);
      if (dark) {
        expect(updated.savedSkills, isEmpty);
      } else {
        expect(updated.savedSkills, isNull);
      }
      expect(tester.takeException(), isNull);

      router.pop();
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/profile');
      expect(goal(), 30);
      expect(tester.widget<ProfileFoundation>(profile)
          .data.studyTime.milliseconds, 0);
      expect(tester.takeException(), isNull);
      await close(tester);
    });
  }

  testWidgets('stale duration editor cannot expose or save old account choice',
      (tester) async {
    await tester.runAsync(() async {
      await signIn('daily-goal-old');
      await RoadmapPreferencesService().saveMinutes(30);
    });
    final oldStorage = UserScopedStorage();
    final prefs = await SharedPreferences.getInstance();
    final original = prefs.getString(oldStorage.namespace!);
    await open(tester, path: '/settings');
    await tap(tester, durationRow);
    await tap(tester, sheetText('5 phút'));
    await tester.runAsync(() async {
      await signIn('daily-goal-new');
      await RoadmapPreferencesService().saveMinutes(15);
    });
    await tester.pumpAndSettle();
    expect(sheetText('Phiên đăng nhập đã thay đổi.'), findsOneWidget);
    expect(sheetText('5 phút'), findsNothing);
    expect(sheetText('Lưu mục tiêu'), findsNothing);
    expect(find.text('30 phút/ngày'), findsNothing);
    await tap(tester, sheetText('Đóng'));
    expect(prefs.getString(oldStorage.namespace!), original);
    expect((await RoadmapPreferencesService().load()).minutes, 15);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('duration read error retries only the current setting',
      (tester) async {
    await tester.runAsync(() async {
      await signIn('daily-goal-corrupt');
      final storage = UserScopedStorage();
      await storage.run(() async =>
          (await storage.open()).setString('roadmap.minutes', 'broken'));
    });
    await open(tester, path: '/settings');
    expect(find.text('Chưa đọc được · Thử lại'), findsOneWidget);
    final storage = UserScopedStorage();
    await storage.run(() async =>
        (await storage.open()).setInt('roadmap.minutes', 10));
    final before = requests.length;
    await tap(tester, durationRow);
    expect(find.text('10 phút/ngày'), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(requests.length, before);
    // A direct Settings edit, with no Profile/other tab mounted, uses only
    // the device preference setter and therefore sends no HTTP at all.
    await tap(tester, durationRow);
    await tap(tester, sheetText('30 phút'));
    await tap(tester, sheetText('Lưu mục tiêu'));
    expect(find.text('30 phút/ngày'), findsOneWidget);
    expect((await RoadmapPreferencesService().load()).minutes, 30);
    expect(requests.length, before);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('guest daily goal is not editable and requests no private data',
      (tester) async {
    await tester.runAsync(() => signIn('daily-goal-prior'));
    await tester.runAsync(() => Supabase.instance.client.auth
        .signOut(scope: SignOutScope.local));
    await tester.pump();
    expect(UserScope.instance.owner, isNull);
    final before = requests.length;
    await open(tester, path: '/settings');
    expect(find.text('Đăng nhập để chỉnh'), findsOneWidget);
    final row = find.ancestor(
        of: durationRow, matching: find.byType(InkWell)).first;
    expect(tester.widget<InkWell>(row).onTap, isNull);
    expect(find.byType(BottomSheet), findsNothing);
    expect(requests.length, before);
    expect(tester.takeException(), isNull);
    await close(tester);
  });
}
