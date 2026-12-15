import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/profile/screens/edit_profile_screen.dart';

void main() {
  const owner = '11111111-1111-4111-8111-111111111111';
  const hidden = {
    'phone': '  test-phone  ',
    'gender': null,
    'pob': 'Old town',
    'province': 'Old province',
    'website': 'https://example.invalid',
    'intro': 'Original introduction',
    'custom_field': 'keep-existing',
  };
  late Supabase supabase;
  late Map<String, dynamic> metadata;
  Map<String, dynamic>? update;
  var syncs = 0;
  Map<String, dynamic> user() => {
        'id': owner,
        'aud': 'authenticated',
        'role': 'authenticated',
        'email': 'learner@example.invalid',
        'created_at': '2026-01-01T00:00:00Z',
        'app_metadata': {'provider': 'google'},
        'user_metadata': metadata,
      };
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    supabase = await Supabase.initialize(
      url: 'http://localhost:54321',
      publishableKey: 'test-public',
      debug: false,
      authOptions: const FlutterAuthClientOptions(
          autoRefreshToken: false, detectSessionInUri: false),
      httpClient: MockClient((request) async {
        Object? body;
        if (request.url.path == '/auth/v1/user') {
          if (request.method == 'PUT') {
            update = jsonDecode(request.body) as Map<String, dynamic>;
            metadata = Map<String, dynamic>.from(update!['data']);
          }
          body = user();
        } else if (request.url.path == '/rest/v1/users') {
          body = {
            'id': owner,
            'email': 'learner@example.invalid',
            'full_name': metadata['full_name']
          };
        } else if (request.url.path == '/rest/v1/rpc/sync_learner_profile') {
          syncs++;
        } else {
          body = [];
        }
        return http.Response(jsonEncode(body), 200,
            request: request, headers: {'content-type': 'application/json'});
      }),
    );
  });
  setUp(() async {
    metadata = {
      ...hidden,
      'firstname': 'Original',
      'lastname': 'Learner',
      'full_name': 'Original Learner',
      'dob': '2004-08-17'
    };
    update = null;
    syncs = 0;
    final expiry =
        DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
            1000;
    final payload = base64Url
        .encode(utf8.encode(jsonEncode({'sub': owner, 'exp': expiry})));
    await supabase.client.auth.setInitialSession(jsonEncode({
      'access_token': 'e30.$payload.test',
      'refresh_token': 'test-refresh',
      'token_type': 'bearer',
      'expires_at': expiry,
      'expires_in': 3600,
      'user': user(),
    }));
    UserScope.instance.attach(supabase.client);
  });
  tearDownAll(() async {
    UserScope.instance.dispose();
    await supabase.dispose();
  });

  Future<void> showEditor(WidgetTester tester, {double scale = 1}) async {
    final router = GoRouter(initialLocation: '/edit', routes: [
      GoRoute(
          path: '/',
          builder: (_, __) => const Scaffold(body: Text('Profile test host')),
          routes: [
            GoRoute(path: 'edit', builder: (_, __) => const EditProfileScreen())
          ]),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      routerConfig: router,
      theme: AppTheme.lightTheme,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> closeEditor(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
        () => supabase.client.auth.signOut(scope: SignOutScope.local));
    await tester.pumpAndSettle();
  }

  for (final width in [320.0, 390.0, 412.0, 800.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('compact edit profile fits $width at scale $scale',
          (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await showEditor(tester, scale: scale);
        expect(find.byType(TextField), findsNWidgets(3));
        expect(tester.widget<TextField>(find.byType(TextField).at(1)).readOnly,
            isTrue);
        for (final label in [
          'Số điện thoại',
          'Giới tính',
          'Quê quán',
          'Tỉnh / Thành phố',
          'Website / Link cá nhân',
          'Giới thiệu bản thân (Intro)'
        ]) {
          expect(find.text(label), findsNothing);
        }
        await tester.ensureVisible(find.text('Lưu thay đổi'));
        await tester.pumpAndSettle();
        expect(find.text('Lưu thay đổi').hitTestable(), findsOneWidget);
        final date = tester.getRect(find.byType(TextField).at(2));
        final save = tester.getRect(find.byType(FilledButton));
        expect(save.top - date.bottom, closeTo(AppSpace.s16, 1));
        expect(tester.takeException(), isNull);
        expect(update, isNull);
        await closeEditor(tester);
      });
    }
  }
  testWidgets('name remains required and validation sends no update',
      (tester) async {
    await showEditor(tester);
    await tester.enterText(find.byType(TextField).first, '  ');
    await tester.ensureVisible(find.text('Lưu thay đổi'));
    await tester.tap(find.text('Lưu thay đổi'));
    await tester.pumpAndSettle();
    expect(find.text('Vui lòng nhập Họ và Tên của bạn.'), findsOneWidget);
    expect(update, isNull);
    expect(syncs, 0);
    await closeEditor(tester);
  });
  testWidgets(
      'visible edits preserve hidden metadata and existing profile sync',
      (tester) async {
    await showEditor(tester);
    await tester.enterText(find.byType(TextField).first, 'New Learner');
    await tester.enterText(find.byType(TextField).at(2), '05/06/2003');
    await tester.ensureVisible(find.text('Lưu thay đổi'));
    await tester.tap(find.text('Lưu thay đổi'));
    await tester.pumpAndSettle();
    expect(update, isNotNull);
    expect(update!.containsKey('email'), isFalse);
    expect(metadata['firstname'], 'New');
    expect(metadata['lastname'], 'Learner');
    expect(metadata['dob'], '2003-06-05');
    for (final entry in hidden.entries) {
      expect(metadata[entry.key], entry.value);
    }
    expect(syncs, 1);
    expect(find.text('Profile test host'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await closeEditor(tester);
  });
}
