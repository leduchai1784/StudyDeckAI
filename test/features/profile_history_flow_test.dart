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
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://profile.invalid',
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

  Future<void> signIn(String owner) async {
    final payload = base64Url.encode(utf8.encode(jsonEncode({'sub': owner})));
    await Supabase.instance.client.auth.setInitialSession(
      jsonEncode({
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
      }),
    );
    final storage = UserScopedStorage();
    await storage.run(() async {
      final prefs = await storage.open();
      await prefs.setString(
          'user_name', 'Người học có tên hiển thị dài để kiểm tra bố cục');
    });
  }

  const deck = 'IELTS_VOCABULARY_EDUCATION_REVIEW';
  const key = 'studydeck_quiz_results_v1_$deck';
  const warning = 'Chưa đọc được lịch sử Quiz. Mở lịch sử để thử lại.';
  for (final width in [320.0, 390.0]) {
    testWidgets('Profile reflects recovered Quiz history at $width', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await signIn('learner-$width');
        final storage = UserScopedStorage();
        await storage.run(() async {
          final prefs = await storage.open();
          await prefs.setString(key, 'invalid');
        });
      });
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final router = GoRouter(initialLocation: '/ai', routes: userRoutes);
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(
          theme: AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(width == 320 ? 2 : 1)),
            child: child!,
          ),
        ),
      );
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap(find.byIcon(Icons.person_outline));
      expect(find.text(warning), findsOneWidget);
      await tap(find.text('Xem tất cả kết quả Quiz'));
      expect(find.text('Thử lại'), findsOneWidget);
      // Simulate a transient read failure resolving before the next attempt.
      final storage = UserScopedStorage();
      await storage.run(() async {
        final prefs = await storage.open();
        await prefs.setString(key, '[]');
      });
      await FlashcardProgressService().recordQuizResult(
        QuizSession(
          id: 'attempt',
          deckId: deck,
          totalQuestions: 10,
          correctAnswers: 8,
          score: 80,
          completedAt: DateTime.utc(2026, 1, 1),
        ),
      );
      await tap(find.text('Thử lại'));
      await tap(find.text('Quiz $deck'));
      expect(find.text('8/10 câu đúng'), findsOneWidget);
      await tap(find.byTooltip('Quay lại'));
      await tap(find.byTooltip('Quay lại'));
      expect(router.state.uri.path, '/profile');
      expect(find.text(warning), findsNothing);
      expect(find.text('8/10'), findsOneWidget);

      await tap(find.text('Xem tất cả kết quả Quiz'));
      expect(find.text('Quiz $deck'), findsOneWidget);
      await tester.runAsync(() => signIn('new-$width'));
      await tester.pumpAndSettle();
      expect(find.text('Quiz $deck'), findsNothing);
      // Remount the authenticated shell, as on a new login.
      await tester.pumpWidget(const SizedBox.shrink());
      final fresh = GoRouter(initialLocation: '/ai', routes: userRoutes);
      addTearDown(fresh.dispose);
      await tester.pumpWidget(
          MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: fresh));
      await tap(find.byIcon(Icons.person_outline));
      expect(find.text('Chưa có kết quả luyện Quiz.'), findsOneWidget);
      await tap(find.text('Xem tất cả kết quả Quiz'));
      expect(find.text('Chưa có kết quả Quiz'), findsOneWidget);
      expect(find.text('Quiz $deck'), findsNothing);
      await tap(find.byTooltip('Quay lại'));
      expect(fresh.state.uri.path, '/profile');
    });
  }
}
