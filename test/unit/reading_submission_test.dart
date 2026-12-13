import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/services/reading_service.dart';

void main() {
  const fixture = {
    'result_id': 'synthetic-result',
    'score': 1,
    'total_questions': 1,
    'band_score': null,
    'score_origin': 'server_exact_v1',
  };

  test('Submission transport sends answers only; scoring is server output',
      () async {
    final bodies = <Map<String, dynamic>>[];
    final client = SupabaseClient('https://example.invalid', 'public-test',
        httpClient: MockClient((request) async {
      bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
      return http.Response(
          jsonEncode(request.url.path.endsWith('begin_reading_attempt')
              ? 'synthetic-attempt'
              : fixture),
          200,
          request: request,
          headers: {'content-type': 'application/json'});
    }));
    final scope = UserScope.forTesting()..selectForTesting('A');
    final service = ReadingService(client, scope: scope);
    expect(await service.beginAttempt('synthetic-review', 'submission-key'),
        'synthetic-attempt');
    expect(await service.submitAnswers('synthetic-attempt', {'rq1': 'TRUE'}),
        fixture);
    expect(bodies[0].keys.toSet(), {'p_test_id', 'p_submission_key'});
    expect(bodies[1], {
      'p_attempt_id': 'synthetic-attempt',
      'p_answers': {'rq1': 'TRUE'}
    });
    scope.dispose();
    await client.dispose();
  });

  test('Late response after account switch cannot enter another owner cache',
      () async {
    final reply = Completer<http.Response>();
    final requested = Completer<void>();
    http.Request? originalRequest;
    final client = SupabaseClient('https://example.invalid', 'public-test',
        httpClient: MockClient((request) {
      originalRequest = request;
      requested.complete();
      return reply.future;
    }));
    final scope = UserScope.forTesting()..selectForTesting('A');
    final pending =
        ReadingService(client, scope: scope).submitAnswers('attempt', {});
    final assertion = expectLater(pending, throwsA(isA<UserScopeException>()));
    await requested.future;
    scope.selectForTesting('B');
    reply.complete(http.Response(jsonEncode(fixture), 200,
        request: originalRequest,
        headers: {'content-type': 'application/json'}));
    await assertion;
    scope.dispose();
    await client.dispose();
  });

  test('Scorer material in result response is rejected', () async {
    final client = SupabaseClient('https://example.invalid', 'public-test',
        httpClient: MockClient((request) async => http.Response(
            jsonEncode({...fixture, 'correct_answer': 'forbidden fixture'}),
            200,
            request: request,
            headers: {'content-type': 'application/json'})));
    final scope = UserScope.forTesting()..selectForTesting('A');
    await expectLater(
        ReadingService(client, scope: scope).submitAnswers('attempt', {}),
        throwsFormatException);
    scope.dispose();
    await client.dispose();
  });
}
