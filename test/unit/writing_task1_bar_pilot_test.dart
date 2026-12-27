import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/ai_tutor/services/writing_task1_bar_pilot.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_original_task1.dart';

const excerpt = 'May recorded 390 visits, 150 more than January.';
final essay = List.filled(25, excerpt).join(' ');
WritingTask1BarSnapshot chart({int may = 390}) => WritingTask1BarSnapshot(
      promptId: WritingTask1BarPilot.promptId,
      promptText: 'The bar chart shows the number of visits to a fictional community '
          'centre from January to June. Summarise the information by selecting '
          'and reporting the main features, and make comparisons where relevant.',
      title: 'Monthly visits to a fictional community centre',
      unit: 'visits',
      maximum: 500,
      points: [
        const WritingTask1ChartPoint('Jan', 240),
        const WritingTask1ChartPoint('Feb', 270),
        const WritingTask1ChartPoint('Mar', 210),
        const WritingTask1ChartPoint('Apr', 320),
        WritingTask1ChartPoint('May', may),
        const WritingTask1ChartPoint('Jun', 360),
      ],
    );

Map<String, dynamic> valid(Map<String, dynamic> request) => {
      for (final key in ['version', 'requestId', 'promptId', 'chartDigest', 'essayDigest'])
        key: request[key],
      'kind': 'practice_estimate',
      'taskType': 'task1_bar',
      'criteria': [
        for (final kind in WritingTask1Criterion.values)
          {
            'criterion': kind.wireName,
            'score': 6.5,
            'excerpt': excerpt,
            'feedback': 'Nhận xét giả lập cho hợp đồng.',
          },
      ],
      'chartClaims': [
        {'kind': 'value', 'left': 'May', 'right': null,
          'chartDerived': 390, 'excerpt': excerpt},
        {'kind': 'difference', 'left': 'May', 'right': 'Jan',
          'chartDerived': 150, 'excerpt': excerpt},
      ],
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late UserScope scope;
  setUp(() => scope = UserScope.forTesting()..selectForTesting('A'));
  tearDown(() => scope.dispose());

  test('chart digest equals the exact displayed original; any changed value fails', () {
    final actual = WritingTask1BarSnapshot.fromOriginalPrompt(originalWritingTask1);
    expect(actual, isNotNull);
    expect(actual!.digest, WritingTask1BarPilot.originalChartDigest);
    expect(WritingTask1BarSnapshot.fromOriginalPrompt(originalWritingTask1Table), isNull);
    expect(WritingTask1BarSnapshot.fromOriginalPrompt(originalWritingTask1Line), isNull);
    expect(chart().digest, actual.digest);
    expect(chart(may: 391).digest, isNot(chart().digest));
    final fixture = WritingTask1BarPilot.fixture((_) async {
      fail('unexpected transport');
    }, scope: scope);
    expect(fixture.prepare(chart(may: 391), essay), isNull);
    expect(fixture.prepare(chart(), 'Too short.'), isNull);
    expect(WritingTask1BarPilot.disabled(scope: scope).prepare(chart(), essay),
        isNull);
  });

  test('explicit frozen consent; request contains neither chart contents nor images nor IDs of learner', () async {
    var calls = 0;
    final fixture = WritingTask1BarPilot.fixture((request) async {
      calls++;
      expect(request.keys, unorderedEquals([
        'version', 'requestId', 'promptId', 'chartDigest', 'essayDigest',
        'essay', 'consent', 'consentVersion',
      ]));
      expect(request['chartDigest'], chart().digest);
      expect(request['essay'], essay);
      return (status: 200, body: {'output': valid(request)});
    }, scope: scope);
    final attempt = fixture.prepare(chart(), essay)!;
    expect(attempt.consentText, essay);
    expect((await fixture.review(attempt, consented: false)).practiceEstimate, isNull);
    expect(calls, 0);
    final result = await fixture.review(attempt, consented: true);
    expect(result.status, WritingTask1PilotStatus.reviewed);
    expect(result.practiceEstimate, 6.5);
    expect(result.chartClaims.length, 2);
    expect(result.chartClaims.last.chartDerived, 150);
    expect(() => result.chartClaims.clear(), throwsUnsupportedError);
    expect(calls, 1);
    expect((await fixture.review(attempt, consented: true)).practiceEstimate, isNull);
  });

  test('reject wrong chart, binding, score or official band', () async {
    for (final change in [
      {'chartDigest': 'other'},
      {'essayDigest': 'other'},
      {'kind': 'official_band'},
      {'overallBand': 8},
      {'taskType': 'task2'},
    ]) {
      final fixture = WritingTask1BarPilot.fixture((request) async =>
          (status: 200, body: {'output': {...valid(request), ...change}}),
          scope: scope);
      final result = await fixture.review(fixture.prepare(chart(), essay)!,
          consented: true);
      expect(result.status, WritingTask1PilotStatus.unassessed);
      expect(result.practiceEstimate, isNull);
    }
  });

  test('wrong factual values, extrema, difference sign, duplicate or missing chart claim fail', () async {
    final edits = <void Function(List)>[
      (rows) => rows[0]['chartDerived'] = 391,
      (rows) => rows[0]['kind'] = 'lowest',
      (rows) => rows[1]['chartDerived'] = -150,
      (rows) => rows[0]['excerpt'] = 'Invented excerpt.',
      (rows) => rows.add(rows[0]),
      (rows) => rows.clear(),
    ];
    for (final edit in edits) {
      final fixture = WritingTask1BarPilot.fixture((request) async {
        final data = valid(request);
        edit(data['chartClaims'] as List);
        return (status: 200, body: {'output': data});
      }, scope: scope);
      final result = await fixture.review(fixture.prepare(chart(), essay)!,
          consented: true);
      expect(result.practiceEstimate, isNull);
      expect(result.chartClaims, isEmpty);
    }
  });

  test('missing criterion or non-half-step score fails closed', () async {
    for (final score in [6.25, 0, 10, double.nan]) {
      final fixture = WritingTask1BarPilot.fixture((request) async {
        final data = valid(request);
        data['criteria'][0]['score'] = score;
        return (status: 200, body: {'output': data});
      }, scope: scope);
      expect((await fixture.review(fixture.prepare(chart(), essay)!,
          consented: true)).practiceEstimate, isNull);
    }
  });

  test('A-B-A invalidates late response; repeated attempt not submitted again', () async {
    final pending = Completer<({int status, Object? body})>();
    late Map<String, dynamic> request;
    var calls = 0;
    final fixture = WritingTask1BarPilot.fixture((input) {
      calls++;
      request = input;
      return pending.future;
    }, scope: scope);
    final attempt = fixture.prepare(chart(), essay)!;
    final first = fixture.review(attempt, consented: true);
    expect((await fixture.review(attempt, consented: true)).practiceEstimate, isNull);
    scope.selectForTesting('B');
    scope.selectForTesting('A');
    pending.complete((status: 200, body: {'output': valid(request)}));
    expect((await first).status, WritingTask1PilotStatus.unavailable);
    expect(calls, 1);
  });
}
