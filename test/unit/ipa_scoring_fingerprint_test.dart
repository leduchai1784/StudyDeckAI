import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_model.dart';
import 'package:studydeck_ai/features/skills/listening/models/ipa_practice_attempt.dart';
import 'package:studydeck_ai/services/ipa_progress_service.dart';
import 'package:studydeck_ai/services/ipa_scoring_fingerprint.dart';

import '../support/ipa_evidence_fixtures.dart' as evidence;
import '../support/ipa_practice_fixtures.dart';

String? fingerprint(IpaPracticeAttempt attempt,
        {IpaMinimalPairCategory source = pair,
        String locale = 'en-US',
        double rate = .48,
        bool web = false}) =>
    ipaScoringContentFingerprint(source, attempt,
        locale: locale, rate: rate, browserTts: web);

IpaMinimalPairCategory withQuestions(List<IpaQuestion> questions,
        {int? total}) =>
    IpaMinimalPairCategory(
      id: pair.id,
      soundPairTitle: pair.soundPairTitle,
      wordPairLabel: pair.wordPairLabel,
      description: pair.description,
      declaredTotalQuestions: total,
      questions: questions,
    );

Future<IpaPracticeAttempt> finish(
    IpaProgressService service, IpaPracticeAttempt first, String? hash) async {
  var attempt = first;
  for (final question in pair.questions) {
    attempt = attempt.answer(question, question.targetWord);
    await service.save(attempt, contentFingerprint: hash);
    attempt = attempt.next();
    await service.save(attempt, contentFingerprint: hash);
  }
  await service.sync();
  return attempt;
}

class _LostAck extends FakeIpaRemote {
  bool drop = true;
  @override
  Future<IpaRemoteRecord> save(IpaPracticeAttempt attempt,
      {required int expectedRevision, required String operationId}) async {
    final committed = await super.save(attempt,
        expectedRevision: expectedRevision, operationId: operationId);
    if (drop) throw StateError('Lost acknowledgement fixture');
    return committed;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('fingerprint binds full ordered choices, IPA and TTS representation', () {
    final start = IpaPracticeAttempt.start(pair);
    final hash = fingerprint(start);
    expect(isIpaScoringFingerprint(hash), isTrue);
    expect(fingerprint(IpaPracticeAttempt.start(pair)), hash);
    expect(fingerprint(start, locale: 'en-GB'), isNot(hash));
    expect(fingerprint(start, rate: .61), isNot(hash));
    expect(fingerprint(start, web: true), isNot(hash));
    expect(fingerprint(start, locale: 'fr-FR'), isNull);
    expect(fingerprint(start, rate: double.nan), isNull);
    final changedDistractor = withQuestions([
      const IpaQuestion(
        id: 'q1', wordA: 'bad', ipaA: '/bæd/',
        wordB: 'bade', ipaB: '/beɪd/', targetWord: 'bad',
      ),
      pair.questions.last,
    ]);
    // The old target-only match is insufficient.
    expect(start.matches(changedDistractor), isTrue);
    expect(fingerprint(start, source: changedDistractor), isNot(hash));
    final changedIpa = withQuestions([
      const IpaQuestion(
        id: 'q1', wordA: 'bad', ipaA: '/bɑːd/',
        wordB: 'bed', ipaB: '/bed/', targetWord: 'bad',
      ),
      pair.questions.last,
    ]);
    expect(fingerprint(start, source: changedIpa), isNot(hash));
    expect(fingerprint(start, source: withQuestions(pair.questions.reversed.toList())),
        isNull);
    expect(fingerprint(start, source: withQuestions(pair.questions, total: 3)),
        isNull);
    expect(fingerprint(start, source: withQuestions([pair.questions.first])),
        isNull);
    expect(fingerprint(start,
        source: withQuestions([pair.questions.first, pair.questions.first])),
        isNull);
    expect(fingerprint(IpaPracticeAttempt.start(pair, parentId: start.id)),
        isNull);
    expect(isIpaScoringFingerprint('${List.filled(64, 'a').join()}\n'),
        isFalse);
  });

  test('only completed originals expose identity; history survives reload and owner changes',
      () async {
    final scope = UserScope.forTesting()..selectForTesting('owner-a');
    final remote = FakeIpaRemote()..offline = true;
    final service = IpaProgressService(scope: scope, remote: remote);
    final first = IpaPracticeAttempt.start(pair);
    final hash = fingerprint(first)!;
    await service.save(first, contentFingerprint: hash);
    expect(service.localExactPracticeHistory, isEmpty);
    expect(service.localPracticeHistory, isEmpty);
    final done = await finish(service, first, hash);
    final receipt = service.localExactPracticeHistory.single;
    expect(receipt.attemptId, done.id);
    expect(receipt.correct, 2);
    expect(receipt.total, 2);
    expect(receipt.completedAt, done.completedAt);
    expect(receipt.matchesPair(pair,
        locale: 'en-US', rate: .48, browserTts: false), isTrue);
    expect(receipt.matchesPair(pair,
        locale: 'en-US', rate: .48, browserTts: true), isFalse);
    expect(receipt.matchesPair(pair,
        locale: 'en-GB', rate: .48, browserTts: false), isFalse);

    // Even a caller passing a prior hash cannot upgrade a child review.
    var child = IpaPracticeAttempt.start(pair,
        questionIds: const ['q1'], parentId: done.id);
    await service.save(child, contentFingerprint: hash);
    child = child.answer(pair.questions.first, 'bad');
    await service.save(child, contentFingerprint: hash);
    await service.save(child.next(), contentFingerprint: hash);
    await service.sync();
    expect(service.localExactPracticeHistory.single.attemptId, done.id);
    expect(service.localPracticeHistory, hasLength(1));
    final storage = UserScopedStorage(scope: scope);
    final raw = await storage.run(
        () async => (await storage.open()).getString('ipa_practice_v1'));
    final rows = (jsonDecode(raw!) as Map)['attempts'] as List;
    final original = rows.singleWhere((row) => row['state']['id'] == first.id);
    expect(original['content_fingerprint'], hash);
    expect((original['state'] as Map).containsKey('content_fingerprint'), isFalse);
    for (final row in rows.where((row) => row['state']['id'] == child.id)) {
      expect((row as Map).containsKey('content_fingerprint'), isFalse);
    }

    final reload = IpaProgressService(scope: scope, remote: remote);
    await reload.load(synchronize: false);
    expect(reload.localExactPracticeHistory.single.contentFingerprint, hash);
    expect(reload.localExactPracticeHistory.clear, throwsUnsupportedError);
    scope.selectForTesting('owner-b');
    expect(receipt.matchesPair(pair,
        locale: 'en-US', rate: .48, browserTts: false), isFalse);
    expect(() => receipt.correct, throwsA(isA<UserScopeException>()));
    expect(() => receipt.contentFingerprint, throwsA(isA<UserScopeException>()));
    expect(service.localExactPracticeHistory, isEmpty);
    expect(reload.localExactPracticeHistory, isEmpty);
    final other = IpaProgressService(scope: scope, remote: remote);
    await other.load(synchronize: false);
    expect(other.localExactPracticeHistory, isEmpty);
    scope.selectForTesting('owner-a');
    expect(receipt.matchesPair(pair,
        locale: 'en-US', rate: .48, browserTts: false), isFalse);
    expect(reload.localExactPracticeHistory, isEmpty);
    final returned = IpaProgressService(scope: scope, remote: remote);
    await returned.load(synchronize: false);
    expect(returned.localExactPracticeHistory.single.attemptId, done.id);
    service.dispose();
    reload.dispose();
    other.dispose();
    returned.dispose();
    scope.dispose();
  });

  test('legacy, missing identity and bulk extensions never gain exact history',
      () async {
    final scope = UserScope.forTesting()..selectForTesting('owner-a');
    final service =
        IpaProgressService(scope: scope, remote: FakeIpaRemote()..offline = true);
    final legacy = IpaPracticeAttempt.start(pair);
    await service.save(legacy);
    await finish(service, legacy, fingerprint(legacy));

    final lost = IpaPracticeAttempt.start(pair);
    final hash = fingerprint(lost)!;
    await service.save(lost, contentFingerprint: hash);
    var changed = lost.answer(pair.questions.first, 'bad');
    // Missing playback proof or representation drift is permanent.
    await service.save(changed, contentFingerprint: null);
    changed = changed.next();
    await service.save(changed, contentFingerprint: hash);
    changed = changed.answer(pair.questions.last, 'bed');
    await service.save(changed, contentFingerprint: hash);
    await service.save(changed.next(), contentFingerprint: hash);

    final bulk = IpaPracticeAttempt.start(pair);
    await service.save(bulk, contentFingerprint: fingerprint(bulk));
    final done = bulk.answer(pair.questions.first, 'bad').next()
        .answer(pair.questions.last, 'bed').next();
    await service.save(done, contentFingerprint: fingerprint(bulk));
    await service.sync();
    expect(service.localPracticeHistory, hasLength(3));
    expect(service.localExactPracticeHistory, isEmpty);
    service.dispose();
    scope.dispose();
  });

  test('lost own acknowledgement retains local metadata; a fresh device cannot inherit it',
      () async {
    final scope = UserScope.forTesting()..selectForTesting('owner-a');
    final remote = _LostAck();
    final service = IpaProgressService(scope: scope, remote: remote);
    final first = IpaPracticeAttempt.start(pair);
    final hash = fingerprint(first)!;
    await service.save(first, contentFingerprint: hash);
    await service.sync();
    expect(service.localExactPracticeHistory, isEmpty);
    expect(remote.rows[first.id]!.revision, 1);
    remote.drop = false;
    await service.refresh();
    final done = await finish(service, first, hash);
    expect(service.localExactPracticeHistory.single.attemptId, done.id);
    expect(remote.rows[done.id]!.attempt.completed, isTrue);
    expect(remote.rows[done.id]!.attempt.toJson().containsKey('content_fingerprint'),
        isFalse);
    service.dispose();
    scope.dispose();

    SharedPreferences.setMockInitialValues({});
    final freshScope = UserScope.forTesting()..selectForTesting('owner-a');
    final fresh = IpaProgressService(scope: freshScope, remote: remote);
    await fresh.load();
    expect(fresh.localPracticeHistory, hasLength(1));
    expect(fresh.localExactPracticeHistory, isEmpty);
    fresh.dispose();
    freshScope.dispose();
  });

  test('remote advancement cannot certify local exact input', () async {
    final scope = UserScope.forTesting()..selectForTesting('owner-a');
    final remote = FakeIpaRemote();
    final service = IpaProgressService(scope: scope, remote: remote);
    final first = IpaPracticeAttempt.start(pair);
    final hash = fingerprint(first)!;
    await service.save(first, contentFingerprint: hash);
    await service.sync();
    final remoteAnswer = first.answer(pair.questions.first, 'bad').next();
    remote.rows[first.id] = IpaRemoteRecord(remoteAnswer, 2, newIpaPracticeId());
    await service.refresh();
    final second = service.attempt(first.id)!
        .answer(pair.questions.last, 'bed');
    await service.save(second, contentFingerprint: hash);
    await service.save(second.next(), contentFingerprint: hash);
    await service.sync();
    expect(service.localPracticeHistory.single.correct, 2);
    expect(service.localExactPracticeHistory, isEmpty);
    service.dispose();
    scope.dispose();
  });

  test('late old ACK preserves the newer exact local completion without creating a new one',
      () async {
    final scope = UserScope.forTesting()..selectForTesting('owner-a');
    final delayed = FakeIpaRemote()..gate = Completer<void>();
    final old = IpaProgressService(scope: scope, remote: delayed);
    final first = IpaPracticeAttempt.start(pair);
    final hash = fingerprint(first)!;
    await old.save(first, contentFingerprint: hash);
    final inFlight = old.sync();
    old.dispose();

    final reopened = IpaProgressService(
        scope: scope, remote: FakeIpaRemote()..offline = true);
    await reopened.load(synchronize: false);
    final done = await finish(reopened, reopened.attempt(first.id)!, hash);
    expect(reopened.localExactPracticeHistory.single.contentFingerprint, hash);
    reopened.dispose();

    delayed.gate!.complete();
    await inFlight;
    final online = IpaProgressService(scope: scope, remote: delayed);
    await online.load();
    await online.sync();
    expect(online.localPracticeHistory, hasLength(1));
    expect(online.localExactPracticeHistory.single.attemptId, done.id);
    expect(online.localExactPracticeHistory.single.contentFingerprint, hash);
    expect(delayed.rows[first.id]!.attempt.completed, isTrue);
    online.dispose();
    scope.dispose();
  });

  test('malformed and conflicted metadata remains ordinary history only',
      () async {
    final scope = UserScope.forTesting()..selectForTesting('owner-a');
    final malformed = evidence.attempt('malformed', 1);
    final duplicate = evidence.attempt('duplicate', 2);
    final fork1 = evidence.attempt('fork1', 3);
    final fork2 = evidence.attempt('fork2', 3);
    final conflict = evidence.attempt('conflict', 4);
    final hash = fingerprint(duplicate)!;
    final storage = UserScopedStorage(scope: scope);
    final rows = [
      {...evidence.entry(malformed), 'content_fingerprint': '$hash\n'},
      {...evidence.entry(duplicate), 'content_fingerprint': hash},
      {...evidence.entry(duplicate), 'content_fingerprint': hash},
      {...evidence.entry(fork1), 'content_fingerprint': hash},
      {...evidence.entry(fork2), 'content_fingerprint': hash},
      {...evidence.entry(conflict, conflict: true), 'content_fingerprint': hash},
    ];
    await storage.run(() async => (await storage.open()).setString(
        'ipa_practice_v1', jsonEncode({'version': 1, 'attempts': rows})));
    final service = IpaProgressService(scope: scope, remote: FakeIpaRemote());
    await service.load(synchronize: false);
    expect(service.localError, isNull);
    expect(service.localPracticeHistory, hasLength(2));
    expect(service.localExactPracticeHistory, isEmpty);
    service.dispose();
    scope.dispose();
  });
}
