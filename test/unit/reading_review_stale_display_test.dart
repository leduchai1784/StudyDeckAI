import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/reading/models/cloud_reading_models.dart';
import 'package:studydeck_ai/services/assessment_service.dart';
import 'package:studydeck_ai/services/practice_review_deadline.dart';
import 'package:studydeck_ai/services/reading_catalog_service.dart';
import 'package:studydeck_ai/services/reading_full_score_repository.dart';
import 'package:studydeck_ai/services/reading_review_recommendation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _test = ReadingCatalogItem(
  id: ReadingFullPracticeScore.testId,
  title: 'Synthetic Reading fixture',
  book: 15,
  number: 4,
  questionCount: 40,
);

String _questionId(int n) => '${_test.id}_q$n';
String _questionType(int n) => n == 1 ? 'tfng' : 'fill-blank';

final _passages = [
  for (var part = 1; part <= 3; part++)
    ReadingCatalogPassage(
      id: 'section-$part',
      title: 'Public fixture passage $part',
      part: part,
      html: '<p>Fixture passage $part.</p>',
      questions: [
        for (var n = (part - 1) * 13 + 1;
            n <= (part == 3 ? 40 : part * 13);
            n++)
          {
            'id': _questionId(n),
            'question_number': n,
            'question_type': _questionType(n),
            'question_text': 'Fixture prompt $n',
            'group_html': '<p>Fixture instructions</p>',
          },
      ],
    ),
];

class _Catalog extends ReadingCatalogService {
  @override
  Future<List<ReadingCatalogItem>> listTests({int offset = 0}) async => [_test];

  @override
  Future<List<ReadingCatalogPassage>> loadTest(ReadingCatalogItem test) async {
    expect(test.id, _test.id);
    return _passages;
  }
}

ReadingFullPracticeScore _receipt(
  String attempt,
  DateTime receivedAt, {
  required int correct,
  required int answered,
}) =>
    ReadingFullPracticeScore.fromOutcome(
      examId: _test.id,
      attemptId: attempt,
      answeredCount: answered,
      receivedAt: receivedAt,
      outcome: {
        'result_id': attempt,
        'score': correct,
        'total_questions': 40,
        'band_score': null,
        'score_origin': 'server_exact_v1',
      },
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final (name, newerScore) in [
    ('unchanged receipt still displays an eligible Reading review', null),
    ('newer clean receipt suppresses the older Reading review', 40),
    ('newer missed receipt suppresses the older Reading review', 36),
  ]) {
    test(name, () async {
      SharedPreferences.setMockInitialValues({});
      final scope = UserScope.forTesting()..selectForTesting('fixture-reader');
      addTearDown(scope.dispose);
      final lease = scope.capture();
      final now = DateTime.utc(2026, 12, 30);
      final repository = ReadingFullScoreRepository(scope: scope);
      final prior = _receipt(
        '00000000-0000-4000-8000-000000000001',
        now.subtract(const Duration(minutes: 2)),
        correct: 3,
        answered: 5,
      );
      await repository.record(prior);

      final started = Completer<void>();
      final releaseCapability = Completer<void>();
      final calls = <String>[];
      final client = SupabaseClient(
        'https://reading-review.invalid',
        'fixture-public-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          final method = request.url.pathSegments.last;
          calls.add(method);
          expect(method, 'get_reading_full_exam');
          expect(jsonDecode(request.body), {'p_test_id': _test.id});
          started.complete();
          await releaseCapability.future;
          return http.Response(
            jsonEncode({
              'resource_id': _test.id,
              'kind': 'reading',
              'sections': [
                for (final part in _passages)
                  {'id': part.id, 'title': part.title, 'body': part.html},
              ],
              'questions': [
                for (var n = 1; n <= 40; n++)
                  {
                    'id': _questionId(n),
                    'number': n,
                    'prompt': 'Fixture prompt $n',
                    'type': _questionType(n),
                    'options': null,
                  },
              ],
            }),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(client.dispose);
      final resolver = ReadingReviewRecommendation(
        scope: scope,
        now: () => now,
        catalog: _Catalog(),
        assessment: AssessmentService(client, scope: scope),
      );
      final deadline = PracticeReviewDeadline(const Duration(seconds: 15));
      final initial = await resolver.readCandidate(deadline, now);
      expect(initial?.attemptId, prior.attemptId);
      final pending = resolver.resolve(initial!, deadline);
      late List<Map<String, Object>> expectedReceipts;
      try {
        await started.future.timeout(const Duration(seconds: 5));
        if (newerScore != null) {
          await repository.record(_receipt(
            '00000000-0000-4000-8000-000000000002',
            now.subtract(const Duration(minutes: 1)),
            correct: newerScore,
            answered: 40,
          ));
        }
        final current = await repository.readReceipts();
        expect(current.map((row) => row.correct),
            newerScore == null ? [3] : [newerScore, 3]);
        expect(lease.isCurrent, isTrue);
        expectedReceipts = current.map((row) => row.toJson()).toList();
      } finally {
        releaseCapability.complete();
      }

      final suggestion = await pending;
      expect(calls, ['get_reading_full_exam']);
      expect((await repository.readReceipts()).map((row) => row.toJson()),
          expectedReceipts);
      if (newerScore == null) {
        expect(suggestion?.lesson.id, _test.id);
        expect(suggestion?.lesson.route, '/reading?test=cam-15-4');
        expect(suggestion?.reason, contains('3/40'));
      } else {
        expect(suggestion, isNull,
            reason: 'A newer $newerScore/40 receipt has already been saved. '
                'Returned: ${suggestion?.reason}');
      }
    });
  }
}
