import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/grammar/models/grammar_lesson_model.dart';
import 'package:studydeck_ai/services/grammar_remaining_assessment_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const lesson = 'grm_01_word_forms';
const unitId = 'grm-word-forms_sub_1';
const attempt = '10000000-0000-0000-0000-000000000001';
const key = '10000000-0000-4000-8000-000000000002';
final unit = GrammarSubTopic(
  id: unitId,
  title: 'Synthetic word forms',
  orderIndex: 1,
  questions: [
    for (int i = 0; i < 50; i++)
      GrammarQuestion(
        id: 'q$i', questionText: 'Synthetic question $i',
        options: const ['A', 'B'], correctIndex: -1, explanation: '',
      ),
  ],
);
final choices = {for (final q in unit.questions) q.id: '0'};
Map<String, dynamic> projection() => {
  'id': unitId,
  'title': unit.title,
  'orderIndex': 1,
  'questions': [
    for (final q in unit.questions)
      {'id': q.id, 'questionText': q.questionText, 'options': q.options},
  ],
};
Map<String, dynamic> result() => {
  'result_id': attempt, 'score': 0, 'total_questions': 50,
  'band_score': null, 'score_origin': 'server_exact_v1',
};
Map<String, dynamic> review() => {
  'attempt_id': attempt, 'submitted_answers': choices, 'transcripts': {},
  'questions': {
    for (final q in unit.questions)
      q.id: {'answer': '1', 'explanation': 'Synthetic explanation'},
  },
};

void main() {
  late UserScope scope;
  late SupabaseClient client;
  late GrammarRemainingAssessmentService service;
  late List<http.Request> requests;
  late Object Function(String) response;
  setUp(() {
    scope = UserScope.forTesting()..selectForTesting('A');
    requests = [];
    response = (rpc) => switch (rpc) {
      'get_grammar_remaining_section' => projection(),
      'begin_grammar_remaining_attempt' => {'attempt_id': attempt, 'total_questions': 50},
      'submit_grammar_remaining_answers' => result(),
      'get_grammar_remaining_review' => review(),
      _ => throw StateError('Unexpected RPC'),
    };
    client = SupabaseClient('https://synthetic.invalid', 'test-public',
        httpClient: MockClient((request) async {
      requests.add(request);
      return http.Response(jsonEncode(response(request.url.pathSegments.last)),
          200, request: request, headers: {'content-type': 'application/json'});
    }));
    service = GrammarRemainingAssessmentService(client, scope: scope);
  });
  tearDown(() async { scope.dispose(); await client.dispose(); });

  test('public client allowlist matches pinned 30/162 source and excludes Nouns', () {
    final bytes = File('assets/data/grammar_lessons.json').readAsBytesSync();
    expect(sha256.convert(bytes).toString(),
        '5d30e555af7044bf4bab32ccdf08f19cfe2eda762961081a28bc119003aa7821');
    final lessons = (jsonDecode(utf8.decode(bytes)) as List).cast<Map>()
        .where((l) => l['id'] != 'grm_02_nouns');
    final expected = <String, Map<String, int>>{
      for (final l in lessons)
        l['id'] as String: {
          for (final s in (l['subtopics'] as List).cast<Map>())
            s['id'] as String: (s['questions'] as List).length,
        },
    };
    final manifest = jsonDecode(File('tool/grammar_scoring_drafts/remaining_grammar_manifest.json').readAsStringSync()) as Map;
    expect(manifest['source_sha256'], sha256.convert(bytes).toString());
    final manifestCounts = <String, Map<String, int>>{
      for (final l in (manifest['lessons'] as List).cast<Map>())
        l['external_id'] as String: {
          for (final section in (l['sections'] as List).cast<Map>())
            section['section_id'] as String: section['question_count'] as int,
        },
    };
    expect(GrammarRemainingAssessmentService.sectionCounts, expected);
    expect(manifestCounts, expected);
    expect(expected.length, 30);
    expect(expected.values.fold<int>(0, (n, x) => n + x.length), 162);
    expect(expected.values.expand((x) => x.values).fold<int>(0, (n, x) => n + x), 6906);
    expect(GrammarRemainingAssessmentService.supportsLesson('grm_02_nouns'), isFalse);
    expect(GrammarRemainingAssessmentService.supports('b11_prepositions', unitId), isFalse);
  });

  test('exact release requires matching key-free content, then answers-only immutable RPCs', () async {
    await service.checkSection(lesson, unit);
    final id = await service.begin(lesson, unit, key);
    expect(await service.submit(lesson, unit, id, choices), result());
    expect(await service.review(lesson, unit, id, choices), review());
    expect(requests.map((r) => r.url.pathSegments.last), [
      'get_grammar_remaining_section', 'begin_grammar_remaining_attempt',
      'submit_grammar_remaining_answers', 'get_grammar_remaining_review',
    ]);
    expect(jsonDecode(requests[0].body), {'p_external': lesson, 'p_section': unitId});
    expect(jsonDecode(requests[1].body), {
      'p_external': lesson, 'p_section': unitId, 'p_submission_key': key,
    });
    expect(jsonDecode(requests[2].body), {
      'p_attempt_id': attempt, 'p_answers': choices,
    });
    expect(jsonDecode(requests[3].body), {'p_attempt_id': attempt});
  });

  test('wrong resource, truncated content, leak and reordered question denied', () async {
    await expectLater(service.checkSection('another-lesson', unit), throwsFormatException);
    final wrongCount = GrammarSubTopic(
      id: unit.id, title: unit.title, orderIndex: unit.orderIndex,
      questions: unit.questions.take(3).toList(),
    );
    await expectLater(service.checkSection(lesson, wrongCount), throwsFormatException);
    expect(requests, isEmpty, reason: 'wrong local identity/count rejects before HTTP');
    for (final mode in ['leak', 'changed', 'short']) {
      response = (_) {
        final data = projection();
        final questions = data['questions'] as List;
        if (mode == 'leak') {
          (questions.first as Map)['correctIndex'] = 0;
        } else if (mode == 'short') {
          questions.removeLast();
        } else {
          (questions.first as Map)['options'] = ['B', 'A'];
        }
        return data;
      };
      await expectLater(service.checkSection(lesson, unit), throwsFormatException);
    }
  });

  test('partial answers, mismatched attempts/results/reviews produce no grade', () async {
    await expectLater(service.submit(lesson, unit, attempt, {'q0': '0'}),
        throwsFormatException);
    expect(requests, isEmpty);
    response = (_) => {'attempt_id': attempt, 'total_questions': 49};
    await expectLater(service.begin(lesson, unit, key), throwsFormatException);
    response = (_) => {...result(), 'result_id': 'other'};
    await expectLater(service.submit(lesson, unit, attempt, choices),
        throwsFormatException);
    response = (_) => {...review(), 'submitted_answers': <String,String>{}};
    await expectLater(service.review(lesson, unit, attempt, choices),
        throwsFormatException);
  });

  test('late exact section response cannot cross accounts', () async {
    final started = Completer<void>();
    final pending = Completer<http.Response>();
    late http.Request sent;
    final other = SupabaseClient('https://synthetic.invalid', 'test-public',
        httpClient: MockClient((r) { sent = r; started.complete(); return pending.future; }));
    try {
      final transport = GrammarRemainingAssessmentService(other, scope: scope);
      final request = transport.checkSection(lesson, unit);
      final assertion = expectLater(request, throwsA(isA<UserScopeException>()));
      await started.future;
      scope.selectForTesting('B');
      pending.complete(http.Response(jsonEncode(projection()), 200,
          request: sent, headers: {'content-type': 'application/json'}));
      await assertion;
    } finally {
      await other.dispose();
    }
  });
}
