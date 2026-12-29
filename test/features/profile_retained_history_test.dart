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
import 'package:studydeck_ai/services/dictation_score_repository.dart';
import 'package:studydeck_ai/services/grammar_score_repository.dart';
import 'package:studydeck_ai/services/reading_cam15_three_receipts.dart';
import 'package:studydeck_ai/services/reading_full_score_repository.dart';
import 'package:studydeck_ai/services/vocabulary_practice_score_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/ipa_evidence_fixtures.dart';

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
      httpClient: MockClient((request) async {
        requests++;
        return http.Response('[]', 200,
            request: request, headers: {'content-type': 'application/json'});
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
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Profile opens local score history at $width', (tester) async {
      const key = 'vocabulary-meaning-score-receipts:cefr:v1';
      late String saved;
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
          await Cam15ThreeReceipts().record(
            Cam15ThreeReceipt.fromSubmit(
                id,
                9,
                {
                  'result_id': id,
                  'score': day == 2 ? 0 : 8,
                  'total_questions': 40,
                  'score_origin': Cam15ThreeReceipt.origin,
                  'release_sha':
                      '49ee770d77c9e1325d4bdf6f4e8de670ebba6be742d4aad47236d8df130b0be8',
                  'band_score': null,
                },
                date),
          );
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

        final storage = UserScopedStorage();
        await storage.run(() async {
          final prefs = await storage.open();
          // Preserve one older receipt from before answeredCount existed.
          final legacyReading = ReadingFullPracticeScore.fromOutcome(
            examId: ReadingFullPracticeScore.testId,
            attemptId: '00000000-0000-4000-8000-000000000003',
            answeredCount: 35,
            receivedAt: DateTime.utc(2026, 11, 30),
            outcome: {
              'result_id': '00000000-0000-4000-8000-000000000003',
              'score': 11,
              'total_questions': 40,
              'band_score': null,
              'score_origin': 'server_exact_v1',
            },
          ).toJson()..remove('answeredCount');
          final cachedReading = jsonDecode(
              prefs.getString(ReadingFullScoreRepository.key)!) as List;
          await prefs.setString(ReadingFullScoreRepository.key,
              jsonEncode([...cachedReading, legacyReading]));
          await prefs.setString(
              GrammarScoreRepository.key,
              jsonEncode([
                for (final day in [1, 2])
                  {
                    'attemptId': 'legacy-$day',
                    'score': day == 2 ? 0 : 4,
                    'total': 6,
                    'receivedAt':
                        DateTime.utc(2026, 12, day, 10).toIso8601String(),
                    'origin': 'server_exact_v1',
                  },
              ]));
          await prefs.setString(
              'ipa_practice_v1',
              jsonEncode({
                'version': 1,
                'attempts': [
                  entry(attempt('first', 1)),
                  entry(attempt('zero', 2, zero: true)),
                  entry(attempt('draft', 3, completed: false)),
                  entry(attempt('review', 4, parentId: 'first')),
                  entry(attempt('conflict', 5), conflict: true),
                  entry(attempt('fork1', 6)),
                  entry(attempt('fork2', 6)),
                ],
              }));
          saved = prefs.getString(key)!;
          await prefs.setString(key, 'broken');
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

      Future<void> open(String label) async {
        final row = find
            .ancestor(of: find.text(label), matching: find.byType(Column))
            .first;
        final button =
            find.descendant(of: row, matching: find.text('Xem lịch sử'));
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.text('Lịch sử · $label'), findsOneWidget);
      }

      Future<void> back() async {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing);
        expect(first.state.uri.path, '/profile/activity-history');
        expect(tester.takeException(), isNull);
      }

      final sheet = find.byType(BottomSheet);
      Finder result(String text) =>
          find.descendant(of: sheet, matching: find.textContaining(text));
      final before = requests;
      expect(find.text('Xem lịch sử'), findsNWidgets(11));
      for (final label in [
        'Reading tự luyện StudyDeck',
        'Reading 15 câu StudyDeck',
        'Listening tự luyện StudyDeck',
        'Ngữ pháp tự luyện StudyDeck',
      ]) {
        final row = find.ancestor(
            of: find.text(label), matching: find.byType(Column)).first;
        expect(find.descendant(of: row, matching: find.text('Chưa có điểm')),
            findsOneWidget);
        expect(find.descendant(of: row, matching: find.text('Xem lịch sử')),
            findsOneWidget);
      }
      await open('Reading 15 câu StudyDeck');
      expect(result('Chưa có lượt nào được lưu trên máy này.'), findsOneWidget);
      await back();
      await open('Từ vựng CEFR');
      expect(result('Chưa đọc được'), findsOneWidget);
      final storage = UserScopedStorage();
      await storage
          .run(() async => (await storage.open()).setString(key, saved));
      final prefs = await SharedPreferences.getInstance();
      final original = prefs.getString(storage.namespace!);
      await tester.ensureVisible(result('Thử lại'));
      await tester.pumpAndSettle();
      await tester.tap(result('Thử lại'));
      await tester.pumpAndSettle();
      expect(result('0/5 câu đúng'), findsOneWidget);
      expect(result('5/5 câu đúng'), findsOneWidget);
      expect(result('/2026 ·'), findsNWidgets(2));
      expect(result('3/7'), findsNothing);
      await back();

      final grammar = GrammarScoreRepository();
      final receipts = await grammar.readHistory();
      final evidence = await grammar.readEvidence();
      expect(receipts, hasLength(evidence.count));
      expect(receipts.first.correct, evidence.correct);
      expect(receipts.first.hasExactSection, isFalse);
      expect(receipts.clear, throwsUnsupportedError);
      for (final (label, cacheKey, latest, older) in [
        ('Đọc · Cambridge 15 Test 3', Cam15ThreeReceipts.key, '0/40', '8/40'),
        ('Ngữ pháp', GrammarScoreRepository.key, '0/6', '4/6'),
        ('Phân biệt âm IPA', 'ipa_practice_v1', '0/2', '1/2'),
      ]) {
        final row = find
            .ancestor(of: find.text(label), matching: find.byType(Column))
            .first;
        expect(
          find.descendant(of: row, matching: find.text('$latest câu đúng')),
          findsOneWidget,
        );
        await open(label);
        expect(result('câu đúng'), findsNWidgets(2));
        expect(
          tester.getTopLeft(result(latest)).dy,
          lessThan(tester.getTopLeft(result(older)).dy),
        );
        if (label == 'Đọc · Cambridge 15 Test 3') {
          expect(result('Nhận kết quả:'), findsNWidgets(2));
          expect(result('Đã trả lời 9/40'), findsNWidgets(2));
          expect(result('32/40'), findsNothing);
        } else if (label == 'Ngữ pháp') {
          expect(result('Nhận kết quả:'), findsNWidgets(2));
          expect(result('legacy-'), findsNothing);
        } else {
          expect(result('đang lưu trên máy này'), findsOneWidget);
          expect(result('bed'), findsNothing);
        }
        await back();
        final raw = await storage.run(() async {
          final cache = await storage.open();
          final value = cache.getString(cacheKey)!;
          await cache.setString(cacheKey, 'broken');
          return value;
        });
        await open(label);
        expect(result('Chưa đọc được'), findsOneWidget);
        expect(result('Chưa có lượt'), findsNothing);
        await storage
            .run(() async => (await storage.open()).setString(cacheKey, raw));
        await tester.ensureVisible(result('Thử lại'));
        await tester.pumpAndSettle();
        await tester.tap(result('Thử lại'));
        await tester.pumpAndSettle();
        expect(result(latest), findsOneWidget);
        await back();
      }

      final gate = Completer<void>();
      final pending = storage.run(() => gate.future);
      try {
        await open('Từ vựng IELTS');
        expect(result('Đang tải lịch sử'), findsOneWidget);
        await back();
      } finally {
        gate.complete();
        await pending;
      }
      await open('Từ vựng IELTS');
      expect(result('3/7 câu đúng'), findsOneWidget);
      expect(result('0/5'), findsNothing);
      await back();
      await open('Đọc 40 câu');
      expect(result('0/40 câu đúng'), findsOneWidget);
      expect(result('32/40 câu đúng'), findsOneWidget);
      expect(result('11/40 câu đúng'), findsOneWidget);
      expect(result('Đã trả lời 9/40 · Sai 9 · Bỏ trống 31'), findsOneWidget);
      expect(result('Đã trả lời 40/40 · Sai 8 · Bỏ trống 0'), findsOneWidget);
      expect(result('Chưa lưu số câu đã trả lời'), findsOneWidget);
      expect(result('Nhận kết quả:'), findsNWidgets(3));
      expect(result('Band'), findsNothing);
      await back();
      await open('Nghe chép chính tả');
      expect(result('0/2 câu khớp hoàn toàn'), findsOneWidget);
      expect(result('Đã kiểm tra 2/5 câu'), findsWidgets);
      expect(result('67%'), findsOneWidget);
      expect(prefs.getString(storage.namespace!), original);
      expect(requests, before);
      await back();
      final blocker = Completer<void>();
      final blocked = storage.run(() => blocker.future);
      try {
        await open(width == 320 ? 'Ngữ pháp' : 'Phân biệt âm IPA');
        expect(result('Đang tải lịch sử'), findsOneWidget);
        await tester.runAsync(() => signIn('new-$width'));
      } finally {
        blocker.complete();
        // The transaction holding the queue belongs to the expired lease.
        await expectLater(blocked, throwsA(isA<UserScopeException>()));
      }
      await tester.pumpAndSettle();
      expect(find.textContaining('0/6 câu đúng'), findsNothing);
      expect(find.textContaining('0/2 câu đúng'), findsNothing);
      expect(find.textContaining('67%'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await openProfile();
      for (final label in ['Ngữ pháp', 'Phân biệt âm IPA']) {
        await open(label);
        expect(result('Chưa có lượt nào'), findsOneWidget);
        expect(result('câu đúng'), findsNothing);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
      await open('Đọc 40 câu');
      expect(result('Chưa có lượt nào'), findsOneWidget);
      expect(result('0/40'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
