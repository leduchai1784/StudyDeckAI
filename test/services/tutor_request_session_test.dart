import 'dart:async';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/ai_tutor/services/private_document_ai_service.dart';
import 'package:studydeck_ai/features/ai_tutor/services/private_document_lookup.dart';
import 'package:studydeck_ai/features/ai_tutor/services/tutor_request_session.dart';
import 'package:studydeck_ai/features/ai_tutor/services/gemini_ai_tutor_service.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_gateway.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('owner-a');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));
  test(
      'document request finishes without a view, keeps result and prevents a duplicate',
      () async {
    final session = TutorRequestSession();
    addTearDown(session.dispose);
    final done = Completer<Map<String, dynamic>>();
    var calls = 0;
    final file = PrivateDocumentInput('notes.txt', Uint8List.fromList([65]));
    await session.pick(() async => file);
    final service =
        PrivateDocumentAiService.forTesting(transport: (_, __, ___) {
      calls++;
      return done.future;
    });
    final job = session.sendDocument(service, 'Explain');
    expect(session.busy, isTrue);
    expect(() => session.sendDocument(service, 'Duplicate'), throwsStateError);
    done.complete({
      'text': 'Fixture reply',
      'model': 'deepseek-flash',
      'cleanupPending': false
    });
    await job.done;
    expect(calls, 1);
    expect(session.busy, isFalse);
    expect(session.documents.single.reply!.text, 'Fixture reply');
    expect(identical(session.file, file), isTrue);
  });
  test(
      'picker finishes after leaving; owner switch then return cannot restore old bytes or answer',
      () async {
    final session = TutorRequestSession();
    addTearDown(session.dispose);
    final selected = Completer<PrivateDocumentInput?>();
    final pending = session.pick(() => selected.future);
    expect(session.picking, isTrue);
    UserScope.instance.selectForTesting('owner-b');
    UserScope.instance.selectForTesting('owner-a');
    selected.complete(
        PrivateDocumentInput('private.txt', Uint8List.fromList([65])));
    await pending;
    expect(session.file, isNull);
    expect(session.picking, isFalse);
  });
  test('ordinary chat finishes and saves once without a mounted route',
      () async {
    final session = TutorRequestSession();
    addTearDown(session.dispose);
    final done = Completer<AiGatewayReply>();
    var calls = 0;
    final service = GeminiAiTutorService.forTesting(AiGateway.forTesting(
        userId: () => UserScope.instance.owner,
        transport: (_, __) {
          calls++;
          return done.future;
        }));
    final job = session.sendChat(service, 'Explain', 'all');
    await Future<void>.delayed(Duration.zero);
    done.complete(const AiGatewayReply(200, {
      'output': {'text': 'Ordinary fixture reply'}
    }));
    await job.done;
    expect(job.error, isNull);
    expect(calls, 1);
    final restored = GeminiAiTutorService.forTesting(AiGateway.forTesting(
        userId: () => UserScope.instance.owner,
        transport: (_, __) async => throw StateError("No request expected")));
    await restored.loadHistory();
    expect(restored.messages.last.text, 'Ordinary fixture reply');
  });
  test('old document result is discarded after account change', () async {
    final session = TutorRequestSession();
    addTearDown(session.dispose);
    await session.pick(() async =>
        PrivateDocumentInput('private.txt', Uint8List.fromList([65])));
    final done = Completer<Map<String, dynamic>>();
    final job = session.sendDocument(
        PrivateDocumentAiService.forTesting(
            transport: (_, __, ___) => done.future),
        'Explain');
    UserScope.instance.selectForTesting('owner-b');
    done.complete({
      'text': 'Old private answer',
      'model': 'deepseek-flash',
      'cleanupPending': false
    });
    await job.done;
    expect(session.job, isNull);
    expect(session.file, isNull);
    expect(session.documents, isEmpty);
  });
}
