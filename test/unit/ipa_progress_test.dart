import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/skills/listening/models/ipa_practice_attempt.dart';
import 'package:studydeck_ai/services/ipa_progress_service.dart';

import '../support/ipa_practice_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('answer locking, completion, snapshot and wrong-only retry', () {
    final initial = IpaPracticeAttempt.start(pair);
    expect(() => initial.next(), throwsStateError);
    final one = initial.answer(pair.questions.first, 'bed');
    expect(() => one.answer(pair.questions.first, 'bad'), throwsStateError);
    final done = one.next().answer(pair.questions.last, 'bed').next();
    expect(done.completed, isTrue);
    expect(done.correct(pair), 1);
    expect(done.missed(pair).single.id, 'q1');
    final retry = IpaPracticeAttempt.start(pair,
        questionIds: done.missed(pair).map((q) => q.id).toList(),
        parentId: done.id);
    expect(retry.id, isNot(done.id));
    expect(retry.parentId, done.id);
    expect(retry.questionIds, ['q1']);
    expect(
        IpaPracticeAttempt.fromJson(Map<String, dynamic>.from(done.toJson()))
            .correct(pair),
        1);
  });

  test('invalid cursor and unsupported cache schema rejected', () {
    final json = IpaPracticeAttempt.start(pair).toJson();
    expect(() => IpaPracticeAttempt.fromJson({...json, 'cursor': 1}),
        throwsFormatException);
    expect(() => IpaPracticeAttempt.fromJson({...json, 'schemaVersion': 2}),
        throwsFormatException);
  });

  test('per-answer offline persistence resumes selected feedback and cursor',
      () async {
    final scope = UserScope.forTesting()..selectForTesting('owner-a');
    final remote = FakeIpaRemote()..offline = true;
    final service = IpaProgressService(scope: scope, remote: remote);
    await service.load();
    final answer =
        IpaPracticeAttempt.start(pair).answer(pair.questions.first, 'bed');
    await service.save(answer);
    await service.sync();
    expect(service.statusFor(answer.id), IpaSyncStatus.error);
    service.dispose();
    final resumed = IpaProgressService(scope: scope, remote: remote);
    await resumed.load();
    expect(resumed.attempt(answer.id)!.selectedWord, 'bed');
    expect(resumed.attempt(answer.id)!.cursor, 0);
    expect(resumed.message(answer.id), contains('Chưa đồng bộ'));
    remote.offline = false;
    await resumed.refresh();
    expect(resumed.statusFor(answer.id), IpaSyncStatus.saved);
    final second = IpaProgressService(scope: scope, remote: remote);
    await second.load();
    expect(second.attempt(answer.id)!.selectedWord, 'bed');
    resumed.dispose();
    second.dispose();
    scope.dispose();
  });

  test('newer local answers survive acknowledgement for earlier payload',
      () async {
    final scope = UserScope.forTesting()..selectForTesting('owner-a');
    final remote = FakeIpaRemote()..gate = Completer<void>();
    final service = IpaProgressService(scope: scope, remote: remote);
    final first = IpaPracticeAttempt.start(pair);
    await service.save(first);
    final done = first
        .answer(pair.questions.first, 'bad')
        .next()
        .answer(pair.questions.last, 'bed')
        .next();
    await service.save(done);
    remote.gate!.complete();
    await service.sync();
    expect(remote.rows[first.id]!.attempt.completed, isTrue);
    expect(service.statusFor(first.id), IpaSyncStatus.saved);
    expect(service.attempt(first.id)!.correct(pair), 2);
    service.dispose();
    scope.dispose();
  });

  test('two-device conflict preserves both versions and explicit fork',
      () async {
    final scope = UserScope.forTesting()..selectForTesting('owner-a');
    final remote = FakeIpaRemote();
    final service = IpaProgressService(scope: scope, remote: remote);
    final initial = IpaPracticeAttempt.start(pair);
    await service.save(initial);
    await service.sync();
    final elsewhere = initial.answer(pair.questions.first, 'bad').next();
    remote.rows[initial.id] = IpaRemoteRecord(elsewhere, 2, newIpaPracticeId());
    final local = initial.answer(pair.questions.first, 'bed');
    await service.save(local);
    await service.sync();
    expect(service.statusFor(initial.id), IpaSyncStatus.conflict);
    expect(service.attempt(initial.id)!.selectedWord, 'bed');
    final fork = await service.resolveConflict(initial.id, useRemote: false);
    await service.sync();
    expect(fork, isNot(initial.id));
    expect(service.attempt(fork)!.selectedWord, 'bed');
    expect(service.attempt(initial.id)!.answers['q1'], 'bad');
    expect(remote.rows.length, 2);
    service.dispose();
    scope.dispose();
  });

  test('logout invalidates in-flight work and hides private attempts',
      () async {
    final scope = UserScope.forTesting()..selectForTesting('owner-a');
    final remote = FakeIpaRemote()..gate = Completer<void>();
    final service = IpaProgressService(scope: scope, remote: remote);
    final initial = IpaPracticeAttempt.start(pair);
    await service.save(initial);
    scope.selectForTesting('owner-b');
    remote.gate!.complete();
    await service.sync();
    expect(service.attempts, isEmpty);
    expect(service.attempt(initial.id), isNull);
    await expectLater(
        service.save(initial), throwsA(isA<UserScopeException>()));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('user:owner-b:private:v1'), isFalse);
    service.dispose();
    scope.dispose();
  });

  test('corrupt history is retained and cannot be silently overwritten',
      () async {
    final scope = UserScope.forTesting()..selectForTesting('owner-a');
    final storage = UserScopedStorage(scope: scope);
    await storage.run(() async =>
        (await storage.open()).setString('ipa_practice_v1', 'broken-fixture'));
    final service = IpaProgressService(scope: scope, remote: FakeIpaRemote());
    await service.load();
    expect(service.localError, isNotNull);
    await expectLater(
        service.save(IpaPracticeAttempt.start(pair)), throwsStateError);
    await storage.run(() async {
      expect((await storage.open()).getString('ipa_practice_v1'),
          'broken-fixture');
    });
    service.dispose();
    scope.dispose();
  });

  test('fresh device restores actual answers from Cloud records', () async {
    final scope = UserScope.forTesting()..selectForTesting('owner-a');
    final remote = FakeIpaRemote();
    final answer = IpaPracticeAttempt.start(pair)
        .answer(pair.questions.first, 'bad')
        .next();
    remote.rows[answer.id] = IpaRemoteRecord(answer, 2, newIpaPracticeId());
    final service = IpaProgressService(scope: scope, remote: remote);
    await service.load();
    expect(service.attempt(answer.id)!.cursor, 1);
    final prefs = await SharedPreferences.getInstance();
    expect(jsonDecode(prefs.getString('user:owner-a:private:v1')!)['ownerId'],
        'owner-a');
    service.dispose();
    scope.dispose();
  });
}
