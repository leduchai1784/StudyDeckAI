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
import 'package:studydeck_ai/features/profile/screens/learning_progress_screen.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_translation_repository.dart';
import 'package:studydeck_ai/features/skills/reading/models/reading_cam15_three_pin.dart';
import 'package:studydeck_ai/services/reading_cam15_three_receipts.dart';
import 'package:studydeck_ai/services/reading_full_score_repository.dart';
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
    const fullId = '00000000-0000-4000-8000-000000000001';
    await ReadingFullScoreRepository().record(
        ReadingFullPracticeScore.fromOutcome(
          examId: ReadingFullPracticeScore.testId,
          attemptId: fullId,
          answeredCount: 9,
          receivedAt: DateTime.utc(2026, 12, 1),
          outcome: {
            'result_id': fullId,
            'score': 0,
            'total_questions': 40,
            'band_score': null,
            'score_origin': 'server_exact_v1',
          },
        ));
    const threeId = '00000000-0000-4000-8000-000000000002';
    await Cam15ThreeReceipts().record(Cam15ThreeReceipt.fromSubmit(
        threeId,
        40,
        {
          'result_id': threeId,
          'score': 8,
          'total_questions': 40,
          'band_score': null,
          'score_origin': Cam15ThreeReceipt.origin,
          'release_sha': ReadingCam15ThreePin.releaseSha,
        },
        DateTime.utc(2026, 12, 2)));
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
        theme: width == 320 ? AppTheme.lightTheme : AppTheme.darkTheme,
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
      final readingRow = find.byKey(const ValueKey('learning-progress-Reading'));
      expect(find.descendant(
          of: readingRow,
          matching: find.text('2 bài đã nộp · Chưa xác định tổng')),
          findsOneWidget);
      expect(find.descendant(
          of: readingRow, matching: find.text('100%')), findsNothing);
      expect(find.text('Writing'), findsOneWidget);
      await tester.tap(find.byTooltip('Quay lại'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/profile');
      expect(tile, findsOneWidget);
      expect(find.text('Điểm luyện tập theo kỹ năng'), findsNothing);
      expect(find.text('Lịch sử bài làm'), findsOneWidget);
      await openProfileSkillHistory(tester);
      expect(find.text('Điểm luyện tập theo kỹ năng'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
