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
import 'package:studydeck_ai/features/profile/screens/activity_history_screen.dart';
import 'package:studydeck_ai/features/profile/screens/quiz_history_screen.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_original_completion.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_original_task1.dart';
import 'package:studydeck_ai/services/vocabulary_practice_score_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://activity-history.invalid',
      publishableKey: 'test-public',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false, detectSessionInUri: false),
      httpClient: MockClient((_) async => http.Response('{}', 503)),
    );
    UserScope.instance.attach(Supabase.instance.client);
  });
  tearDownAll(() => Supabase.instance.dispose());

  Future<void> signIn(String owner) async {
    final payload = base64Url.encode(utf8.encode(jsonEncode({'sub': owner})));
    await Supabase.instance.client.auth.setInitialSession(jsonEncode({
      'access_token': 'e30.$payload.test',
      'refresh_token': 'test-fixture-refresh',
      'token_type': 'bearer',
      'expires_in': 3600,
      'user': {
        'id': owner, 'aud': 'authenticated', 'role': 'authenticated',
        'created_at': '2026-01-01T00:00:00Z',
        'app_metadata': {}, 'user_metadata': {},
      },
    }));
  }

  Future<void> seed(String owner) async {
    await signIn(owner);
    final storage = UserScopedStorage();
    await storage.run(() async {
      await (await storage.open()).setString(
        'studydeck_quiz_results_v1_A1',
        jsonEncode([
          QuizSession(
            id: 'activity-quiz', deckId: 'A1', totalQuestions: 5,
            correctAnswers: 3, score: 60,
            completedAt: DateTime(2026, 10, 2, 8),
          ).toJson(),
        ]),
      );
    });
    await VocabularyPracticeScoreRepository().record(VocabularyPracticeScore(
      attemptId: 'activity-vocab', deckId: 'A1',
      kind: VocabularyPracticeKind.cefr, correct: 1, total: 2,
      completedAt: DateTime(2026, 10, 1, 8),
    ));
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('actual history route $width dark=$dark sorts retained scores',
          (tester) async {
        await tester.runAsync(() async {
          await seed('activity-$width-$dark');
          // A real completion repository can parse the future timestamp, but
          // it is not a truthful chronological history item. Keep valid Quiz
          // and vocabulary results while marking Writing unavailable.
          final futureRepo = WritingOriginalCompletionRepository(
              lease: UserScope.instance.capture(),
              clock: () => DateTime.now().add(const Duration(days: 2)));
          final prompt = originalWritingTask1Prompts.first;
          await futureRepo.confirm(prompt, achievedWords: prompt.minWords);
        });
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final router = GoRouter(
          initialLocation: '/profile/activity-history', routes: userRoutes);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
        ));
        await tester.pumpAndSettle();
        expect(find.byType(ActivityHistoryScreen), findsOneWidget);
        expect(find.text('02/10/2026'), findsOneWidget);
        expect(find.text('01/10/2026'), findsOneWidget);
        final quiz = find.text('Quiz A1');
        final vocab = find.text('Từ vựng CEFR');
        expect(quiz, findsOneWidget);
        expect(vocab, findsOneWidget);
        expect(tester.getTopLeft(quiz).dy, lessThan(tester.getTopLeft(vocab).dy));
        expect(find.textContaining('3/5 câu đúng'), findsOneWidget);
        expect(find.textContaining('1/2 câu đúng'), findsOneWidget);
        expect(find.text('Lịch sử ngày học'), findsNothing);
        expect(find.text('Một số kết quả chưa tải được'), findsOneWidget);
        expect(find.text('Writing · StudyDeck'), findsOneWidget);
        expect(find.text('Đã xác nhận hoàn thành'), findsNothing);
        await tester.ensureVisible(quiz);
        await tester.tap(quiz);
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/profile/history/A1/activity-quiz');
        expect(find.byType(QuizHistoryScreen), findsOneWidget);
        expect(find.text('3/5 câu đúng'), findsOneWidget);
        expect(find.text('Điểm Quiz đã lưu: 60.0/100'), findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/profile/activity-history');
        expect(quiz, findsOneWidget);
        await tester.runAsync(() => signIn('other-$width-$dark'));
        await tester.pumpAndSettle();
        expect(quiz, findsNothing);
        expect(vocab, findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
