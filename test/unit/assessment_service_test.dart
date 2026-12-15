// Synthetic transport fixtures only; these do not establish Cloud acceptance.
import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/grammar/models/grammar_lesson_model.dart';
import 'package:studydeck_ai/services/assessment_service.dart';

const outcome = {
  'result_id': 'synthetic-result',
  'score': 1,
  'total_questions': 2,
  'band_score': null,
  'score_origin': 'server_exact_v1',
};
void main() {
  test('public grammar has no fabricated correct answer or explanation', () {
    final question = GrammarQuestion.fromJson({
      'id': 'synthetic-q',
      'questionText': 'Synthetic question',
      'options': ['A', 'B'],
    });
    expect(question.hasAnswerKey, isFalse);
    expect(question.explanation, isEmpty);
  });

  test('attempt submit and review send only resource identity and answers',
      () async {
    final requests = <http.Request>[];
    final client = SupabaseClient('https://synthetic.invalid', 'public-test',
        httpClient: MockClient((request) async {
      requests.add(request);
      final response = request.url.path.endsWith('begin_assessment_attempt')
          ? 'synthetic-attempt'
          : request.url.path.endsWith('get_assessment_review')
              ? {
                  'attempt_id': 'synthetic-attempt',
                  'questions': {
                    'q': {'answer': '0'}
                  },
                  'transcripts': {},
                  'submitted_answers': {'q': '0'}
                }
              : outcome;
      return http.Response(jsonEncode(response), 200,
          request: request, headers: {'content-type': 'application/json'});
    }));
    final scope = UserScope.forTesting()..selectForTesting('A');
    final service = AssessmentService(client, scope: scope);
    final key = AssessmentService.submissionKey();
    expect(
        RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')
            .hasMatch(key),
        isTrue);
    final id = await service.beginAttempt('grammar', 'lesson', key,
        unitId: 'subtopic');
    expect(await service.submitAnswers(id, {'q': '0'}), outcome);
    expect((await service.getReview(id))['attempt_id'], id);
    expect(jsonDecode(requests[0].body), {
      'p_kind': 'grammar',
      'p_resource_id': 'lesson',
      'p_submission_key': key,
      'p_unit_id': 'subtopic'
    });
    expect(jsonDecode(requests[1].body), {
      'p_attempt_id': id,
      'p_answers': {'q': '0'}
    });
    expect(jsonDecode(requests[2].body), {'p_attempt_id': id});
    expect(
        requests.every(
            (r) => !r.body.contains('user_id') && !r.body.contains('score')),
        isTrue);
    scope.dispose();
    await client.dispose();
  });

  for (final mode in ['submit', 'review']) {
    test('late $mode response after account change is rejected', () async {
      final started = Completer<void>();
      final response = Completer<http.Response>();
      late http.Request sent;
      final client = SupabaseClient('https://synthetic.invalid', 'public-test',
          httpClient: MockClient((request) {
        sent = request;
        started.complete();
        return response.future;
      }));
      final scope = UserScope.forTesting()..selectForTesting('A');
      final service = AssessmentService(client, scope: scope);
      final pending = mode == 'submit'
          ? service.submitAnswers('attempt', {})
          : service.getReview('attempt');
      final assertion =
          expectLater(pending, throwsA(isA<UserScopeException>()));
      await started.future;
      scope.selectForTesting('B');
      response.complete(http.Response(jsonEncode(outcome), 200,
          request: sent, headers: {'content-type': 'application/json'}));
      await assertion;
      scope.dispose();
      await client.dispose();
    });
  }

  for (final invalid in [
    {...outcome, 'score': 3},
    {...outcome, 'band_score': 8.0},
    {...outcome, 'correct_answer': 'private'},
    {...outcome, 'score': double.nan},
    {...outcome, 'total_questions': 0},
    {...outcome, 'score_origin': 'client'},
  ]) {
    test(
        'invalid result rejected: ${invalid.keys.join(',')} ${invalid['score_origin']} ${invalid['score']}',
        () {
      expect(() => AssessmentService.validateOutcome(invalid),
          throwsFormatException);
    });
  }
}
