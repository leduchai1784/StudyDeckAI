import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/grammar/models/grammar_lesson_model.dart';
import 'package:studydeck_ai/services/grammar_nouns_path_metadata_service.dart';
import 'package:studydeck_ai/services/grammar_score_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const sectionId = 'grm-nouns_sub_1';
const attempt = '20000000-0000-4000-8000-000000000001';
final hash = 'a' * 64;
final unit = GrammarSubTopic(
  id: sectionId, title: 'Synthetic Nouns', orderIndex: 1,
  questions: [
    for (var i = 0; i < 49; i++)
      GrammarQuestion(
        id: 'q$i', questionText: 'Synthetic question $i',
        options: const ['A','B'], correctIndex: -1, explanation: '',
      ),
  ],
);

Map<String, dynamic> anchor() => {
  'section_id':sectionId,'release_sha':hash,'question_count':49,
  'checked_at':'2026-12-30T01:00:00.123456+00:00',
};
Map<String, dynamic> completion(String submitted) => {
  ...anchor(),'checked_at':'2026-12-30T01:05:00+00:00',
  'attempt_id':attempt, 'submitted_at':submitted, 'score':48,
};
GrammarPracticeScore receipt({int score = 48, String? fingerprint}) =>
    GrammarPracticeScore.fromOutcome(
      attemptId: attempt,
      expectedTotal: 49,
      // Simulated new local acknowledgement is not a server completion clock.
      receivedAt: DateTime.utc(2030),
      lessonId: 'grm_02_nouns',
      subtopicId: sectionId,
      contentFingerprint: fingerprint ?? grammarSectionFingerprint(unit),
      outcome: {
        'result_id':attempt,'score':score,'total_questions':49,
        'band_score':null,'score_origin':'server_exact_v1',
      },
    );

void main() {
  test('server anchor and immutable old replay vs newer completion', () {
    final first = GrammarNounsPathMetadata.parse(anchor(),sectionId:sectionId);
    expect(first.checkedAt,DateTime.utc(2026,12,30,1,0,0,123,456));
    expect(first.submittedAt,isNull);
    final old = GrammarNounsPathMetadata.parse(
        completion('2026-12-30T01:00:00.123455Z'),
        sectionId:sectionId,expectedAttemptId:attempt);
    final tie = GrammarNounsPathMetadata.parse(
        completion('2026-12-30T01:00:00.123456Z'),
        sectionId:sectionId,expectedAttemptId:attempt);
    final fresh = GrammarNounsPathMetadata.parse(
        completion('2026-12-30T01:00:00.123457Z'),
        sectionId:sectionId,expectedAttemptId:attempt);
    bool confirms(GrammarNounsPathMetadata data) => data.confirmsNewCompletion(
        section:unit,receipt:receipt(),anchoredRelease:first.releaseSha,
        anchorServerTime:first.checkedAt);
    expect(confirms(old),isFalse);
    expect(confirms(tie),isFalse);
    expect(confirms(fresh),isTrue);
  });

  test('strict projection denies counts, unknown/PII fields, invalid dates',
      () {
    for (final raw in [
      {...anchor(),'question_count':49.0},
      {...anchor(),'question_count':48},
      {...anchor(),'release_sha':'not-a-release'},
      {...anchor(),'section_id':'grm-nouns_sub_2'},
      {...anchor(),'owner_id':'synthetic'},
      {...anchor(),'checked_at':'2026-13-30T01:00:00Z'},
      {...anchor(),'checked_at':'2026-12-30T01:00:00'},
      {...anchor(),'checked_at':'2026-12-30T24:00:00Z'},
      {...anchor(),'checked_at':'2026-12-30T01:00:00+99:00'},
    ]) {
      expect(()=>GrammarNounsPathMetadata.parse(raw,sectionId:sectionId),
          throwsFormatException);
    }
  });

  test('attempt projection cannot expose answers, mismatched ID or time',
      () {
    final correct = completion('2026-12-30T01:01:00Z');
    for (final raw in [
      {...correct,'score':50},
      {...correct,'attempt_id':'different'},
      {...correct,'submitted_at':'2026-12-30T01:06:00Z'},
      {...correct,'answers':{}},
      {...correct,'owner_id':'synthetic'},
      {...correct}..remove('score'),
    ]) {
      expect(()=>GrammarNounsPathMetadata.parse(raw,
          sectionId:sectionId,expectedAttemptId:attempt),throwsFormatException);
    }
  });

  test('receipt fingerprint, total, score, release identity must match',
      () {
    final fresh = GrammarNounsPathMetadata.parse(
        completion('2026-12-30T01:01:00Z'),
        sectionId:sectionId,expectedAttemptId:attempt);
    bool confirms(GrammarPracticeScore score, String release) =>
        fresh.confirmsNewCompletion(section:unit,receipt:score,
            anchoredRelease:release,anchorServerTime:DateTime.utc(2026,12,30,1));
    expect(confirms(receipt(),hash),isTrue);
    expect(confirms(receipt(score:47),hash),isFalse);
    expect(confirms(receipt(fingerprint:'b'*64),hash),isFalse);
    expect(confirms(receipt(),'b'*64),isFalse);
  });

  test('read-only transport emits section + known attempt only', () async {
    final scope = UserScope.forTesting()..selectForTesting('synthetic-A');
    final requests = <http.Request>[];
    final client = SupabaseClient('https://synthetic.invalid','test-public',
        httpClient:MockClient((r) async {
          requests.add(r);
          final body = jsonDecode(r.body) as Map;
          return http.Response(jsonEncode(body['p_attempt_id'] == null ?
              anchor() : completion('2026-12-30T01:01:00Z')),
              200,request:r,headers:{'content-type':'application/json'});
        }));
    try {
      final service = GrammarNounsPathMetadataService(client,scope:scope);
      expect((await service.read(sectionId)).attemptId,isNull);
      expect((await service.read(sectionId,attemptId:attempt)).attemptId,attempt);
      expect(requests.map((r)=>r.url.pathSegments.last),
          everyElement('get_grammar_nouns_path_metadata'));
      expect(jsonDecode(requests[0].body),
          {'p_section':sectionId,'p_attempt_id':null});
      expect(jsonDecode(requests[1].body),
          {'p_section':sectionId,'p_attempt_id':attempt});
      await expectLater(service.read('unrecognized'),throwsFormatException);
      await expectLater(service.read(sectionId,attemptId:'bad'),throwsFormatException);
      expect(requests.length,2);
    } finally {
      scope.dispose();
      await client.dispose();
    }
  });

  test('late response rejected even if account signs back in to same owner',
      () async {
    final scope = UserScope.forTesting()..selectForTesting('synthetic-A');
    final started = Completer<void>();
    final pending = Completer<http.Response>();
    late http.Request sent;
    final client = SupabaseClient('https://synthetic.invalid','test-public',
        httpClient:MockClient((r) {
          sent=r;started.complete();return pending.future;
        }));
    try {
      final service = GrammarNounsPathMetadataService(client,scope:scope);
      final result = service.read(sectionId,attemptId:attempt);
      final assertion = expectLater(result,throwsA(isA<UserScopeException>()));
      await started.future;
      scope.selectForTesting(null);
      scope.selectForTesting('synthetic-A');
      pending.complete(http.Response(
          jsonEncode(completion('2026-12-30T01:01:00Z')),200,
          request:sent,headers:{'content-type':'application/json'}));
      await assertion;
    } finally {
      scope.dispose();
      await client.dispose();
    }
  });
}
