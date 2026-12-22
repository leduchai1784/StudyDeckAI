import 'dart:convert';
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
import 'package:studydeck_ai/features/profile/screens/profile_screen.dart';
import 'package:studydeck_ai/features/profile/screens/settings_screen.dart';

void main() {
  late Supabase db;
  int logouts = 0;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    db = await Supabase.initialize(
        url: 'http://localhost:54321',
        publishableKey: 'test-public',
        authOptions: const FlutterAuthClientOptions(
            autoRefreshToken: false, detectSessionInUri: false),
        httpClient: MockClient((r) async {
          if (r.url.path == '/auth/v1/logout') logouts++;
          return http.Response('[]', 200,
              request: r, headers: {'content-type': 'application/json'});
        }));
  });
  tearDownAll(() async {
    UserScope.instance.dispose();
    await db.dispose();
  });
  var revision = 0;
  Future<void> session(String id, {bool expired = false}) async {
    final expiry = DateTime.now().millisecondsSinceEpoch ~/ 1000 +
        (expired ? -3600 : 3600);
    final payload = base64Url.encode(utf8.encode(
        jsonEncode({'sub': id, 'exp': expiry, 'revision': ++revision})));
    await db.client.auth.setInitialSession(jsonEncode({
      'access_token': 'e30.$payload.test',
      'refresh_token': 'test-refresh',
      'token_type': 'bearer',
      'expires_at': expiry,
      'expires_in': 3600,
      'user': {
        'id': id,
        'aud': 'authenticated',
        'created_at': '2026-01-01T00:00:00Z',
        'app_metadata': {},
        'user_metadata': {}
      }
    }));
  }

  Future<void> openDialog(WidgetTester tester) async {
    logouts = 0;
    await session('first');
    UserScope.instance.attach(db.client);
    expect(UserScope.instance.owner, 'first');
    final router = GoRouter(initialLocation: '/profile', routes: [
      GoRoute(path: '/profile', builder: (_, __) => const ProfileScreen()),
      GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen()),
      GoRoute(path: '/reauth', builder: (_, __) => const Text('Reauth')),
      GoRoute(path: '/onboarding', builder: (_, __) => const Text('Welcome')),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
        child: MaterialApp.router(
            theme: AppTheme.lightTheme, routerConfig: router)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Cài đặt'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Đăng xuất'));
    await tester.tap(find.text('Đăng xuất'));
    await tester.pumpAndSettle();
  }

  Future<void> confirm(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(ElevatedButton, 'Đăng Xuất'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> logout(WidgetTester tester) async {
    await tester
        .runAsync(() => db.client.auth.signOut(scope: SignOutScope.local));
    await tester.pump();
    expect(UserScope.instance.owner, isNull);
  }

  testWidgets('a new Session for the same active account keeps confirmation',
      (tester) async {
    await openDialog(tester);
    final original = db.client.auth.currentSession;
    await session('first');
    expect(db.client.auth.currentSession, isNot(same(original)));
    await confirm(tester);
    for (var i = 0; i < 30 && find.text("Welcome").evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(db.client.auth.currentSession, isNull);
    expect(logouts, 1);
    expect(find.text('Welcome'), findsOneWidget);
  });

  testWidgets('switching accounts invalidates confirmation', (tester) async {
    await openDialog(tester);
    await session('second');
    await confirm(tester);
    expect(db.client.auth.currentUser?.id, 'second');
    expect(logouts, 0);
    expect(find.byType(SettingsScreen), findsOneWidget);
    await logout(tester);
  });

  testWidgets(
      'signing out and back in invalidates confirmation even for the same account',
      (tester) async {
    await openDialog(tester);
    await logout(tester);
    await session('first');
    await confirm(tester);
    expect(db.client.auth.currentUser?.id, 'first');
    expect(logouts, 1);
    await logout(tester);
  });

  testWidgets('cancel keeps the current session', (tester) async {
    await openDialog(tester);
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(db.client.auth.currentUser?.id, 'first');
    expect(logouts, 0);
    await logout(tester);
  });

  testWidgets('expiry while confirming leaves protected settings',
      (tester) async {
    await openDialog(tester);
    await session('first', expired: true);
    await confirm(tester);
    await tester.pumpAndSettle();
    expect(find.text('Reauth'), findsOneWidget);
    expect(logouts, 0);
  });
}
