import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_error.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_gateway.dart';
import 'package:studydeck_ai/features/ai_tutor/services/writing_rubric_adapter.dart';
import 'package:studydeck_ai/features/skills/writing/models/writing_model.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_mock_data.dart';

const prompt = WritingPrompt(
    id: 'task2-fixture',
    taskType: WritingTaskType.task2,
    category: WritingCategory.opinion,
    categoryLabel: 'Opinion',
    title: 'Public transport',
    promptText: 'Should cities invest in public transport?',
    sampleEssayBand8: 'Reference must never be sent to the rubric transport.');
const task1 = WritingPrompt(
    id: 'task1-fixture',
    taskType: WritingTaskType.task1,
    category: WritingCategory.barChart,
    categoryLabel: 'Chart',
    title: 'Chart',
    promptText: 'Describe the missing chart.',
    minWords: 150,
    sampleEssayBand8: '');
const excerpt = 'Public transport reduces traffic.';
final essay = List.filled(70, excerpt).join(' ');

Map<String, dynamic> valid(Map<String, dynamic> request) => {
      'request_id': request['request_id'],
      'prompt_id': request['prompt_id'],
      'rubric_version': request['rubric_version'],
      'task_type': 'task2',
      'assessment_kind': 'practice_estimate',
      'criteria': [
        for (final (id, score) in [
          ('grammar', 6.0),
          ('task_response', 6.0),
          ('lexical', 7.0),
          ('coherence', 6.5),
        ])
          {
            'id': id,
            'score': score,
            'evidence': excerpt,
            'feedback': 'Nhận xét giả lập theo đoạn nguồn.',
          },
      ],
      'line_corrections': <Map<String, dynamic>>[
        {
          'original_sentence': excerpt,
          'corrected_sentence': 'Public transport can reduce traffic.',
          'explanation': 'Cân nhắc diễn đạt mức độ.',
        }
      ],
      'general_feedback': 'Nhận xét giả lập để kiểm tra hợp đồng dữ liệu.',
    };

AiGatewayReply ok(Map<String, dynamic> data) =>
    AiGatewayReply(200, {'output': data});

Matcher error(AiErrorCode code) =>
    throwsA(isA<AiException>().having((e) => e.code, 'code', code));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late UserScope scope;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    scope = UserScope.forTesting()..selectForTesting('A');
  });
  tearDown(() => scope.dispose());

  WritingRubricAdapter adapter(AiTransport transport,
          {Duration timeout = const Duration(seconds: 30)}) =>
      WritingRubricAdapter.forTesting(
          scope: scope,
          gateway: AiGateway.forTesting(
              transport: transport,
              userId: () => scope.owner,
              timeout: timeout));

  test('default is disabled; no chat fallback or evaluation', () async {
    final disabled = WritingRubricAdapter(scope: scope);
    expect(disabled.isAvailable, isFalse);
    await expectLater(disabled.evaluate(prompt: prompt, essay: essay),
        error(AiErrorCode.serviceUnavailable));
  });

  test('a compile flag alone cannot enable the pilot on a test origin', () async {
    expect(tutorRagProductionHost(Uri.base), isFalse);
    expect(AiGateway.writingPilotEnabled, isFalse);
    final pilot = WritingRubricAdapter.pilot(scope: scope);
    expect(pilot.isAvailable, isFalse);
    await expectLater(pilot.evaluate(prompt: prompt, essay: essay),
        error(AiErrorCode.serviceUnavailable));
  });

  test('only the exact verified Task2 QA prompt can request capability', () async {
    final pinned = WritingMockData.prompts.singleWhere(
        (source) => source.id == AiGateway.writingQaPromptId);
    expect(pinned.minWords, 250);
    expect(pinned.imageUrl, isNull);
    expect(AiGateway.isPinnedWritingRubricPrompt(pinned.id, pinned.promptText),
        isTrue);
    expect(AiGateway.isPinnedWritingRubricPrompt('task2_116', pinned.promptText),
        isFalse);
    expect(AiGateway.isPinnedWritingRubricPrompt(pinned.id, '${pinned.promptText} '),
        isFalse);
    expect(await AiGateway.mayUseWritingRubric(
        promptId: pinned.id, promptText: pinned.promptText), isFalse);
  });

  test('uses only Task 2 rubric input, validates evidence and derives average',
      () async {
    final storage = UserScopedStorage(scope: scope);
    await storage.run(() async {
      await (await storage.open()).setString('draft-fixture', essay);
    });
    final prefs = await SharedPreferences.getInstance();
    final before = prefs.getString(storage.namespace!);
    final service = adapter((operation, input) async {
      expect(operation, WritingRubricAdapter.operation);
      expect(input.keys, unorderedEquals([
        'request_id', 'rubric_version', 'prompt_id', 'task_type',
        'prompt_text', 'essay_text', 'word_count'
      ]));
      expect(input['prompt_text'], prompt.promptText);
      expect(input['essay_text'], essay);
      expect(input['word_count'], 280);
      expect(input['rubric_version'], WritingRubricAdapter.rubricVersion);
      return ok(valid(input));
    });
    final result = await service.evaluate(prompt: prompt, essay: essay);
    expect(result.wordCount, 280);
    expect(result.promptId, prompt.id);
    expect(result.practiceEstimate, 6.5);
    expect(result.criteria.map((c) => c.id), [
      'task_response', 'coherence', 'lexical', 'grammar'
    ]);
    expect(result.criteria.every((c) => essay.contains(c.evidence)), isTrue);
    expect(result.corrections.single.originalSentence, excerpt);
    expect(WritingRubricFeedback.notice, contains('không phải điểm IELTS'));
    expect(prefs.getString(storage.namespace!), before);
  });

  test('rejects incomplete essay/image-dependent Task 1 before transport',
      () async {
    var calls = 0;
    final service = adapter((_, input) async {
      calls++;
      return ok(valid(input));
    });
    await expectLater(service.evaluate(prompt: prompt, essay: 'Short draft.'),
        error(AiErrorCode.insufficientContext));
    await expectLater(service.evaluate(prompt: task1, essay: essay),
        error(AiErrorCode.insufficientContext));
    expect(calls, 0);
  });

  test('punctuation or digits cannot satisfy the rubric minimum', () async {
    var calls = 0;
    final service = adapter((_, input) async {
      calls++;
      return ok(valid(input));
    });
    final short = '${List.filled(62, excerpt).join(' ')} English';
    for (final text in [
      List.filled(260, '123 ...').join(' '),
      '$short ${List.filled(20, '...').join(' ')}',
    ]) {
      await expectLater(service.evaluate(prompt: prompt, essay: text),
          error(AiErrorCode.insufficientContext));
    }
    expect(calls, 0);
  });

  test('250 letter-containing words preserve whitespace wire count', () async {
    final text = '${List.filled(62, excerpt).join(' ')} English learner '
        '${List.filled(20, '...').join(' ')}';
    var calls = 0;
    final service = adapter((_, input) async {
      calls++;
      expect(input['word_count'], 270);
      expect(input['essay_text'], text);
      return ok(valid(input));
    });
    final result = await service.evaluate(prompt: prompt, essay: text);
    expect(calls, 1);
    expect(result.wordCount, 270);
  });

  test('rejects output identity mismatch, unofficial label or extra model overall',
      () async {
    for (final change in [
      {'request_id': 'older-request'},
      {'prompt_id': 'different-task'},
      {'rubric_version': 'unknown'},
      {'task_type': 'task1'},
      {'assessment_kind': 'official_band'},
      {'overall_band': 9},
    ]) {
      final service = adapter((_, input) async => ok({...valid(input), ...change}));
      await expectLater(service.evaluate(prompt: prompt, essay: essay),
          error(AiErrorCode.invalidResponse));
    }
  });

  test('rejects missing, duplicated, fractional, out-of-range or ungrounded criteria',
      () async {
    final changes = <void Function(List)>[
      (rows) => rows.removeLast(),
      (rows) => rows[0]['id'] = rows[1]['id'],
      (rows) => rows[0]['score'] = 6.25,
      (rows) => rows[0]['score'] = 9.5,
      (rows) => rows[0]['score'] = double.nan,
      (rows) => rows[0]['evidence'] = 'Sentence not present in draft.',
      (rows) => rows[0].remove('feedback'),
    ];
    for (final change in changes) {
      final service = adapter((_, input) async {
        final data = valid(input);
        change(data['criteria'] as List);
        return ok(data);
      });
      await expectLater(service.evaluate(prompt: prompt, essay: essay),
          error(AiErrorCode.invalidResponse));
    }
  });

  for (final (field, pad) in <(String, void Function(Map<String, dynamic>))>[
    ('id', (data) => data['criteria'][0]['id'] = ' grammar '),
    ('evidence', (data) => data['criteria'][0]['evidence'] = '\n$excerpt'),
    ('original_sentence', (data) =>
        data['line_corrections'][0]['original_sentence'] = '$excerpt\t'),
  ]) {
    test('rejects noncanonical $field instead of silently trimming', () async {
      final service = adapter((_, input) async {
        final data = valid(input);
        pad(data);
        return ok(data);
      });
      await expectLater(service.evaluate(prompt: prompt, essay: essay),
          error(AiErrorCode.invalidResponse));
    });
  }

  test('rejects fabricated or duplicate correction instead of a partial score',
      () async {
    for (final duplicate in [false, true]) {
      final service = adapter((_, input) async {
        final data = valid(input);
        final rows = data['line_corrections'] as List;
        if (duplicate) {
          rows.add(Map<String, dynamic>.from(rows.first as Map));
        } else {
          rows.first['original_sentence'] = 'Fabricated sentence.';
        }
        return ok(data);
      });
      await expectLater(service.evaluate(prompt: prompt, essay: essay),
          error(AiErrorCode.invalidResponse));
    }
  });

  test('failed provider leaves private draft unchanged and allows retry', () async {
    final storage = UserScopedStorage(scope: scope);
    await storage.run(() async {
      await (await storage.open()).setString('draft-fixture', essay);
    });
    var calls = 0;
    final requestIds = <String>{};
    final service = adapter((_, input) async {
      calls++;
      requestIds.add(input['request_id'] as String);
      return calls == 1 ? const AiGatewayReply(429, {}) : ok(valid(input));
    });
    await expectLater(service.evaluate(prompt: prompt, essay: essay),
        error(AiErrorCode.rateLimited));
    expect((await service.evaluate(prompt: prompt, essay: essay)).practiceEstimate,
        6.5);
    expect(calls, 2);
    expect(requestIds, hasLength(2));
    expect(await storage.run(() async =>
        (await storage.open()).getString('draft-fixture')), essay);
  });

  test('timeout does not return an estimate', () async {
    final pending = Completer<AiGatewayReply>();
    final service = adapter((_, __) => pending.future,
        timeout: const Duration(milliseconds: 1));
    await expectLater(service.evaluate(prompt: prompt, essay: essay),
        error(AiErrorCode.timeout));
    pending.complete(const AiGatewayReply(503, {}));
  });

  test('late same-account relogin result is rejected by generation lease',
      () async {
    final pending = Completer<AiGatewayReply>();
    late Map<String, dynamic> request;
    final service = adapter((_, input) {
      request = input;
      return pending.future;
    });
    final result = service.evaluate(prompt: prompt, essay: essay);
    final check = expectLater(result, error(AiErrorCode.cancelled));
    scope.selectForTesting('B');
    scope.selectForTesting('A');
    pending.complete(ok(valid(request)));
    await check;
    expect(service.isAvailable, isFalse);
  });

  test('parallel taps cannot send a second evaluation', () async {
    final pending = Completer<AiGatewayReply>();
    late Map<String, dynamic> request;
    var calls = 0;
    final service = adapter((_, input) {
      calls++;
      request = input;
      return pending.future;
    });
    final first = service.evaluate(prompt: prompt, essay: essay);
    await expectLater(service.evaluate(prompt: prompt, essay: essay),
        error(AiErrorCode.cancelled));
    pending.complete(ok(valid(request)));
    expect((await first).practiceEstimate, 6.5);
    expect(calls, 1);
  });
}
