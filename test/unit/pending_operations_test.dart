import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/pending_operations.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting(null);
    UserScope.instance.selectForTesting('a');
  });
  Future<void> enqueue(PendingOperations queue, {String value = 'answer'}) =>
      queue.enqueue(
          id: 'event-1',
          entityType: 'learning-event',
          entityId: 'lesson-1',
          operationType: 'append',
          payload: {'value': value});

  test(
      'offline event persists across facade recreation; duplicate ID is idempotent',
      () async {
    final queue = PendingOperations();
    await enqueue(queue);
    await enqueue(queue);
    expect((await PendingOperations().pending()).length, 1);
    await expectLater(
        enqueue(queue, value: 'different event'), throwsStateError);
    expect((await queue.pending()).single.payload, {'value': 'answer'});
  });

  test(
      'network failure and rejected receipt retain event; retry removes only exact acknowledgement',
      () async {
    final queue = PendingOperations();
    await enqueue(queue);
    await expectLater(queue.flush((_) async => throw StateError('offline')),
        throwsStateError);
    expect((await queue.pending()).single.attempts, 1);
    await expectLater(
        queue.flush((_) async => 'wrong receipt'), throwsStateError);
    expect((await queue.pending()).single.attempts, 2);
    await queue.flush((operation) async => operation.idempotencyKey);
    expect(await queue.pending(), isEmpty);
  });

  test(
      'bounded retries retain failed operation for recovery without a retry loop',
      () async {
    final queue = PendingOperations();
    await enqueue(queue);
    var calls = 0;
    Future<String> fail(PendingOperation _) async {
      ++calls;
      throw StateError('server rejects');
    }

    for (var i = 0; i < PendingOperations.maxAttempts; ++i) {
      await expectLater(queue.flush(fail), throwsStateError);
    }
    await queue.flush(fail);
    expect(calls, PendingOperations.maxAttempts);
    expect(
        (await queue.pending()).single.attempts, PendingOperations.maxAttempts);
  });

  test('A pending work cannot dispatch or acknowledge through B session',
      () async {
    final a = PendingOperations();
    await enqueue(a);
    final entered = Completer<PendingOperation>();
    final reply = Completer<String>();
    final flushing = a.flush((operation) {
      entered.complete(operation);
      return reply.future;
    });
    final operation = await entered.future;
    expect(operation.ownerId, 'a');
    UserScope.instance.selectForTesting('b');
    expect(await PendingOperations().pending(), isEmpty);
    var calls = 0;
    await expectLater(a.flush((_) async {
      ++calls;
      return '';
    }), throwsA(isA<UserScopeException>()));
    expect(calls, 0);
    final rejected = expectLater(flushing, throwsA(isA<UserScopeException>()));
    reply.complete(operation.idempotencyKey);
    await rejected;
    UserScope.instance.selectForTesting('a');
    expect((await PendingOperations().pending()).single.id, 'event-1');
  });
}
