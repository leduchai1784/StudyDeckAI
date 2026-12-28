import '../support/open_profile_more.dart';
import 'dart:async';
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
import 'package:studydeck_ai/services/skill_evidence_service.dart';
import 'package:studydeck_ai/services/grammar_score_repository.dart';
import 'package:studydeck_ai/services/dictation_score_repository.dart';
import 'package:studydeck_ai/services/reading_full_score_repository.dart';
import 'package:studydeck_ai/features/skills/listening/models/ipa_practice_attempt.dart';
import 'package:studydeck_ai/features/profile/widgets/skill_evidence_panel.dart';
import 'package:studydeck_ai/services/vocabulary_practice_score_repository.dart';
import '../support/ipa_practice_fixtures.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Completer<void>? readingGate;
  final requests = <Uri>[];
  final cloudErrors = <String, String>{};
  final ipaRequests = <Uri>[];
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://profile.invalid',
      publishableKey: 'test-public',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
      ),
      httpClient: MockClient((request) async {
        final uri = request.url;
        if (uri.path.contains('ipa_practice')) ipaRequests.add(uri);
        if (!uri.path.endsWith('/reading_results') &&
            !uri.path.endsWith('/listening_results')) {
          return http.Response('{}', 503, request: request);
        }
        requests.add(uri);
        final owner = (uri.queryParameters['user_id'] ?? '').replaceFirst('eq.', '');
        final reading = uri.path.endsWith('/reading_results');
        if (reading && readingGate != null) await readingGate!.future;
        final error = cloudErrors[reading ? 'reading' : 'listening'];
        if (error != null) {
          final status = switch (error) {
            '42P01' || 'PGRST205' => 404,
            '42501' => 403,
            'PGRST301' => 401,
            'PGRST000' => 503,
            _ => 400,
          };
          return http.Response(jsonEncode({
            'code': error,
            'message': 'Synthetic response failure',
            'details': null,
            'hint': null,
          }), status, request: request,
              headers: {'content-type': 'application/json'});
        }
        final results = <Map<String, Object>>[];
        if (owner.startsWith('score-zero-') && reading) {
          results.add({
            'id': 'reading-zero',
            'user_id': owner,
            'score_origin': 'server_exact_v1',
            'completed_at': '2026-12-23T10:00:00Z',
            'score': 0,
            'total_questions': 6,
          });
        }
        if (owner.startsWith('learner-') && reading) {
          results.add({
            'id': 'reading-1',
            'user_id': owner,
            'score_origin': 'server_exact_v1',
            'completed_at': '2026-12-23T10:00:00Z',
            'score': 4,
            'total_questions': 6,
          });
        }
        if (owner.startsWith('new-') && !reading) {
          results.add({
            'id': 'listening-2',
            'user_id': owner,
            'score_origin': 'server_exact_v1',
            'completed_at': '2026-12-23T10:00:00Z',
            'correct_count': 2,
            'total_count': 4,
          });
        }
        return http.Response(jsonEncode(results), 200,
            request: request,
            headers: {'content-type': 'application/json'});
      }),
    );
    UserScope.instance.attach(Supabase.instance.client);
  });
  tearDownAll(() => Supabase.instance.dispose());
  tearDown(() => cloudErrors.clear());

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

  test('PostgREST transport reads trusted score outside fake UI clock', () async {
    await signIn('learner-transport');
    final service = SkillEvidenceService(Supabase.instance.client);
    final rows = await Supabase.instance.client.from('reading_results')
        .select('id,user_id,score_origin,completed_at,score,total_questions')
        .eq('user_id', 'learner-transport')
        .eq('score_origin', 'server_exact_v1')
        .limit(20);
    expect(rows.single['score'], 4);
    final result = await service.reading();
    expect(result.correct, 4, reason: 'unavailable=${result.unavailable}');
    expect(result.total, 6);
    expect((await service.listening()).correct, isNull);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('Profile skill evidence uses current owner at $width',
        (tester) async {
      const cefrKey = 'vocabulary-meaning-score-receipts:cefr:v1';
      final saved = <String, String>{};
      void expectRow(String label, String summary, [String? count]) {
        final row = find.ancestor(
          of: find.text(label),
          matching: find.byType(Column),
        ).first;
        expect(find.descendant(of: row, matching: find.text(summary)), findsOneWidget);
        if (count != null) {
          expect(find.descendant(of: row, matching: find.text(count)), findsOneWidget);
        }
      }

      requests.clear();
      ipaRequests.clear();
      await tester.runAsync(() async {
        await signIn('learner-$width');
        final repo = VocabularyPracticeScoreRepository();
        for (final (kind, correct, total, day) in [
          (VocabularyPracticeKind.cefr, 5, 5, 1),
          (VocabularyPracticeKind.cefr, 0, 5, 2),
          (VocabularyPracticeKind.ielts, 3, 7, 3),
        ]) {
          await repo.record(VocabularyPracticeScore(
            attemptId: 'practice-$day',
            deckId: 'deck-${kind.name}',
            kind: kind,
            correct: correct,
            total: total,
            completedAt: DateTime.utc(2026, 12, day),
          ));
        }
        for (final day in [2, 1]) {
          final id = '00000000-0000-4000-8000-00000000000$day';
          final date = DateTime.utc(2026, 12, day);
          await ReadingFullScoreRepository().record(
            ReadingFullPracticeScore.fromOutcome(
              examId: ReadingFullPracticeScore.testId,
              attemptId: id,
              answeredCount: day == 2 ? 9 : 40,
              receivedAt: date,
              outcome: {
                'result_id': id,
                'score': day == 2 ? 0 : 32,
                'total_questions': 40,
                'band_score': null,
                'score_origin': 'server_exact_v1',
              },
            ),
          );
          await DictationScoreRepository().record(DictationPracticeScore(
            attemptId: id,
            exerciseId: 'exercise',
            exactCount: day == 2 ? 0 : 2,
            checkedCount: 2,
            totalCount: 5,
            wordMatchRatio: day == 2 ? 0.678 : 1,
            completedAt: date,
          ));
        }
        await FlashcardProgressService().recordQuizResult(QuizSession(
            id: 'quiz-zero',
            deckId: 'A1',
            totalQuestions: 10,
            correctAnswers: 0,
            score: 0,
            completedAt: DateTime.utc(2026, 12, 23)));
        await GrammarScoreRepository().record(GrammarPracticeScore.fromOutcome(
            attemptId: 'grammar-A',
            expectedTotal: 3,
            receivedAt: DateTime.utc(2026, 12, 23),
            outcome: {
              'result_id': 'grammar-A',
              'score': 1,
              'total_questions': 3,
              'band_score': null,
              'score_origin': 'server_exact_v1',
            }));
        final attempt = IpaPracticeAttempt.start(pair)
            .answer(pair.questions[0], 'bed')
            .next()
            .answer(pair.questions[1], 'bed')
            .next();
        final storage = UserScopedStorage();
        await storage.run(() async {
          final prefs = await storage.open();
          for (final key in [
            cefrKey,
            ReadingFullScoreRepository.key,
            DictationScoreRepository.key,
          ]) {
            saved[key] = prefs.getString(key)!;
            await prefs.setString(key, 'broken');
          }
          await prefs.setString('ipa_practice_v1', jsonEncode({
            'version': 1,
            'attempts': [{
              'state': attempt.toJson(),
              'revision': 0,
              'operation_id': 'ipa-A',
              'pending': true,
              'conflict': false,
            }],
          }));
        });
      });
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Future<GoRouter> openProfile() async {
        final router = GoRouter(initialLocation: '/ai', routes: userRoutes);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: router,
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(width == 320 ? 2 : 1.25)),
                child: child!)));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.person_outline));
        // Do not advance the fake clock through the HTTP timeout before the
        // mocked PostgREST request gets real asynchronous execution.
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 20));
          await tester.runAsync(() async {
            await Future<void>.delayed(const Duration(milliseconds: 20));
          });
        }
        await tester.pumpAndSettle();
        await openProfileSkillHistory(tester);
        return router;
      }

      final first = await openProfile();
      expect(first.state.uri.path, '/profile/activity-history');
      expect(find.text('Điểm luyện tập theo kỹ năng'), findsOneWidget);
      expectRow('Quiz bộ thẻ', '0/10 câu đúng', '1 lượt còn lưu');
      expectRow('Từ vựng CEFR', 'Chưa tải được kết quả');
      expectRow('Đọc 40 câu', 'Chưa tải được kết quả');
      expectRow('Nghe chép chính tả', 'Chưa tải được kết quả');
      expectRow('Từ vựng IELTS', '3/7 câu đúng', '1 lượt còn lưu');
      expect(requests.where((uri) =>
          uri.queryParameters['user_id'] == 'eq.learner-$width').length, 2,
          reason: requests.join('\n'));
      expect(find.text('4/6 câu đúng'), findsOneWidget,
          reason: 'Không tải được: ${find.text("Chưa tải được kết quả").evaluate().length}; '
              'chưa có: ${find.text("Chưa có điểm").evaluate().length}');
      expect(find.text('1 lượt gần nhất (tối đa 20)'), findsOneWidget);
      expect(find.text('1/3 câu đúng'), findsOneWidget);
      expect(find.text('Lượt chấm máy chủ đã lưu trên máy'), findsOneWidget);
      expect(find.text('1/2 câu đúng'), findsOneWidget);
      expect(find.text('Phân biệt âm IPA'), findsOneWidget);
      expect(find.textContaining('không phải điểm Nói'), findsOneWidget);
      expectRow('Đọc · Cambridge 15 Test 3', 'Chưa có điểm');
      expectRow('Reading tự luyện StudyDeck', 'Chưa có điểm');
      expectRow('Reading 15 câu StudyDeck', 'Chưa có điểm');
      expectRow('Listening tự luyện StudyDeck', 'Chưa có điểm');
      expectRow('Ngữ pháp tự luyện StudyDeck', 'Chưa có điểm');
      expect(find.text('Chưa có điểm'), findsNWidgets(8));
      expect(ipaRequests, isEmpty);
      expect(find.textContaining('không quy đổi thành Band IELTS'), findsOneWidget);
      expect(requests.every((uri) =>
          uri.queryParameters['score_origin'] == 'eq.server_exact_v1' &&
          uri.queryParameters['limit'] == '20' &&
          !uri.queryParameters['select']!.contains('user_answers')), isTrue);
      expect(tester.takeException(), isNull);

      final refresh = find.text('Làm mới kết quả');
      await tester.ensureVisible(refresh);
      await tester.pumpAndSettle();
      requests.clear();
      await tester.runAsync(() async {
        final storage = UserScopedStorage();
        await storage.run(() async {
          final prefs = await storage.open();
          for (final entry in saved.entries) {
            await prefs.setString(entry.key, entry.value);
          }
        });
      });
      readingGate = Completer<void>();
      try {
        final gate = Completer<void>();
        final pending = UserScopedStorage().run(() => gate.future);
        try {
          await tester.tap(refresh);
          await tester.pump();
          expectRow('Từ vựng CEFR', 'Đang tải kết quả');
          expectRow('Đọc 40 câu', 'Đang tải kết quả');
          expectRow('Nghe chép chính tả', 'Đang tải kết quả');
          expectRow('Từ vựng IELTS', 'Đang tải kết quả');
        } finally {
          gate.complete();
          await pending;
        }
        await tester.pump();
        expect(find.text('Đang tải kết quả'), findsWidgets);
        expect(find.text('4/6 câu đúng'), findsNothing);
        for (var i = 0; i < 20 && requests.length < 2; i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 20)));
          await tester.pump(const Duration(milliseconds: 20));
        }
        expect(requests.any((uri) => uri.path.endsWith('/reading_results')), isTrue);
        expect(find.text('Đang tải kết quả'), findsWidgets);
        expect(find.text('1/3 câu đúng'), findsOneWidget);
        expect(find.text('1/2 câu đúng'), findsOneWidget);
        expectRow('Từ vựng CEFR', '0/5 câu đúng', '2 lượt còn lưu');
        expectRow('Từ vựng IELTS', '3/7 câu đúng', '1 lượt còn lưu');
        expectRow('Đọc 40 câu', '0/40 câu đúng', '2 lượt còn lưu');
        expectRow('Đọc 40 câu',
            'Đã trả lời 9/40 · Sai 9 · Bỏ trống 31');
        expectRow('Nghe chép chính tả', '0/2 câu khớp hoàn toàn', '2 lượt còn lưu');
        expectRow('Nghe chép chính tả', 'Đã kiểm tra 2/5 câu',
            'Tỉ lệ khớp từ trung bình: 67%');
        expectRow('Nghe', 'Chưa có điểm');
        await tester.runAsync(() => signIn('new-$width'));
      } finally {
        readingGate!.complete();
        readingGate = null;
      }
      await tester.pumpAndSettle();
      expect(find.text('4/6 câu đúng'), findsNothing);
      expect(find.text('0/10 câu đúng'), findsNothing);
      expect(find.text('0/5 câu đúng'), findsNothing);
      expect(find.text('0/40 câu đúng'), findsNothing);
      expect(find.text('0/2 câu khớp hoàn toàn'), findsNothing);
      expect(find.text('3/7 câu đúng'), findsNothing);
      expect(find.text('1/3 câu đúng'), findsNothing);
      expect(find.text('1/2 câu đúng'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      final second = await openProfile();
      expect(second.state.uri.path, '/profile/activity-history');
      expect(find.text('2/4 câu đúng'), findsOneWidget);
      expect(find.text('4/6 câu đúng'), findsNothing);
      expect(find.text('0/10 câu đúng'), findsNothing);
      expect(find.text('0/5 câu đúng'), findsNothing);
      expect(find.text('0/40 câu đúng'), findsNothing);
      expect(find.text('0/2 câu khớp hoàn toàn'), findsNothing);
      expect(find.text('3/7 câu đúng'), findsNothing);
      expect(find.text('1/3 câu đúng'), findsNothing);
      expect(find.text('1/2 câu đúng'), findsNothing);
      expectRow('Từ vựng CEFR', 'Chưa có điểm');
      expectRow('Đọc 40 câu', 'Chưa có điểm');
      expectRow('Nghe chép chính tả', 'Chưa có điểm');
      expectRow('Từ vựng IELTS', 'Chưa có điểm');
      expectRow('Đọc · Cambridge 15 Test 3', 'Chưa có điểm');
      expectRow('Reading tự luyện StudyDeck', 'Chưa có điểm');
      expectRow('Reading 15 câu StudyDeck', 'Chưa có điểm');
      expectRow('Listening tự luyện StudyDeck', 'Chưa có điểm');
      expectRow('Ngữ pháp tự luyện StudyDeck', 'Chưa có điểm');
      expect(find.text('Chưa có điểm'), findsNWidgets(15));
      expect(ipaRequests, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  test('PostgREST schema status distinguishes exact codes, denial, empty and zero',
      () async {
    await signIn('source-status-transport');
    final service = SkillEvidenceService(Supabase.instance.client);
    const missing = {'42P01', '42703', 'PGRST204', 'PGRST205'};
    for (final code in [
      ...missing, '42501', 'PGRST301', 'PGRST000', 'XX000',
    ]) {
      cloudErrors['reading'] = code;
      final evidence = await service.reading();
      expect(evidence.unavailable, isTrue, reason: code);
      expect(evidence.schemaUnavailable, missing.contains(code), reason: code);
      expect(evidence.correct, isNull, reason: code);
      expect(evidence.total, isNull, reason: code);
    }
    cloudErrors.clear();
    final empty = await service.reading();
    expect(empty.unavailable, isFalse);
    expect(empty.schemaUnavailable, isFalse);
    expect(empty.correct, isNull);
    // New authentication generation must not re-use the original service.
    await signIn('score-zero-transport');
    await expectLater(service.reading(), throwsA(isA<UserScopeException>()));
    final zero = await SkillEvidenceService(Supabase.instance.client).reading();
    expect(zero.unavailable, isFalse);
    expect(zero.schemaUnavailable, isFalse);
    expect(zero.correct, 0);
    expect(zero.total, 6);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('Shared score source absent is distinct from denial, local zero and empty at $width',
        (tester) async {
      await tester.runAsync(() async {
        await signIn('score-zero-$width');
        const id = '00000000-0000-4000-8000-000000000009';
        await ReadingFullScoreRepository().record(
          ReadingFullPracticeScore.fromOutcome(
            examId: ReadingFullPracticeScore.testId,
            attemptId: id,
            answeredCount: 9,
            receivedAt: DateTime.utc(2026, 12, 23),
            outcome: {
              'result_id': id,
              'score': 0,
              'total_questions': 40,
              'band_score': null,
              'score_origin': 'server_exact_v1',
            },
          ),
        );
      });
      requests.clear();
      cloudErrors['reading'] = width == 320 ? '42703' : 'PGRST205';
      cloudErrors['listening'] = '42501';
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: width == 320 ? ThemeMode.dark : ThemeMode.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
        home: const Scaffold(
          body: SingleChildScrollView(
            child: SkillEvidencePanel(history: [], historyUnavailable: false),
          ),
        ),
      ));

      Future<void> flushReads() async {
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 20));
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 20)));
        }
        await tester.pumpAndSettle();
      }

      Finder row(String label) => find.ancestor(
        of: find.text(label), matching: find.byType(Column)).first;
      void expectRow(String label, String summary) =>
          expect(find.descendant(of: row(label), matching: find.text(summary)),
              findsOneWidget);
      await flushReads();
      expectRow('Đọc', 'Nguồn điểm máy chủ chưa khả dụng');
      expectRow('Nghe', 'Chưa tải được kết quả');
      expectRow('Đọc 40 câu', '0/40 câu đúng');
      expect(requests, hasLength(2));

      // A schema cache/release can become available later. Existing manual
      // refresh must still query, never convert a failure to empty/zero.
      cloudErrors.clear();
      final refresh = find.text('Làm mới kết quả');
      await tester.ensureVisible(refresh);
      await tester.tap(refresh);
      await flushReads();
      expectRow('Đọc', '0/6 câu đúng');
      expectRow('Nghe', 'Chưa có điểm');
      expectRow('Đọc 40 câu', '0/40 câu đúng');
      expect(requests, hasLength(4));
      expect(requests.every((uri) =>
          uri.queryParameters['score_origin'] == 'eq.server_exact_v1' &&
          uri.queryParameters['limit'] == '20' &&
          !uri.queryParameters['select']!.contains('user_answers')), isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
