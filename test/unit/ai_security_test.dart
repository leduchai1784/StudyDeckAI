import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_error.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_gateway.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_evaluation_parser.dart';
import 'package:studydeck_ai/features/ai_tutor/services/gemini_ai_tutor_service.dart';
import 'package:studydeck_ai/features/skills/speaking/models/speaking_shadowing_model.dart';

void main() {
  setUp(() => UserScope.instance.selectForTesting('owner-a'));
  TestWidgetsFlutterBinding.ensureInitialized();
  Matcher failure(AiErrorCode code) =>
      isA<AiException>().having((e) => e.code, 'code', code);
  AiGateway gateway(AiTransport invoke) =>
      AiGateway.forTesting(transport: invoke, userId: () => 'owner-a');
  setUp(() => SharedPreferences.setMockInitialValues(
      {'mastery': 7, 'history': 'previous'}));

  test('chat history and late replies remain isolated across account changes',
      () async {
    final a = GeminiAiTutorService.forTesting(
        gateway((_, __) async => const AiGatewayReply(200, {
              'output': {'text': 'A private reply'}
            })));
    await a.sendMessage(userText: 'A private question');
    final completion = Completer<AiGatewayReply>();
    final entered = Completer<void>();
    final late = GeminiAiTutorService.forTesting(gateway((_, __) {
      entered.complete();
      return completion.future;
    }));
    final pending = late.sendMessage(userText: 'late A question');
    await entered.future;
    UserScope.instance.selectForTesting('owner-b');
    final b = GeminiAiTutorService();
    await b.loadHistory();
    expect(b.messages, isEmpty);
    expect(a.messages, isEmpty);
    final rejected =
        expectLater(pending, throwsA(failure(AiErrorCode.cancelled)));
    completion.complete(const AiGatewayReply(200, {
      'output': {'text': 'late reply'}
    }));
    await rejected;
    expect(b.messages, isEmpty);
    UserScope.instance.selectForTesting('owner-a');
    final restored = GeminiAiTutorService();
    await restored.loadHistory();
    expect(restored.messages.map((m) => m.text),
        ['A private question', 'A private reply']);
  });

  test('Explicitly disabled transport ignores public environment settings',
      () async {
    await expectLater(
        const AiGateway.disabled().request('chat', {'text': 'Hello'}),
        throwsA(failure(AiErrorCode.serviceUnavailable)));
  });

  test('Production chat transport keeps assessment operations unavailable',
      () async {
    final service = GeminiAiTutorService();
    expect(service.isAvailable, isTrue);
    await expectLater(
        service.evaluateWriting(prompt: 'A prompt', text: 'An answer'),
        throwsA(failure(AiErrorCode.serviceUnavailable)));
  });

  test('Successful request stores only a validated chat exchange', () async {
    final service = GeminiAiTutorService.forTesting(gateway((_, input) async {
      expect(input['text'], 'Hello');
      return const AiGatewayReply(200, {
        'output': {'text': 'A valid reply'}
      });
    }));
    expect(await service.sendMessage(userText: 'Hello'), 'A valid reply');
    expect(service.messages.map((m) => m.text), ['Hello', 'A valid reply']);
    final prefs = await SharedPreferences.getInstance();
    expect(
        prefs.getString('user:owner-a:private:v1'), contains('A valid reply'));
    expect(prefs.getInt('mastery'), 7);
  });

  for (final entry in {
    401: AiErrorCode.unauthorized,
    403: AiErrorCode.unauthorized,
    408: AiErrorCode.timeout,
    429: AiErrorCode.rateLimited,
    422: AiErrorCode.insufficientContext,
    500: AiErrorCode.serviceUnavailable,
    503: AiErrorCode.serviceUnavailable,
    504: AiErrorCode.timeout,
  }.entries) {
    test(
        'HTTP ${entry.key} preserves history and mastery and discards raw errors',
        () async {
      final service = GeminiAiTutorService.forTesting(gateway((_, __) async =>
          AiGatewayReply(
              entry.key, const {'error': 'PRIVATE_DIAGNOSTIC_SENTINEL'})));
      final prefs = await SharedPreferences.getInstance();
      final snapshot = {for (final key in prefs.getKeys()) key: prefs.get(key)};
      try {
        await service.sendMessage(userText: 'My answer');
        fail('Failed request must throw');
      } on AiException catch (e) {
        expect(e.code, entry.value);
        expect(e.message, isNot(contains('PRIVATE_DIAGNOSTIC_SENTINEL')));
        expect(e.toString(), isNot(contains('PRIVATE_DIAGNOSTIC_SENTINEL')));
      }
      expect(service.messages, isEmpty);
      expect(
          {for (final key in prefs.getKeys()) key: prefs.get(key)}, snapshot);
    });
  }

  test('Timeout ends once without retrying or writing history', () async {
    var requests = 0;
    final service = GeminiAiTutorService.forTesting(AiGateway.forTesting(
      userId: () => 'owner-a',
      timeout: const Duration(milliseconds: 5),
      transport: (_, __) {
        requests++;
        return Completer<AiGatewayReply>().future;
      },
    ));
    await expectLater(service.sendMessage(userText: 'Hello'),
        throwsA(failure(AiErrorCode.timeout)));
    expect(requests, 1);
    expect(service.messages, isEmpty);
  });

  test('Network failure has a safe message and no false success', () async {
    final service = GeminiAiTutorService.forTesting(gateway((_, __) async {
      throw const SocketException('PRIVATE_DIAGNOSTIC_SENTINEL');
    }));
    await expectLater(service.sendMessage(userText: 'Hello'),
        throwsA(failure(AiErrorCode.network)));
    expect(service.messages, isEmpty);
  });

  test('Missing session denies request before transport', () async {
    var called = false;
    final g = AiGateway.forTesting(
        userId: () => null,
        transport: (_, __) async {
          called = true;
          return const AiGatewayReply(200, {});
        });
    await expectLater(
        g.request('chat', {}), throwsA(failure(AiErrorCode.unauthorized)));
    expect(called, isFalse);
  });

  test('Account switch rejects a late reply without storing it', () async {
    String? user = 'owner-a';
    final reply = Completer<AiGatewayReply>();
    final service = GeminiAiTutorService.forTesting(AiGateway.forTesting(
        userId: () => user, transport: (_, __) => reply.future));
    final request = service.sendMessage(userText: 'Private answer');
    await Future<void>.delayed(Duration.zero);
    user = 'owner-b';
    reply.complete(const AiGatewayReply(200, {
      'output': {'text': 'Private reply'}
    }));
    await expectLater(request, throwsA(failure(AiErrorCode.unauthorized)));
    expect(service.messages, isEmpty);
  });

  test('Cancellation discards a late reply without saving success', () async {
    final reply = Completer<AiGatewayReply>();
    final service =
        GeminiAiTutorService.forTesting(gateway((_, __) => reply.future));
    final request = service.sendMessage(userText: 'Hello');
    await Future<void>.delayed(Duration.zero);
    service.cancelCurrentRequest();
    reply.complete(const AiGatewayReply(200, {
      'output': {'text': 'Late reply'}
    }));
    await expectLater(request, throwsA(failure(AiErrorCode.cancelled)));
    expect(service.messages, isEmpty);
  });

  for (final output in [
    <String, dynamic>{},
    {'text': 6.5},
    {'text': '   '}
  ]) {
    test('Invalid/empty chat output $output is never saved', () async {
      final service = GeminiAiTutorService.forTesting(
          gateway((_, __) async => AiGatewayReply(200, {'output': output})));
      await expectLater(
          service.sendMessage(userText: 'Hello'), throwsA(isA<AiException>()));
      expect(service.messages, isEmpty);
      expect((await SharedPreferences.getInstance()).getKeys(),
          {'mastery', 'history'});
    });
  }

  test('Underlying unexpected exceptions cannot expose diagnostics', () async {
    final g = gateway(
        (_, __) async => throw StateError('PRIVATE_DIAGNOSTIC_SENTINEL'));
    try {
      await g.request('chat', {});
      fail('Must fail');
    } catch (e) {
      expect(e, failure(AiErrorCode.serviceUnavailable));
      expect(e.toString(), isNot(contains('PRIVATE_DIAGNOSTIC_SENTINEL')));
      expect(AiException.messageFor(e),
          isNot(contains('PRIVATE_DIAGNOSTIC_SENTINEL')));
    }
  });

  test('Provider errors never emit raw diagnostics to application logs',
      () async {
    final logs = <String>[];
    final service = GeminiAiTutorService.forTesting(gateway((_, __) async {
      throw StateError('PRIVATE_LOG_SENTINEL');
    }));
    await runZoned(() async {
      await expectLater(service.sendMessage(userText: 'PRIVATE_INPUT_SENTINEL'),
          throwsA(failure(AiErrorCode.serviceUnavailable)));
    },
        zoneSpecification:
            ZoneSpecification(print: (_, __, ___, line) => logs.add(line)));
    expect(logs, isEmpty);
  });

  test('Manual retry saves one successful exchange after a failed request',
      () async {
    var calls = 0;
    final service = GeminiAiTutorService.forTesting(gateway((_, __) async {
      calls++;
      return calls == 1
          ? const AiGatewayReply(503, {})
          : const AiGatewayReply(200, {
              'output': {'text': 'Recovered reply'}
            });
    }));
    await expectLater(service.sendMessage(userText: 'My question'),
        throwsA(failure(AiErrorCode.serviceUnavailable)));
    expect(calls, 1);
    expect(service.messages, isEmpty);
    expect(
        await service.sendMessage(userText: 'My question'), 'Recovered reply');
    expect(calls, 2);
    expect(service.messages.length, 2);
  });

  test('A duplicate chat submission never starts another request', () async {
    final reply = Completer<AiGatewayReply>();
    var calls = 0;
    final service = GeminiAiTutorService.forTesting(gateway((_, __) {
      calls++;
      return reply.future;
    }));
    final pending = service.sendMessage(userText: 'My question');
    await expectLater(service.sendMessage(userText: 'Duplicate'),
        throwsA(failure(AiErrorCode.rateLimited)));
    reply.complete(const AiGatewayReply(200, {
      'output': {'text': 'Reply'}
    }));
    await pending;
    expect(calls, 1);
    expect(service.messages.map((m) => m.text), ['My question', 'Reply']);
  });

  test('Writing missing or out-of-range scores never default to band 6.5', () {
    for (final output in [
      <String, dynamic>{},
      {'overall_band': 99, 'line_corrections': []}
    ]) {
      expect(
          () => AiEvaluationParser.writing(output,
              text: 'Original answer.', wordCount: 2, task1: false),
          throwsA(isA<AiException>()));
    }
  });

  test('Writing success uses validated fields, not a sample essay', () {
    final d = <String, dynamic>{
      'overall_band': 7.0,
      'line_corrections': [],
      'general_feedback': 'Feedback grounded in this answer',
      'upgraded_essay': 'Revised original answer'
    };
    for (final key in ['task_response', 'coherence', 'lexical', 'grammar']) {
      d['${key}_score'] = 7.0;
      d['${key}_feedback'] = 'Actual criterion feedback';
    }
    final result = AiEvaluationParser.writing(d,
        text: 'Original answer.', wordCount: 2, task1: false);
    expect(result.overallBand, 7);
    expect(result.lineCorrections, isEmpty);
    d['grammar_score'] = null;
    expect(
        () => AiEvaluationParser.writing(d,
            text: 'Original answer.', wordCount: 2, task1: false),
        throwsA(failure(AiErrorCode.invalidResponse)));
  });

  test('Speaking cannot fabricate pronunciation from text alone', () async {
    final service = GeminiAiTutorService.forTesting(
        gateway((_, __) async => const AiGatewayReply(200, {})));
    await expectLater(
        service.evaluateSpeaking(question: 'Question', text: 'Answer'),
        throwsA(failure(AiErrorCode.insufficientContext)));
    expect(
        () => AiEvaluationParser.speaking({}, text: 'Answer', vocabulary: []),
        throwsA(isA<AiException>()));
  });

  test('Empty/invalid transcription cannot become a sample transcript',
      () async {
    final dir = await Directory.systemTemp.createTemp('studydeck-ai-test');
    addTearDown(() => dir.delete(recursive: true));
    final file = await File('${dir.path}/audio.m4a').writeAsBytes([1, 2, 3]);
    final service = GeminiAiTutorService.forTesting(
        gateway((_, __) async => const AiGatewayReply(200, {
              'output': {'text': ''}
            })));
    await expectLater(
        service.transcribeAudio(file), throwsA(failure(AiErrorCode.empty)));
    expect(await file.readAsBytes(), [1, 2, 3]);
  });

  test(
      'Invalid shadowing response cannot create default scores or matched words',
      () async {
    final dir = await Directory.systemTemp.createTemp('studydeck-ai-test');
    addTearDown(() => dir.delete(recursive: true));
    final file = await File('${dir.path}/audio.m4a').writeAsBytes([1]);
    final service = GeminiAiTutorService.forTesting(
        gateway((_, __) async => const AiGatewayReply(200, {
              'output': {'no_speech_detected': false, 'words': []}
            })));
    await expectLater(
        service.evaluateShadowingAudio(
            audioFilePath: file.path,
            sentence: const ShadowingSentence(
                id: 'one',
                englishText: 'Hello',
                vietnameseTranslation: 'Xin chào',
                phonetic: '',
                stressWords: [])),
        throwsA(failure(AiErrorCode.invalidResponse)));
  });

  test('Reading counts use actual answers, not percentages or denominator ten',
      () async {
    final service = GeminiAiTutorService.forTesting(
        gateway((_, __) async => const AiGatewayReply(200, {
              'output': {
                'overall_assessment': 'Feedback',
                'question_type_analysis': [
                  {
                    'type': 'matching',
                    'diagnosis': 'Review this answer',
                    'accuracy': '99%'
                  }
                ],
                'cognitive_pitfalls': <String>[],
                'valuable_paraphrases': <Map<String, dynamic>>[],
                'personalized_strategy': 'Review the passage',
              }
            })));
    final result = await service.evaluateReadingDiagnostic(
        testTitle: 'Test',
        correctCount: 1,
        totalCount: 2,
        bandScore: 0,
        questionSummaries: [
          {'type': 'matching', 'is_correct': true},
          {'type': 'matching', 'is_correct': false}
        ]);
    expect(result.accuracyByType.single.total, 2);
    expect(result.accuracyByType.single.correct, 1);
    expect(result.accuracyByType.single.percentage, 50);
  });
}
