import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/speaking/models/speaking_model.dart';
import 'package:studydeck_ai/features/skills/speaking/services/speaking_typed_review_pilot.dart';

const question = SpeakingQuestion(
    id: 'fixture',
    part: SpeakingPart.part2,
    questionText: 'A useful place',
    cueCardPrompts: ['What it is', 'Why it matters'],
    ideaHints: [],
    usefulVocab: [],
    sampleAnswerBand8: 'Never send the sample.');
const answer = 'The library is a useful place because it is quiet and welcoming.';

Map<String, dynamic> valid(Map<String, dynamic> request) => {
      for (final key in ['version', 'requestId', 'promptId', 'part', 'digest', 'sourceDigest'])
        key: request[key],
      'modality': 'typed_text',
      'kind': 'formative_content',
      'criteria': [
        for (final criterion in SpeakingTypedCriterion.values)
          {
            'criterion': criterion.name,
            'score': 1,
            'excerpt': 'The library is a useful place',
            'feedback': 'Nhận xét giả lập cho hợp đồng.',
          }
      ],
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late UserScope scope;
  setUp(() => scope = UserScope.forTesting()..selectForTesting('A'));
  tearDown(() => scope.dispose());

  test('release is disabled and a guest cannot prepare', () {
    expect(SpeakingTypedReviewPilot.disabled(scope: scope).prepare(
        question: question, typedAnswer: answer), isNull);
    scope.selectForTesting(null);
    final fixture = SpeakingTypedReviewPilot.fixture((_) async {
      fail('unexpected transport');
    }, scope: scope);
    expect(fixture.prepare(question: question, typedAnswer: answer), isNull);
  });

  test('rejects insufficient typed evidence and does not infer audio text', () {
    final fixture = SpeakingTypedReviewPilot.fixture((_) async {
      fail('unexpected transport');
    }, scope: scope);
    for (final text in ['', 'Short answer.', '12345 ' * 10]) {
      expect(fixture.prepare(question: question, typedAnswer: text), isNull);
    }
  });

  test('requires consent on immutable actual typed text; no other data sent',
      () async {
    var calls = 0;
    final fixture = SpeakingTypedReviewPilot.fixture((request) async {
      calls++;
      expect(request.keys, unorderedEquals([
        'version', 'requestId', 'promptId', 'part', 'digest', 'sourceDigest',
        'typedAnswer', 'consent', 'consentVersion',
      ]));
      expect(request['typedAnswer'], answer);
      expect(request['promptId'], question.id);
      expect(request['part'], 'part2');
      expect(request['sourceDigest'],
          'a090e8fb9ed54918acb49f9eeff97b7211335ada8574084374832307dca82396');
      expect(request['consent'], isTrue);
      return (status: 200, body: {'output': valid(request)});
    }, scope: scope);
    final attempt = fixture.prepare(question: question, typedAnswer: answer)!;
    expect(attempt.consentText, answer);
    final decline = await fixture.review(attempt, consented: false);
    expect(decline.status, SpeakingTypedReviewStatus.declined);
    expect(decline.contentScore, isNull);
    expect(calls, 0);
    final result = await fixture.review(attempt, consented: true);
    expect(calls, 1);
    expect(result.status, SpeakingTypedReviewStatus.reviewed);
    expect(result.contentScore, 4);
    expect(result.criteria.length, 4);
    expect(() => result.criteria.clear(), throwsUnsupportedError);
    expect((await fixture.review(attempt, consented: true)).status,
        SpeakingTypedReviewStatus.unavailable);
    expect(fixture.prepare(question: question, typedAnswer: answer), isNull);
  });

  test('rejects wrong identity, acoustic modality, band or extra output', () async {
    for (final edit in [
      {'requestId': 'wrong'},
      {'promptId': 'wrong'},
      {'digest': 'wrong'},
      {'sourceDigest': 'wrong'},
      {'version': 'speaking-typed-content-v1'},
      {'part': 'part3'},
      {'modality': 'audio'},
      {'kind': 'ielts_band'},
      {'overall_band': 8},
    ]) {
      final fixture = SpeakingTypedReviewPilot.fixture((request) async =>
          (status: 200, body: {'output': {...valid(request), ...edit}}),
          scope: scope);
      final result = await fixture.review(
          fixture.prepare(question: question, typedAnswer: answer)!,
          consented: true);
      expect(result.status, SpeakingTypedReviewStatus.unassessed);
      expect(result.contentScore, isNull);
    }
  });

  test('missing/duplicate/out-of-range/noncanonical/hallucinated evidence fails',
      () async {
    final changes = <void Function(List)>[
      (rows) => rows.removeLast(),
      (rows) => rows[0]['criterion'] = rows[1]['criterion'],
      (rows) => rows[0]['score'] = 2.5,
      (rows) => rows[0]['score'] = 9,
      (rows) => rows[0]['excerpt'] = 'fabricated quote',
      (rows) => rows[0]['excerpt'] = ' The library is a useful place',
      (rows) => rows[0]['feedback'] = '',
    ];
    for (final edit in changes) {
      final fixture = SpeakingTypedReviewPilot.fixture((request) async {
        final output = valid(request);
        edit(output['criteria'] as List);
        return (status: 200, body: {'output': output});
      }, scope: scope);
      final result = await fixture.review(
          fixture.prepare(question: question, typedAnswer: answer)!,
          consented: true);
      expect(result.status, SpeakingTypedReviewStatus.unassessed);
      expect(result.contentScore, isNull);
    }
  });

  test('late response is discarded after A to B to A; parallel/replay rejected',
      () async {
    final pending = Completer<({int status, Object? body})>();
    late Map<String, dynamic> request;
    var calls = 0;
    final fixture = SpeakingTypedReviewPilot.fixture((input) {
      calls++;
      request = input;
      return pending.future;
    }, scope: scope);
    final attempt = fixture.prepare(question: question, typedAnswer: answer)!;
    final first = fixture.review(attempt, consented: true);
    expect((await fixture.review(attempt, consented: true)).status,
        SpeakingTypedReviewStatus.unavailable);
    scope.selectForTesting('B');
    scope.selectForTesting('A');
    pending.complete((status: 200, body: {'output': valid(request)}));
    expect((await first).status, SpeakingTypedReviewStatus.unavailable);
    expect(calls, 1);
    expect(fixture.available, isFalse);
  });

  test('quota denial consumes digest and foreign attempt cannot dispatch',
      () async {
    var calls = 0;
    final fixture = SpeakingTypedReviewPilot.fixture((_) async {
      calls++;
      return (status: 429, body: {});
    }, scope: scope);
    final other = SpeakingTypedReviewPilot.fixture((_) async {
      fail('foreign attempt should not be dispatched');
    }, scope: scope);
    final attempt = fixture.prepare(question: question, typedAnswer: answer)!;
    expect((await other.review(attempt, consented: true)).status,
        SpeakingTypedReviewStatus.unavailable);
    expect((await fixture.review(attempt, consented: true)).status,
        SpeakingTypedReviewStatus.quota);
    expect((await fixture.review(attempt, consented: true)).status,
        SpeakingTypedReviewStatus.unavailable);
    expect(calls, 1);
  });

  test('immutable source binding changes with question or ordered cue and not hints',
      () async {
    final cue = <String>['Why?', 'How do you feel?'];
    final fixture = SpeakingTypedReviewPilot.fixture((request) async {
      expect(request['sourceDigest'],
          '091f3e04b7e9b7324d710259d1af08734a84825242ff2c21a4b1120dec314018');
      expect(request.containsKey('questionText'), isFalse);
      expect(request.containsKey('cueCardPrompts'), isFalse);
      return (status: 200, body: {'output': valid(request)});
    }, scope: scope);
    SpeakingQuestion source(String text, List<String> cue,
            {List<String> hints = const []}) =>
        SpeakingQuestion(
            id: 'fixture', part: SpeakingPart.part2, questionText: text,
            cueCardPrompts: cue, ideaHints: hints, usefulVocab: const [],
            sampleAnswerBand8: 'Not part of the binding.');
    final attempt = fixture.prepare(
        question: source('A “café” / place', cue), typedAnswer: answer)!;
    expect(attempt.sourceDigest,
        '091f3e04b7e9b7324d710259d1af08734a84825242ff2c21a4b1120dec314018');
    expect(fixture.prepare(
        question: source('A “café” / place', cue, hints: ['Different hint']),
        typedAnswer: answer)!.sourceDigest, attempt.sourceDigest);
    expect(fixture.prepare(question: source('A different question', cue),
        typedAnswer: answer)!.sourceDigest, isNot(attempt.sourceDigest));
    // Changing the order must change the binding, and mutation of the
    // caller's list must not mutate the previously prepared attempt.
    expect(fixture.prepare(
        question: source('A “café” / place', cue.reversed.toList()),
        typedAnswer: answer)!.sourceDigest, isNot(attempt.sourceDigest));
    cue[0] = 'Edited cue';
    expect((await fixture.review(attempt, consented: true)).status,
        SpeakingTypedReviewStatus.reviewed);
    expect(fixture.prepare(question: source('A “café” / place', cue),
        typedAnswer: answer), isNull);
  });

  test('empty cue card or noncanonical source cannot create a typed attempt', () {
    final fixture = SpeakingTypedReviewPilot.fixture((_) async {
      fail('unexpected transport');
    }, scope: scope);
    for (final cue in <List<String>>[[], [''], [' Leading whitespace']]) {
      expect(fixture.prepare(
          question: SpeakingQuestion(
              id: question.id, part: SpeakingPart.part2,
              questionText: question.questionText, cueCardPrompts: cue,
              ideaHints: const [], usefulVocab: const [], sampleAnswerBand8: ''),
          typedAnswer: answer), isNull);
    }
  });

}
