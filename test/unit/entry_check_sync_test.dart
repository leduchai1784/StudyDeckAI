import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/placement_test/domain/entry_check.dart';
import 'package:studydeck_ai/services/entry_check_service.dart';
import 'package:studydeck_ai/services/entry_check_sync.dart';

void main() {
  late UserScope a, b;
  late _Server server;
  late _Remote remoteA, remoteB;
  late EntryCheckService storeA, storeB;
  late UserScopedStorage storageA, storageB;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // Two devices have separate caches, but share an authenticated server owner.
    a = UserScope.forTesting()..selectForTesting('entry-owner');
    b = UserScope.forTesting()..selectForTesting('entry-owner');
    storageA = _DeviceStorage(a, 'device-a');
    storageB = _DeviceStorage(b, 'device-b');
    server = _Server();
    remoteA = _Remote(server);
    remoteB = _Remote(server);
    storeA = EntryCheckService(storage: storageA, remote: remoteA);
    storeB = EntryCheckService(storage: storageB, remote: remoteB);
  });
  tearDown(() async {
    // Settle any bounded background request before invalidating test scopes.
    try {
      await storeA.synchronize();
    } catch (_) {}
    try {
      await storeB.synchronize();
    } catch (_) {}
    a.dispose();
    b.dispose();
  });

  Future<void> startSynced() async {
    await storeA.start(EntryCheckForms.ten.id);
    expect((await storeA.synchronize()).status, EntryCheckSyncStatus.synced);
  }

  Future<void> conflict() async {
    await startSynced();
    await storeB.restore();
    remoteB.offline = true;
    await storeB.answer('q1', 'b');
    await storeB.synchronize();
    await storeA.answer('q1', 'a');
    await storeA.synchronize();
    remoteB.offline = false;
    expect((await storeB.synchronize()).status, EntryCheckSyncStatus.conflict);
  }

  test('offline local save and reconnect preserve all answers/cursor',
      () async {
    remoteA.offline = true;
    await storeA.start(EntryCheckForms.ten.id);
    await storeA.answer('q1', 'a');
    await storeA.answer('q2', 'c');
    await storeA.moveTo(1);
    expect((await storeA.synchronize()).status, EntryCheckSyncStatus.error);
    expect(server.record, isNull);
    expect((await storeA.load())!.answers, {'q1': 'a', 'q2': 'c'});
    remoteA.offline = false;
    final synced = await storeA.synchronize();
    expect(synced.status, EntryCheckSyncStatus.synced);
    expect(synced.revision, greaterThan(0));
    expect(server.record!.state.answers, {'q1': 'a', 'q2': 'c'});
    expect(server.record!.state.currentIndex, 1);
    expect(server.record!.state.score, isNull);
  });

  test('lost acknowledgement survives restart with stable operation identity',
      () async {
    remoteA.loseNextAck = true;
    await storeA.start(EntryCheckForms.ten.id);
    expect((await storeA.synchronize()).status, EntryCheckSyncStatus.error);
    final committedOperation = server.record!.operationId;
    final metadata = await _meta(storageA);
    expect(metadata['operationId'], committedOperation);
    remoteA.offline = true;
    await storeA.answer('q1', 'a');
    await storeA.synchronize();
    expect((await _meta(storageA))['operationId'], committedOperation);
    final restarted = EntryCheckService(storage: storageA, remote: remoteA);
    remoteA.offline = false;
    expect((await restarted.synchronize()).status, EntryCheckSyncStatus.synced);
    expect(
        server.requests.length, 2); // No replay of an already committed save.
    expect(server.record!.state.answers, {'q1': 'a'});
  });

  test('new device restores skip without manufacturing zero scores', () async {
    await storeA.defer();
    await storeA.synchronize();
    final state = (await storeB.restore())!;
    expect(state.status, EntryCheckStatus.deferred);
    expect(state.score, isNull);
    expect((await storeB.syncInfo()).status, EntryCheckSyncStatus.synced);
  });

  for (final form in [EntryCheckForms.ten, EntryCheckForms.twelve]) {
    test('${form.id} completed result restores on a new device', () async {
      remoteA.offline = true;
      await storeA.start(form.id);
      for (final q in form.questions) {
        await storeA.answer(q.id, q.correctChoiceId);
      }
      await storeA.complete();
      await storeA.synchronize();
      remoteA.offline = false;
      expect((await storeA.synchronize()).status, EntryCheckSyncStatus.synced);
      final restored = (await storeB.restore())!;
      expect(restored.formId, form.id);
      expect(restored.score!.correct, form.questions.length);
    });
  }

  test('legacy account without a remote/local record is never enrolled',
      () async {
    expect(await storeA.restore(), isNull);
    expect(server.requests, isEmpty);
    expect(server.record, isNull);
  });

  test('two edited devices conflict without overwriting either answer',
      () async {
    await conflict();
    expect((await storeB.load())!.answers['q1'], 'b');
    expect((await storeB.syncInfo()).remote!.state.answers['q1'], 'a');
    expect(server.record!.state.answers['q1'], 'a');
    await storeB.resolveSyncConflict(useRemote: false);
    expect((await storeB.synchronize()).status, EntryCheckSyncStatus.synced);
    expect(server.record!.state.answers['q1'], 'b');
    await storeA.synchronize();
    expect((await storeA.load())!.answers['q1'], 'b');
  });

  test('explicit account choice retains device snapshot as a private backup',
      () async {
    await conflict();
    await storeB.resolveSyncConflict(useRemote: true);
    expect((await storeB.load())!.answers['q1'], 'a');
    final backup = (await _meta(storageB))['backup'] as Map;
    expect(((backup['local'] as Map)['answers'] as Map)['q1'], 'b');
    expect((await storeB.syncInfo()).status, EntryCheckSyncStatus.synced);
  });

  test('completed account result cannot be downgraded by stale device',
      () async {
    await startSynced();
    await storeB.restore();
    remoteB.offline = true;
    await storeB.answer('q1', 'b');
    await storeB.synchronize();
    for (final q in EntryCheckForms.ten.questions) {
      await storeA.answer(q.id, q.correctChoiceId);
    }
    await storeA.complete();
    await storeA.synchronize();
    remoteB.offline = false;
    expect((await storeB.synchronize()).status, EntryCheckSyncStatus.conflict);
    await expectLater(
        storeB.resolveSyncConflict(useRemote: false), throwsStateError);
    await storeB.resolveSyncConflict(useRemote: true);
    expect((await storeB.load())!.score!.correct, 10);
  });

  test('account switch during network write cannot acknowledge into B cache',
      () async {
    remoteA.saveGate = Completer<void>();
    remoteA.entered = Completer<void>();
    await storeA.start(EntryCheckForms.ten.id);
    final pending = storeA.synchronize();
    final rejected = expectLater(pending, throwsA(isA<UserScopeException>()));
    await remoteA.entered!.future;
    a.selectForTesting('other-account');
    remoteA.saveGate!.complete();
    await rejected;
    final storage = _DeviceStorage(a, 'device-a');
    expect(await EntryCheckService(storage: storage).load(), isNull);
    await storage.run(() async {
      expect((await storage.open()).containsKey(EntryCheckService.syncKey),
          isFalse);
    });
  });

  test('wrong acknowledgement is not reported synced', () async {
    remoteA.tamperAck = true;
    await storeA.start(EntryCheckForms.ten.id);
    expect((await storeA.synchronize()).status, EntryCheckSyncStatus.error);
    expect((await _meta(storageA))['pending'], isNotNull);
    expect((await _meta(storageA))['ack'], isNull);
  });

  test('undeployed RPC keeps pending local data and gives unavailable status',
      () async {
    remoteA.unavailable = true;
    await storeA.start(EntryCheckForms.ten.id);
    expect(
        (await storeA.synchronize()).status, EntryCheckSyncStatus.unavailable);
    expect((await storeA.load())!.formId, EntryCheckForms.ten.id);
    expect(server.requests, isEmpty);
  });

  test('concurrent local edits while saving drain without losing changes',
      () async {
    remoteA.saveGate = Completer<void>();
    remoteA.entered = Completer<void>();
    await storeA.start(EntryCheckForms.ten.id);
    await remoteA.entered!.future;
    await Future.wait(
        [storeA.answer('q1', 'a'), storeA.answer('q2', 'c'), storeA.moveTo(1)]);
    remoteA.saveGate!.complete();
    expect((await storeA.synchronize()).status, EntryCheckSyncStatus.synced);
    expect(server.record!.state.answers, {'q1': 'a', 'q2': 'c'});
    expect(server.record!.state.currentIndex, 1);
    expect(server.maxConcurrentWrites, 1);
  });

  test('server revision rollback is a conflict, not silent data loss',
      () async {
    await startSynced();
    final old = server.record!;
    await storeA.answer('q1', 'a');
    await storeA.synchronize();
    server.record = old;
    expect((await storeA.synchronize()).status, EntryCheckSyncStatus.conflict);
    expect((await storeA.load())!.answers, {'q1': 'a'});
  });

  test('malformed sync metadata is preserved without remote calls', () async {
    final storage = storageA;
    await storage.run(() async {
      await (await storage.open())
          .setString(EntryCheckService.syncKey, '{broken');
    });
    await expectLater(storeA.synchronize(), throwsFormatException);
    expect(server.requests, isEmpty);
    await storage.run(() async {
      expect((await storage.open()).getString(EntryCheckService.syncKey),
          '{broken');
    });
  });
}

Future<Map<String, dynamic>> _meta(UserScopedStorage storage) async {
  return storage.run(() async =>
      jsonDecode((await storage.open()).getString(EntryCheckService.syncKey)!)
          as Map<String, dynamic>);
}

// Separate preferences namespaces model two physical devices with the same uid.
class _DeviceStorage extends UserScopedStorage {
  _DeviceStorage(UserScope scope, this.device) : super(scope: scope);
  final String device;
  @override
  String? get namespace =>
      super.namespace == null ? null : '$device:${super.namespace}';
}

bool _same(EntryCheckState a, EntryCheckState b) =>
    a.formId == b.formId &&
    a.status == b.status &&
    a.currentIndex == b.currentIndex &&
    mapEquals(a.answers, b.answers);

class _Server {
  EntryCheckRemoteRecord? record;
  final requests =
      <({int revision, String operation, EntryCheckState state})>[];
  int activeWrites = 0, maxConcurrentWrites = 0;
  EntryCheckRemoteRecord save(
      EntryCheckState state, int revision, String operation) {
    if (record case final old?) {
      if (old.operationId == operation && _same(old.state, state)) return old;
      if (old.operationId == operation ||
          old.revision != revision ||
          old.state.isComplete ||
          (old.state.formId != null && old.state.formId != state.formId)) {
        throw const EntryCheckRemoteConflict();
      }
    } else if (revision != 0) {
      throw const EntryCheckRemoteConflict();
    }
    return record = EntryCheckRemoteRecord(
        state: state,
        revision: revision + 1,
        operationId: operation,
        updatedAt: DateTime.utc(2026, 12, 16, 0, 0, revision + 1));
  }
}

class _Remote implements EntryCheckRemote {
  _Remote(this.server);
  final _Server server;
  bool offline = false,
      unavailable = false,
      loseNextAck = false,
      tamperAck = false;
  Completer<void>? saveGate, entered;
  @override
  Future<EntryCheckRemoteRecord?> fetch() async {
    if (unavailable) throw const EntryCheckRemoteUnavailable();
    if (offline) throw StateError('offline');
    return server.record;
  }

  @override
  Future<EntryCheckRemoteRecord> save(EntryCheckState state,
      {required int expectedRevision, required String operationId}) async {
    if (offline) throw StateError('offline');
    server.requests.add(
        (revision: expectedRevision, operation: operationId, state: state));
    server.activeWrites++;
    if (server.activeWrites > server.maxConcurrentWrites) {
      server.maxConcurrentWrites = server.activeWrites;
    }
    try {
      if (entered?.isCompleted == false) entered!.complete();
      await saveGate?.future;
      final result = server.save(state, expectedRevision, operationId);
      if (loseNextAck) {
        loseNextAck = false;
        throw TimeoutException('ack lost');
      }
      return tamperAck
          ? EntryCheckRemoteRecord(
              state: state,
              revision: result.revision,
              operationId: '11111111-1111-4111-8111-111111111111',
              updatedAt: result.updatedAt)
          : result;
    } finally {
      server.activeWrites--;
    }
  }
}
