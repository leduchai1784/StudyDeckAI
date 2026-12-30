import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Match the existing repository's fault-injection tests; no runtime dependency.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_gateway.dart';
import 'package:studydeck_ai/features/ai_tutor/services/gemini_ai_tutor_service.dart';
import 'package:studydeck_ai/features/ai_tutor/services/private_document_ai_service.dart';
import 'package:studydeck_ai/features/ai_tutor/services/private_document_lookup.dart';
import 'package:studydeck_ai/features/ai_tutor/services/tutor_request_session.dart';

class _FailOnce extends InMemorySharedPreferencesStore {
  _FailOnce() : super.empty();
  bool fail = true;
  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (fail) {
      fail = false;
      return false;
    }
    return super.setValue(valueType, key, value);
  }
}

void main() {
  const historyKey = 'studydeck_ai_tutor_chat_history_v1';
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('document-owner');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  Future<TutorRequestSession> session() async {
    final s = TutorRequestSession();
    addTearDown(s.dispose);
    await s.pick(() async => PrivateDocumentInput('fixture.txt',
        Uint8List.fromList(utf8.encode('Private file fixture'))));
    return s;
  }

  Map<String, dynamic> reply() => {
        'text': 'Synthetic partial document answer',
        'model': 'deepseek-flash',
        'truncated': true,
        'cleanupPending': false,
      };

  test(
      'completed document survives new session/service without bytes or replay',
      () async {
    final s = await session();
    var calls = 0;
    final job = s.sendDocument(
        PrivateDocumentAiService.forTesting(transport: (_, __, ___) async {
      calls++;
      return reply();
    }), 'Explain fixture');
    await job.done;
    expect(job.historySaved, isTrue);
    final restored = GeminiAiTutorService();
    await restored.loadHistory();
    expect(restored.messages, hasLength(2));
    expect(restored.messages.last.text, reply()['text']);
    expect(restored.messages.last.incomplete, isTrue);
    expect(restored.messages.first.documentName, 'fixture.txt');
    final prefs = await SharedPreferences.getInstance();
    final envelope = prefs.getString(UserScopedStorage().namespace!)!;
    expect(envelope, isNot(contains('Private file fixture')));
    expect(envelope, isNot(contains('bytes')));
    final fresh = TutorRequestSession();
    addTearDown(fresh.dispose);
    expect(fresh.file, isNull);
    expect(fresh.documentDraft, isEmpty);
    expect(calls, 1);
    UserScope.instance.selectForTesting('other-owner');
    final other = GeminiAiTutorService();
    await other.loadHistory();
    expect(other.messages, isEmpty);
    UserScope.instance.selectForTesting('document-owner');
    final again = GeminiAiTutorService();
    await again.loadHistory();
    expect(again.messages, hasLength(2));
  });

  test('save retry is idempotent; document text never enters ordinary prompt',
      () async {
    final s = await session();
    final job = s.sendDocument(
        PrivateDocumentAiService.forTesting(
            transport: (_, __, ___) async => reply()),
        'Private fixture question');
    await job.done;
    await job.documentHistory!.saveDocumentExchange(
        question: job.question,
        answer: job.reply!.text,
        filename: job.file!.filename,
        incomplete: true,
        timestamp: job.timestamp,
        revision: job.historyRevision!);
    final service = GeminiAiTutorService.forTesting(AiGateway.forTesting(
        userId: () => UserScope.instance.owner,
        transport: (_, input) async {
          expect(input['history'], isEmpty);
          expect(
              jsonEncode(input), isNot(contains('Private fixture question')));
          return const AiGatewayReply(200, {
            'output': {'text': 'Ordinary fixture'}
          });
        }));
    await service.sendMessage(userText: 'New ordinary question');
    expect(service.messages, hasLength(4));
    expect(service.messages.where((m) => m.modeTag == 'private_document'),
        hasLength(2));
  });

  test('clear during pending response prevents history resurrection', () async {
    final s = await session();
    final started = Completer<void>();
    final done = Completer<Map<String, dynamic>>();
    final job = s.sendDocument(
        PrivateDocumentAiService.forTesting(transport: (_, __, ___) {
      started.complete();
      return done.future;
    }), 'Fixture');
    await started.future;
    await GeminiAiTutorService().clearHistory();
    done.complete(reply());
    await job.done;
    expect(job.reply, isNotNull);
    expect(job.historySaved, isFalse);
    expect(job.historyError, isNotNull);
    final restored = GeminiAiTutorService();
    await restored.loadHistory();
    expect(restored.messages, isEmpty);
  });

  test('corrupt history is preserved and blocks provider call before sending',
      () async {
    final storage = UserScopedStorage();
    await storage.run(() async =>
        (await storage.open()).setString(historyKey, 'invalid fixture'));
    final s = await session();
    var calls = 0;
    final job = s.sendDocument(
        PrivateDocumentAiService.forTesting(transport: (_, __, ___) async {
      calls++;
      return reply();
    }), 'Fixture');
    await job.done;
    expect(calls, 0);
    expect(job.error, isNotNull);
    await storage.run(() async => expect(
        (await storage.open()).getString(historyKey), 'invalid fixture'));
  });

  test('disk failure keeps received answer and retry only saves, never resends',
      () async {
    final s = await session();
    final old = SharedPreferencesStorePlatform.instance;
    final injected = _FailOnce();
    SharedPreferencesStorePlatform.instance = injected;
    addTearDown(() => SharedPreferencesStorePlatform.instance = old);
    var calls = 0;
    final job = s.sendDocument(
        PrivateDocumentAiService.forTesting(transport: (_, __, ___) async {
      calls++;
      return reply();
    }), 'Fixture');
    await job.done;
    expect(injected.fail, isFalse);
    expect(job.reply, isNotNull);
    expect(job.historySaved, isFalse);
    expect(job.historyError, isNotNull);
    final before = GeminiAiTutorService();
    await before.loadHistory();
    expect(before.messages, isEmpty);
    await s.retryDocumentHistory();
    expect(job.historySaved, isTrue);
    expect(job.historyError, isNull);
    expect(calls, 1);
    final after = GeminiAiTutorService();
    await after.loadHistory();
    expect(after.messages, hasLength(2));
  });
}
