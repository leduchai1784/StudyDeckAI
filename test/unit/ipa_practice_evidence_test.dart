import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/skills/listening/models/ipa_practice_attempt.dart';
import 'package:studydeck_ai/services/ipa_progress_service.dart';

class ReadOnlyRemote implements IpaProgressRemote {
  int calls = 0;
  @override
  Future<List<IpaRemoteRecord>> fetch(
      {String? attemptId, String? categoryId, int offset = 0}) async {
    calls++;
    throw StateError('Unexpected IPA evidence fetch');
  }

  @override
  Future<IpaRemoteRecord> save(IpaPracticeAttempt attempt,
      {required int expectedRevision, required String operationId}) async {
    calls++;
    throw StateError('Unexpected IPA evidence save');
  }
}

IpaPracticeAttempt attempt(String id, int day,
        {bool completed = true, bool zero = false, String? parentId}) =>
    IpaPracticeAttempt(
      id: id,
      categoryId: 'pair',
      questionIds: const ['q1', 'q2'],
      answers: completed
          ? {'q1': zero ? 'bed' : 'bad', 'q2': 'bad'}
          : const {'q1': 'bad'},
      targetWords: const {'q1': 'bad', 'q2': 'bed'},
      cursor: completed ? 1 : 0,
      startedAt: DateTime.utc(2026, 12, day),
      completedAt: completed ? DateTime.utc(2026, 12, day, 1) : null,
      parentId: parentId,
    );

Map<String, dynamic> entry(IpaPracticeAttempt attempt,
        {bool conflict = false}) =>
    {
      'state': attempt.toJson(),
      'revision': 0,
      'operation_id': 'op-${attempt.id}',
      'pending': true,
      'conflict': conflict,
    };

Future<String> seed(UserScope scope, List<Map<String, dynamic>> rows) async {
  final storage = UserScopedStorage(scope: scope);
  final raw = jsonEncode({'version': 1, 'attempts': rows});
  await storage.run(
      () async => (await storage.open()).setString('ipa_practice_v1', raw));
  return raw;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late UserScope scope;
  late ReadOnlyRemote remote;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    scope = UserScope.forTesting()..selectForTesting('A');
    remote = ReadOnlyRemote();
  });
  tearDown(() => scope.dispose());

  test('read-only exact original completion: zero distinct from absence', () async {
    final empty = IpaProgressService(scope: scope, remote: remote);
    await empty.load(synchronize: false);
    expect(empty.localPracticeEvidence.correct, isNull);
    empty.dispose();
    final raw = await seed(scope, [
      entry(attempt('old', 1)),
      entry(attempt('latest-zero', 2, zero: true)),
      entry(attempt('unfinished', 3, completed: false)),
      entry(attempt('retry', 4, parentId: 'old')),
      entry(attempt('conflict', 5), conflict: true),
    ]);
    final service = IpaProgressService(scope: scope, remote: remote);
    await service.load(synchronize: false);
    final evidence = service.localPracticeEvidence;
    expect(evidence.correct, 0);
    expect(evidence.total, 2);
    expect(evidence.count, 2);
    final storage = UserScopedStorage(scope: scope);
    expect(await storage.run(
        () async => (await storage.open()).getString('ipa_practice_v1')), raw);
    expect(remote.calls, 0);
    service.dispose();
  });

  test('same-start conflict forks not double-counted as new attempts', () async {
    await seed(scope, [
      entry(attempt('original', 1)),
      entry(attempt('fork-one', 2)),
      entry(attempt('fork-two', 2, zero: true)),
    ]);
    final service = IpaProgressService(scope: scope, remote: remote);
    await service.load(synchronize: false);
    expect(service.localPracticeEvidence.correct, 1);
    expect(service.localPracticeEvidence.count, 1);
    expect(remote.calls, 0);
    service.dispose();
  });

  test('owner isolation and expired same-account lease', () async {
    await seed(scope, [entry(attempt('A-result', 1))]);
    final old = IpaProgressService(scope: scope, remote: remote);
    await old.load(synchronize: false);
    expect(old.localPracticeEvidence.correct, 1);
    scope.selectForTesting('B');
    expect(old.localPracticeEvidence.correct, isNull);
    final next = IpaProgressService(scope: scope, remote: remote);
    await next.load(synchronize: false);
    expect(next.localPracticeEvidence.count, 0);
    next.dispose();
    scope.selectForTesting('A');
    expect(old.localPracticeEvidence.correct, isNull);
    final fresh = IpaProgressService(scope: scope, remote: remote);
    await fresh.load(synchronize: false);
    expect(fresh.localPracticeEvidence.correct, 1);
    expect(remote.calls, 0);
    old.dispose();
    fresh.dispose();
  });

  test('corrupt IPA cache is unavailable, not a fabricated zero', () async {
    final storage = UserScopedStorage(scope: scope);
    await storage.run(
        () async => (await storage.open()).setString('ipa_practice_v1', 'bad'));
    final service = IpaProgressService(scope: scope, remote: remote);
    await service.load(synchronize: false);
    expect(service.localPracticeEvidence.unavailable, isTrue);
    expect(service.localPracticeEvidence.correct, isNull);
    expect(remote.calls, 0);
    expect(await storage.run(
        () async => (await storage.open()).getString('ipa_practice_v1')), 'bad');
    service.dispose();
  });
}
