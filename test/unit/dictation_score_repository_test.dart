import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_model.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_practice_evidence.dart';
import 'package:studydeck_ai/services/dictation_score_repository.dart';

const exercise = DictationExercise(
  id: 'robots',
  title: 'Robots',
  bandLevel: '',
  sourceTopic: '',
  durationMinutes: 1,
  sentences: [
    DictationSentence(sentenceNumber: 1, targetText: 'Robots assist humans.'),
    DictationSentence(sentenceNumber: 2, targetText: 'People build robots.'),
  ],
);

DictationPracticeScore score(String id, {int exact = 0, int day = 1}) =>
    DictationPracticeScore(
      attemptId: id,
      exerciseId: exercise.id,
      exactCount: exact,
      checkedCount: 1,
      totalCount: 2,
      wordMatchRatio: exact == 0 ? 0 : 1,
      completedAt: DateTime.utc(2026, 12, day),
    );

DictationExercise withSentences(List<DictationSentence> sentences,
        {String id = 'robots', int? declaredTotal}) =>
    DictationExercise(
      id: id,
      title: exercise.title,
      bandLevel: exercise.bandLevel,
      sourceTopic: exercise.sourceTopic,
      durationMinutes: exercise.durationMinutes,
      declaredTotalSentences: declaredTotal,
      sentences: sentences,
    );

class _FailOnce extends InMemorySharedPreferencesStore {
  _FailOnce() : super.empty();
  bool fail = true;

  @override
  Future<bool> setValue(String type, String key, Object value) async {
    if (fail) {
      fail = false;
      return false;
    }
    return super.setValue(type, key, value);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('dictation-A');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  test('no check means no receipt; actual zero and partial coverage differ',
      () async {
    final evidence = DictationPracticeEvidence();
    expect(DictationPracticeScore.fromEvidence(exercise, evidence), isNull);
    evidence.checked(0, 'unrelated');
    final receipt = DictationPracticeScore.fromEvidence(exercise, evidence)!;
    expect((receipt.wordMatchRatio, receipt.exactCount, receipt.checkedCount,
        receipt.totalCount), (0.0, 0, 1, 2));
    await DictationScoreRepository().record(receipt);
    final history = await DictationScoreRepository().readHistory();
    expect(history.single.wordMatchPercent, 0);
  });

  test('copy/reveal/changed answers do not replace original word match', () {
    final evidence = DictationPracticeEvidence();
    evidence.checked(0, 'Robots');
    evidence.revealed(0);
    expect(evidence.checked(0, 'Robots assist humans.'), isFalse);
    evidence.revealed(1);
    expect(evidence.checked(1, 'People build robots.'), isFalse);
    final first = DictationPracticeScore.fromEvidence(exercise, evidence)!;
    expect(first.wordMatchPercent, 33);
    expect(first.exactCount, 0);
    expect(first.checkedCount, 1);
    expect(first.totalCount, 2);
    expect(first.toJson().keys, unorderedEquals([
      'attemptId', 'exerciseId', 'exactCount', 'checkedCount',
      'totalCount', 'wordMatchRatio', 'completedAt', 'origin', 'contentFingerprint'
    ]));
  });

  test('receipt validation rejects invalid coverage or fabricated band', () {
    final json = score('first').toJson();
    for (final bad in [
      {...json, 'checkedCount': 0},
      {...json, 'exactCount': 2},
      {...json, 'wordMatchRatio': 1.1},
      {...json, 'totalCount': 0},
      {...json, 'origin': 'server_exact_v1'},
      {...json, 'completedAt': 'invalid'},
      {...json, 'bandScore': 7},
      {...json, 'contentFingerprint': null},
      {...json, 'contentFingerprint': 'not-a-sha'},
      {...json, 'contentFingerprint': List.filled(64, 'A').join()},
      {...json, 'contentFingerprint': "${List.filled(64, 'a').join()}\n"},
    ]) {
      expect(() => DictationPracticeScore.fromJson(bad), throwsFormatException);
    }
  });

  test('snapshot digest is deterministic and binds ordered scoring content',
      () async {
    const expected =
        '4d37c5a0ac4b38cf608588b9d71db8fdfd5dcae71000293988f2adfae839f40d';
    expect(dictationExerciseFingerprint(exercise), expected);
    final evidence = DictationPracticeEvidence()..checked(0, 'unrelated');
    final receipt = DictationPracticeScore.fromEvidence(exercise, evidence)!;
    expect(receipt.contentFingerprint, expected);
    expect(receipt.hasExactExercise, isTrue);
    expect(receipt.matchesExercise(exercise), isTrue);
    final encoded = jsonEncode(receipt.toJson());
    expect(encoded, isNot(contains(exercise.sentences.first.targetText)));
    expect(encoded, isNot(contains('unrelated')));
    final repo = DictationScoreRepository();
    await repo.record(receipt);
    await repo.record(receipt);
    expect((await repo.readHistory()).single.matchesExercise(exercise), isTrue);
    for (final changed in [
      withSentences(exercise.sentences, id: 'other'),
      withSentences(exercise.sentences.reversed.toList()),
      withSentences([
        const DictationSentence(sentenceNumber: 1, targetText: 'Changed text.'),
        exercise.sentences.last,
      ]),
      withSentences([
        const DictationSentence(
          sentenceNumber: 3,
          targetText: 'Robots assist humans.',
        ),
        exercise.sentences.last,
      ]),
      withSentences([
        const DictationSentence(
          sentenceNumber: 1,
          targetText: 'Robots assist humans.',
          timeStart: 1,
          timeEnd: 2,
        ),
        exercise.sentences.last,
      ]),
    ]) {
      expect(receipt.matchesExercise(changed), isFalse);
      expect(dictationExerciseFingerprint(changed), isNot(expected));
    }
    final forged = DictationPracticeScore.fromJson({
      ...receipt.toJson(),
      'contentFingerprint': List.filled(64, '0').join(),
    });
    await expectLater(repo.record(forged), throwsFormatException);
    expect((await repo.readHistory()).single.contentFingerprint, expected);
  });

  test('legacy scores remain history and are never backfilled as exact', () async {
    final repo = DictationScoreRepository();
    final old = score('old');
    await repo.record(old);
    final legacy = (await repo.readHistory()).single;
    expect(legacy.toJson().length, 8);
    expect(legacy.hasExactExercise, isFalse);
    expect(legacy.matchesExercise(exercise), isFalse);
    final retrofit = DictationPracticeScore.fromJson({
      ...legacy.toJson(),
      'contentFingerprint': dictationExerciseFingerprint(exercise),
    });
    await expectLater(repo.record(retrofit), throwsFormatException);
    final evidence = DictationPracticeEvidence()..checked(0, 'Robots');
    final exact = DictationPracticeScore.fromEvidence(exercise, evidence)!;
    await repo.record(exact);
    final both = await repo.readHistory();
    expect(both, hasLength(2));
    expect(both.where((row) => row.matchesExercise(exercise)).single.attemptId,
        exact.attemptId);
    expect(both.where((row) => !row.hasExactExercise).single.attemptId, 'old');
  });

  test('incomplete, duplicate or unsafe content stays unidentifiable', () {
    for (final invalid in [
      withSentences(exercise.sentences, declaredTotal: 3),
      withSentences([exercise.sentences.first, exercise.sentences.first]),
      withSentences([
        const DictationSentence(sentenceNumber: 1, targetText: ' '),
        exercise.sentences.last,
      ]),
      withSentences([
        const DictationSentence(
          sentenceNumber: 1,
          targetText: 'Robots assist humans.',
          timeStart: 4,
          timeEnd: 2,
        ),
        exercise.sentences.last,
      ]),
    ]) {
      expect(dictationExerciseFingerprint(invalid), isNull);
    }
    for (final url in [
      'https://fixture.supabase.co/storage/v1/object/sign/audio/a.mp3?token=fixture',
      'https://fixture.supabase.co/storage/v1/object/public/audio/a.mp3?token=fixture',
      'https://user:pass@fixture.supabase.co/storage/v1/object/public/audio/a.mp3',
      'https://fixture.supabase.co/storage/v1/object/public/audio/a.mp3#fixture',
      'https://example.invalid/temporary/audio.mp3',
    ]) {
      final media = withSentences([
        DictationSentence(
          sentenceNumber: 1,
          targetText: 'Robots assist humans.',
          audioUrl: url,
        ),
        exercise.sentences.last,
      ]);
      expect(dictationExerciseFingerprint(media), isNull);
      final evidence = DictationPracticeEvidence()..checked(0, 'Robots');
      final receipt = DictationPracticeScore.fromEvidence(media, evidence)!;
      expect(receipt.hasExactExercise, isFalse);
      expect(receipt.checkedCount, 1);
      expect(receipt.toJson().length, 8);
    }
  });

  test('explicit stable public media affects identity, not raw stored data', () {
    DictationExercise media(String path) => withSentences([
          DictationSentence(
            sentenceNumber: 1,
            targetText: 'Robots assist humans.',
            audioUrl: 'https://fixture.supabase.co/storage/v1/object/public/audio/$path',
          ),
          exercise.sentences.last,
        ]);
    final first = media('a.mp3');
    final evidence = DictationPracticeEvidence()..checked(0, 'Robots');
    final receipt = DictationPracticeScore.fromEvidence(first, evidence)!;
    expect(receipt.hasExactExercise, isTrue);
    expect(receipt.matchesExercise(media('a.mp3')), isTrue);
    expect(receipt.matchesExercise(media('b.mp3')), isFalse);
    expect(jsonEncode(receipt.toJson()), isNot(contains('fixture.supabase.co')));
  });

  test('immutable duplicate, conflict and capped history', () async {
    final repo = DictationScoreRepository();
    final first = score('first');
    await repo.record(first);
    await repo.record(first);
    expect(await repo.readHistory(), hasLength(1));
    await expectLater(repo.record(score('first', exact: 1)), throwsFormatException);
    for (var day = 2; day <= 22; day++) {
      await repo.record(score('attempt-$day', day: day));
    }
    await repo.record(first);
    final history = await repo.readHistory();
    expect(history, hasLength(20));
    expect(history.first.attemptId, 'attempt-22');
    expect(history.last.attemptId, 'attempt-3');
  });

  test('corrupt data is not overwritten', () async {
    final storage = UserScopedStorage();
    final bad = jsonEncode([score('dup').toJson(), score('dup').toJson()]);
    await storage.run(() async =>
        (await storage.open()).setString(DictationScoreRepository.key, bad));
    final repo = DictationScoreRepository();
    await expectLater(repo.readHistory(), throwsFormatException);
    await expectLater(repo.record(score('new')), throwsFormatException);
    expect(await storage.run(() async =>
        (await storage.open()).getString(DictationScoreRepository.key)), bad);
  });

  test('account switch, same-owner re-login, guest write denial', () async {
    final old = DictationScoreRepository();
    await old.record(score('first'));
    UserScope.instance.selectForTesting('dictation-B');
    expect(await DictationScoreRepository().readHistory(), isEmpty);
    expect(() => old.record(score('late')), throwsA(isA<UserScopeException>()));
    UserScope.instance.selectForTesting('dictation-A');
    expect(() => old.record(score('late')), throwsA(isA<UserScopeException>()));
    expect((await DictationScoreRepository().readHistory()).single.attemptId, 'first');
    UserScope.instance.selectForTesting(null);
    final guest = DictationScoreRepository();
    expect(await guest.readHistory(), isEmpty);
    expect(() => guest.record(score('guest')), throwsA(isA<UserScopeException>()));
  });

  test('failed storage commit retries same receipt; no speculative score', () async {
    final platform = SharedPreferencesStorePlatform.instance;
    SharedPreferencesStorePlatform.instance = _FailOnce();
    addTearDown(() => SharedPreferencesStorePlatform.instance = platform);
    final repo = DictationScoreRepository();
    final receipt = score('retry');
    await expectLater(repo.record(receipt), throwsStateError);
    expect(await repo.readHistory(), isEmpty);
    await repo.record(receipt);
    await repo.record(receipt);
    expect((await repo.readHistory()).single.attemptId, 'retry');
  });
}
