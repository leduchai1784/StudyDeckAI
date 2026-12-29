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
import 'package:studydeck_ai/features/skills/speaking/services/speaking_completion_store.dart';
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
      // Historical receipts with a valid stored identity but an unavailable
      // catalog transport: Part and response kind remain receipt facts.
      const release = 'studydeck.catalog.v1.speaking_forecast@'
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
      await (await storage.open()).setString(
        SpeakingCompletionStore.storageKey,
        jsonEncode({
          'version': 1,
          'receipts': [
            {
              'sourceRelease': release,
              'topicId': 'speaking_p1_t1',
              'promptId': 'speaking_p1_t1_q1',
              'part': 'part1',
              'confirmedAtUtc': DateTime(2026, 10, 2, 10).toUtc().toIso8601String(),
              'kind': 'typed',
            },
            {
              'sourceRelease': release,
              'topicId': 'speaking_p23_t1',
              'promptId': 'speaking_p23_t1_cue',
              'part': 'part2',
              'confirmedAtUtc': DateTime(2026, 10, 1, 10).toUtc().toIso8601String(),
              'kind': 'recorded',
            },
            {
              'sourceRelease': release,
              'topicId': 'speaking_p23_t1',
              'promptId': 'speaking_p23_t1_p3_q1',
              'part': 'part3',
              'confirmedAtUtc': DateTime(2026, 9, 30, 10).toUtc().toIso8601String(),
              'kind': 'typedAndRecorded',
            },
          ],
        }),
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
        final part1 = find.text('Speaking · Part 1');
        final part2 = find.text('Speaking · Part 2');
        final part3 = find.text('Speaking · Part 3');
        expect(part1, findsOneWidget);
        expect(part2, findsOneWidget);
        expect(part3, findsOneWidget);
        expect(find.textContaining('Đã xác nhận câu trả lời · Văn bản',
            findRichText: true), findsNWidgets(2));
        expect(find.textContaining('Đã xác nhận câu trả lời · Bản ghi âm'),
            findsOneWidget);
        expect(find.textContaining('Văn bản và bản ghi âm'), findsOneWidget);
        expect(tester.getTopLeft(part1).dy, lessThan(tester.getTopLeft(quiz).dy));
        expect(tester.getTopLeft(part2).dy, lessThan(tester.getTopLeft(vocab).dy));
        expect(tester.getTopLeft(vocab).dy, lessThan(tester.getTopLeft(part3).dy));
        expect(find.text('Speaking'), findsNothing);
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
        expect(part1, findsNothing);
        expect(part2, findsNothing);
        expect(part3, findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
