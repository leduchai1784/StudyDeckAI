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
      'refresh_token': 'test-fixture-refresh',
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

  // Settings used to include a second daily goal editor. Exercise the
  // shared preference service while this route is open and verify isolation.
  void checkSettings() {
    expect(find.text('Thời gian học mỗi ngày'), findsNothing);
    expect(find.text('Mục tiêu & trình độ'), findsNothing);
    expect(find.text('Thông tin hồ sơ'), findsNothing);
    expect(find.text('Nhắc nhở học tập'), findsOneWidget);
  }
  final durationRow = find.text('Thời gian học mỗi ngày');

  for (final (width, dark, scale) in [
    (320.0, false, 2.0),
    (390.0, true, 1.5),
    (320.0, false, 1.5),
    (320.0, true, 1.5),
    (390.0, false, 1.5),
  ]) {
    testWidgets('Settings preserves shared goal at $width dark=$dark scale=$scale',
        (tester) async {
      final prior = dark ? 15 : null;
      await tester.runAsync(() async {
        await signIn('daily-goal-$width-$dark-$scale');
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
      checkSettings();
      expect(RoadmapPreferencesService.durations, containsAll([5, 10, 15, 30]));
      expect(RoadmapPreferencesService.durations, isNot(contains(60)));
      expect((await RoadmapPreferencesService().load()).minutes, prior);
      final before = requests.length;
      await RoadmapPreferencesService().saveMinutes(30);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('30 phút/ngày'), findsNothing);
      checkSettings();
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

  testWidgets('Settings cannot expose or save a stale account goal',
      (tester) async {
    await tester.runAsync(() async {
      await signIn('daily-goal-old');
      await RoadmapPreferencesService().saveMinutes(30);
    });
    final oldStorage = UserScopedStorage();
    final prefs = await SharedPreferences.getInstance();
    final original = prefs.getString(oldStorage.namespace!);
    await open(tester, path: '/settings');
    checkSettings();
    final stale = RoadmapPreferencesService();
    await tester.runAsync(() async {
      await signIn('daily-goal-new');
      await RoadmapPreferencesService().saveMinutes(15);
    });
    await tester.pumpAndSettle();
    checkSettings();
    await expectLater(stale.saveMinutes(5), throwsA(isA<UserScopeException>()));
    expect(find.text('5 phút'), findsNothing);
    expect(find.text('Lưu mục tiêu'), findsNothing);
    expect(find.text('30 phút/ngày'), findsNothing);
    expect(find.text('15 phút/ngày'), findsNothing);
    expect(prefs.getString(oldStorage.namespace!), original);
    expect((await RoadmapPreferencesService().load()).minutes, 15);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('corrupt duration survives Settings until the shared preference is repaired',
      (tester) async {
    await tester.runAsync(() async {
      await signIn('daily-goal-corrupt');
      final storage = UserScopedStorage();
      await storage.run(() async =>
          (await storage.open()).setString('roadmap.minutes', 'broken'));
    });
    await open(tester, path: '/settings');
    checkSettings();
    final storage = UserScopedStorage();
    expect(await storage.run(() async =>
        (await storage.open()).getString('roadmap.minutes')), 'broken');
    await expectLater(RoadmapPreferencesService().load(), throwsA(isA<TypeError>()));
    await storage.run(() async =>
        (await storage.open()).setInt('roadmap.minutes', 10));
    final before = requests.length;
    expect((await RoadmapPreferencesService().load()).minutes, 10);
    expect(find.text('10 phút/ngày'), findsNothing);
    expect(find.byType(BottomSheet), findsNothing);
    expect(requests.length, before);
    await RoadmapPreferencesService().saveMinutes(30);
    await tester.pumpAndSettle();
    checkSettings();
    expect(find.text('30 phút/ngày'), findsNothing);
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
    checkSettings();
    expect(durationRow, findsNothing);
    await expectLater(RoadmapPreferencesService().saveMinutes(5),
        throwsA(isA<UserScopeException>()));
    expect(find.byType(BottomSheet), findsNothing);
    expect(requests.length, before);
    expect(tester.takeException(), isNull);
    await close(tester);
  });
}
