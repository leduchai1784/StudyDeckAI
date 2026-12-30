import 'dart:convert';
import 'dart:async';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/ai_tutor/services/private_document_ai_service.dart';
import 'package:studydeck_ai/features/ai_tutor/services/private_document_lookup.dart';

void main() {
  setUp(() => UserScope.instance.selectForTesting('document-owner'));
  tearDown(() => UserScope.instance.selectForTesting(null));
  test(
      'forwards original 5 MB bytes only after consent without local DOCX parsing',
      () async {
    var calls = 0;
    final bytes = Uint8List(5 * 1024 * 1024);
    final input = PrivateDocumentInput('complex.docx', bytes);
    final service = PrivateDocumentAiService.forTesting(
        transport: (file, question, requestId) async {
      calls++;
      expect(identical(file.bytes, bytes), isTrue);
      expect(question, 'Explain this file');
      expect(requestId, matches(RegExp(r'^[0-9a-f-]{36}$')));
      return {
        'text': 'Synthetic document answer',
        'model': 'deepseek-flash',
        'cleanupPending': false
      };
    });
    await expectLater(service.ask(input, 'Explain this file', consent: false),
        throwsA(isA<PrivateDocumentAiException>()));
    expect(calls, 0);
    final reply = await service.ask(input, 'Explain this file', consent: true);
    expect(reply.text, 'Synthetic document answer');
    expect(reply.truncated, isFalse);
    expect(calls, 1);
  });
  test('size, safe filename and nonempty input are checked before transport',
      () async {
    var calls = 0;
    final service =
        PrivateDocumentAiService.forTesting(transport: (_, __, ___) async {
      calls++;
      return {};
    });
    for (final file in [
      PrivateDocumentInput('large.txt', Uint8List(5 * 1024 * 1024 + 1)),
      PrivateDocumentInput('../private.txt', Uint8List(1)),
      PrivateDocumentInput('empty.docx', Uint8List(0)),
    ]) {
      await expectLater(service.ask(file, 'Explain', consent: true),
          throwsA(isA<Exception>()));
    }
    expect(calls, 0);
  });
  test('late answer is discarded after account switch', () async {
    final completer = Completer<Map<String, dynamic>>();
    final service = PrivateDocumentAiService.forTesting(
        transport: (_, __, ___) => completer.future);
    final pending = service.ask(
        PrivateDocumentInput('notes.txt', Uint8List.fromList([65])), 'Explain',
        consent: true);
    UserScope.instance.selectForTesting('another-owner');
    completer.complete({
      'text': 'Private old answer',
      'model': 'deepseek-flash',
      'cleanupPending': false
    });
    await expectLater(pending, throwsA(isA<Exception>()));
  });
  test('invalid provider result is not represented as an answer', () async {
    final service = PrivateDocumentAiService.forTesting(
        transport: (_, __, ___) async =>
            {'text': '', 'model': 'deepseek-flash', 'cleanupPending': false});
    await expectLater(
        service.ask(
            PrivateDocumentInput('a.txt', Uint8List.fromList([65])), 'Explain',
            consent: true),
        throwsA(isA<PrivateDocumentAiException>()));
  });
  test(
      'partial reply preserves text and marks incompleteness without a second request',
      () async {
    var calls = 0;
    final service =
        PrivateDocumentAiService.forTesting(transport: (_, __, ___) async {
      calls++;
      return {
        'text': 'Partial fixture answer',
        'model': 'deepseek-flash',
        'cleanupPending': false,
        'truncated': true
      };
    });
    final reply = await service.ask(
        PrivateDocumentInput('a.txt', Uint8List.fromList([65])), 'Explain',
        consent: true);
    expect(reply.text, 'Partial fixture answer');
    expect(reply.truncated, isTrue);
    expect(calls, 1);
  });
  test(
      'malformed incomplete flag is rejected rather than silently treated as complete',
      () async {
    for (final flag in ['true', null, 1]) {
      final service = PrivateDocumentAiService.forTesting(
          transport: (_, __, ___) async => {
                'text': 'Fixture response',
                'model': 'deepseek-flash',
                'cleanupPending': false,
                'truncated': flag,
              });
      await expectLater(
          service.ask(PrivateDocumentInput('a.txt', Uint8List.fromList([65])),
              'Explain',
              consent: true),
          throwsA(isA<PrivateDocumentAiException>()));
    }
  });
  test(
      'large original bytes serialize off-isolate with the exact current server contract',
      () async {
    final bytes = Uint8List(5 * 1024 * 1024)..[0] = 80;
    final file = PrivateDocumentInput('original.docx', bytes);
    var eventLoopYielded = false;
    Timer.run(() => eventLoopYielded = true);
    final encoded = await encodePrivateDocumentAiRequest(
        file, 'Explain', 'request-fixture');
    expect(eventLoopYielded, isTrue);
    final body = jsonDecode(encoded) as Map;
    expect(body.keys.toSet(), {
      'operation',
      'request_id',
      'consent',
      'question',
      'filename',
      'file_base64'
    });
    expect(base64Decode(body['file_base64'] as String), bytes);
    expect(body['filename'], 'original.docx');
    expect(body['question'], 'Explain');
    final partial = jsonDecode(await encodePrivateDocumentAiRequest(
        PrivateDocumentInput('small.txt', Uint8List.fromList([65])),
        'Explain',
        'request-fixture',
        acceptPartial: true));
    expect(partial['accept_partial'], isTrue);
  });
}
