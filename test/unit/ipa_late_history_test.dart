import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/listening/models/ipa_practice_attempt.dart';
import 'package:studydeck_ai/services/ipa_progress_service.dart';

import '../support/ipa_practice_fixtures.dart';

class _DelayedFetch extends FakeIpaRemote {
  final started = Completer<void>();
  final release = Completer<void>();
  @override
  Future<List<IpaRemoteRecord>> fetch(
      {String? attemptId, String? categoryId, int offset = 0}) async {
    final snapshot = await super
        .fetch(attemptId: attemptId, categoryId: categoryId, offset: offset);
    if (!started.isCompleted) started.complete();
    await release.future;
    return snapshot;
  }
}

IpaPracticeAttempt complete(IpaPracticeAttempt start) => start
    .answer(pair.questions.first, 'bed')
    .next()
    .answer(pair.questions.last, 'bad')
    .next();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('same-owner reopen must retain completion after late old ACK', () async {
    final scope = UserScope.forTesting()..selectForTesting('owner-a');
    final delayed = FakeIpaRemote()..gate = Completer<void>();
    final old = IpaProgressService(scope: scope, remote: delayed);
    final first = IpaPracticeAttempt.start(pair);
    await old.save(first);
    final inFlight = old.sync();
    old.dispose();
    final offline = FakeIpaRemote()..offline = true;
    final reopened = IpaProgressService(scope: scope, remote: offline);
    await reopened.load();
    final resumed = reopened.attempt(first.id)!;
    final done = resumed
        .answer(pair.questions.first, pair.questions.first.targetWord)
        .next()
        .answer(pair.questions.last, pair.questions.last.targetWord)
        .next();
    await reopened.save(done);
    final unrelated = IpaPracticeAttempt.start(pair);
    await reopened.save(unrelated);
    await reopened.sync();
    expect(reopened.localPracticeEvidence.count, 1);
    reopened.dispose();
    Future<int> receipts() async {
      final reader = IpaProgressService(scope: scope, remote: offline);
      await reader.load(synchronize: false);
      final n = reader.localPracticeEvidence.count;
      reader.dispose();
      return n;
    }

    expect(await receipts(), 1);
    delayed.gate!.complete();
    await inFlight;
    expect(await receipts(), 1,
        reason: 'old ACK must not overwrite the completed attempt');
    // The old ACK updates only its known ancestor revision. Resuming online
    // must upload the original completed attempt (not fork, duplicate or lose it).
    final online = IpaProgressService(scope: scope, remote: delayed);
    await online.load();
    await online.sync();
    expect(online.attempt(first.id)!.completed, isTrue);
    expect(online.attempt(unrelated.id), isNotNull);
    expect(online.localPracticeEvidence.count, 1);
    expect(online.statusFor(first.id), IpaSyncStatus.saved);
    expect(delayed.rows[first.id]!.attempt.completed, isTrue);
    expect(delayed.rows.length, 2);
    online.dispose();
    scope.dispose();
  });

  test('late fetch keeps newer completed zero and unrelated entries', () async {
    final scope = UserScope.forTesting()..selectForTesting('owner-a');
    final remote = _DelayedFetch();
    final first = IpaPracticeAttempt.start(pair);
    remote.rows[first.id] = IpaRemoteRecord(first, 1, newIpaPracticeId());
    final old = IpaProgressService(scope: scope, remote: remote);
    final refreshing = old.load();
    await remote.started.future;
    final writerRemote = FakeIpaRemote()
      ..rows[first.id] = remote.rows[first.id]!;
    final writer = IpaProgressService(scope: scope, remote: writerRemote);
    await writer.load();
    await writer.save(complete(first));
    final other = IpaPracticeAttempt.start(pair);
    await writer.save(other);
    await writer.sync();
    expect(writer.localPracticeEvidence.correct, 0);
    expect(writer.localPracticeEvidence.count, 1);
    remote.release.complete();
    await refreshing;
    final reader = IpaProgressService(scope: scope, remote: writerRemote);
    await reader.load(synchronize: false);
    expect(reader.attempt(first.id)!.completed, isTrue);
    expect(reader.attempt(other.id), isNotNull);
    expect(reader.localPracticeEvidence.correct, 0);
    expect(reader.localPracticeEvidence.count, 1);
    reader.dispose();
    writer.dispose();
    old.dispose();
    scope.dispose();
  });

  test('stale same-owner writes cannot replace completed or unrelated attempts',
      () async {
    final scope = UserScope.forTesting()..selectForTesting('owner-a');
    final offline = FakeIpaRemote()..offline = true;
    final a = IpaProgressService(scope: scope, remote: offline);
    final b = IpaProgressService(scope: scope, remote: offline);
    final first = IpaPracticeAttempt.start(pair);
    await a.save(first);
    await a.sync();
    await b.load(synchronize: false);
    await b.save(complete(first));
    await b.sync();
    final other = IpaPracticeAttempt.start(pair);
    await a.save(other);
    await a.sync();
    await expectLater(a.save(first), throwsStateError);
    expect(a.attempt(first.id)!.completed, isTrue);
    expect(a.attempt(other.id), isNotNull);
    expect(a.localPracticeEvidence.correct, 0);
    expect(a.localPracticeEvidence.count, 1);
    final review = IpaPracticeAttempt.start(pair,
        questionIds: const ['q1'], parentId: first.id);
    await b.save(review.answer(pair.questions.first, 'bad').next());
    await b.sync();
    expect(b.localPracticeEvidence.correct, 0);
    expect(b.localPracticeEvidence.count, 1);
    expect(b.attempt(other.id), isNotNull);
    a.dispose();
    b.dispose();
    scope.dispose();
  });

  test('old conflict cannot invalidate a newer acknowledged completion',
      () async {
    final scope = UserScope.forTesting()..selectForTesting('owner-a');
    final gate = Completer<void>();
    final remote = FakeIpaRemote()..gate = gate;
    final old = IpaProgressService(scope: scope, remote: remote);
    final first = IpaPracticeAttempt.start(pair);
    await old.save(first);
    final delayed = old.sync();
    old.dispose();
    remote.gate = null;
    final newer = IpaProgressService(scope: scope, remote: remote);
    await newer.load(synchronize: false);
    await newer.save(complete(first));
    await newer.sync();
    expect(newer.localPracticeEvidence.count, 1);
    expect(newer.statusFor(first.id), IpaSyncStatus.saved);
    gate.complete();
    await delayed;
    final reader = IpaProgressService(scope: scope, remote: remote);
    await reader.load(synchronize: false);
    expect(reader.localPracticeEvidence.correct, 0);
    expect(reader.localPracticeEvidence.count, 1);
    expect(reader.statusFor(first.id), IpaSyncStatus.saved);
    expect(remote.rows.length, 1);
    newer.dispose();
    reader.dispose();
    scope.dispose();
  });
}
