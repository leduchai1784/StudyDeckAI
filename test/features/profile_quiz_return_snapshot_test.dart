import '../support/open_profile_more.dart';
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
import 'package:studydeck_ai/features/profile/screens/profile_screen.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var requests = 0;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://profile.invalid',
      publishableKey: 'test-public',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
      ),
      httpClient: MockClient((_) async {
        requests++;
        return http.Response('{}', 503);
      }),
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
      await (await storage.open()).setString('user_name', 'Profile fixture');
    });
  }

  const firstDeck = 'HISTORY_RETURN_A';
  const nextDeck = 'HISTORY_RETURN_B';
  Future<void> saveAttempt(
      String deck, String id, int correct, DateTime date) async {
    await FlashcardProgressService().recordQuizResult(QuizSession(
      id: id,
      deckId: deck,
      totalQuestions: 10,
      correctAnswers: correct,
      score: correct * 10.0,
      completedAt: date,
    ));
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Profile refreshes verified Quiz snapshot on Back at $width',
        (tester) async {
      // 320: an initially empty history opens the list.
      // 390: an initially valid existing row opens a direct detail route.
      final directDetail = width == 390;
      await tester.runAsync(() async {
        await signIn('profile-quiz-return-$width');
        if (directDetail) {
          await saveAttempt(firstDeck, 'first', 8, DateTime.utc(2026, 1, 1));
        }
      });

      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final router = GoRouter(initialLocation: '/profile', routes: userRoutes);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
      ));
      await tester.pumpAndSettle();

      ProfileSnapshot snapshot() =>
          tester.widget<ProfileFoundation>(find.byType(ProfileFoundation)).data;
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      expect(snapshot().historyUnavailable, isFalse);
      expect(snapshot().history.map((s) => s.id), directDetail ? ['first'] : []);
      await tapProfileDestination(tester, 'Lịch sử bài làm');
      if (directDetail) {
        await tap(find.text('Quiz $firstDeck'));
        expect(find.text('8/10 câu đúng'), findsOneWidget);
      } else {
        expect(find.text('Chưa có kết quả đã lưu'), findsOneWidget);
      }

      // A completed, valid result reaches the same owner's storage while
      // Profile is underneath its history child route.
      await tester.runAsync(() async {
        await saveAttempt(nextDeck, 'second', 9, DateTime.utc(2026, 1, 2));
      });
      if (directDetail) {
        await tap(find.byTooltip('Tải lại lịch sử Quiz'));
        expect(find.text('8/10 câu đúng'), findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();
      } else {
        await tester.widget<RefreshIndicator>(find.byType(RefreshIndicator)).onRefresh();
        await tester.pumpAndSettle();
      }
      expect(find.text('Quiz $nextDeck'), findsOneWidget);
      final requestsBeforeBack = requests;
      router.pop();
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/profile');

      expect(snapshot().historyUnavailable, isFalse);
      expect(
        snapshot().history.map((s) => s.id),
        directDetail ? ['second', 'first'] : ['second'],
      );
      expect(find.text('Quiz $nextDeck'), findsNothing);
      expect(requests, requestsBeforeBack);
      await tapProfileDestination(tester, 'Lịch sử bài làm');
      expect(find.text('Quiz $nextDeck'), findsOneWidget);
      expect(
        (await FlashcardProgressService().getAllQuizSessions()).length,
        directDetail ? 2 : 1,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
