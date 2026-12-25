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
import 'package:studydeck_ai/features/profile/screens/learning_progress_screen.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_translation_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://progress.invalid',
      publishableKey: 'test-public',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
      ),
      httpClient: MockClient((_) async => http.Response('{}', 503)),
    );
    UserScope.instance.attach(Supabase.instance.client);
  });
  tearDownAll(() => Supabase.instance.dispose());

  Future<void> seed(String owner) async {
    final payload = base64Url.encode(utf8.encode(jsonEncode({'sub': owner})));
    await Supabase.instance.client.auth.setInitialSession(jsonEncode({
      'access_token': 'e30.$payload.test',
      'refresh_token': 'test-refresh',
      'token_type': 'bearer',
      'expires_in': 3600,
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
    final writer = WritingTranslationRepository.instance;
    await writer.markSentenceCompleted('translation-fixture', 0);
    // A repeated completion of the same sentence must not add progress.
    await writer.markSentenceCompleted('translation-fixture', 0);
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Profile opens real progress and returns at $width dp',
        (tester) async {
      await tester.runAsync(() => seed('learning-progress-$width'));
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final router = GoRouter(initialLocation: '/profile', routes: userRoutes);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(width == 320 ? 1.5 : 1)),
          child: child!,
        ),
      ));
      await tester.pumpAndSettle();
      final tile = find.text('Tiến độ học tập');
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pump();
      // Wait for both local storage and any SDK decode isolate that the
      // repository may use; the catalog failure keeps historical counts.
      final expected = find.text('1 câu hoàn thành · Chưa xác định tổng');
      final elapsed = Stopwatch()..start();
      while (expected.evaluate().isEmpty &&
          elapsed.elapsed < const Duration(seconds: 8)) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/profile/progress');
      expect(find.byType(LearningProgressScreen), findsOneWidget);
      expect(expected, findsOneWidget);
      expect(find.text('Writing'), findsOneWidget);
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/profile');
      expect(tile, findsOneWidget);
      expect(find.text('Điểm luyện tập theo kỹ năng'), findsOneWidget);
      expect(find.text('Xem tất cả kết quả Quiz'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
