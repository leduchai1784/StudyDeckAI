import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/services/vocabulary_practice_score_repository.dart';

const cefr = VocabularyPracticeKind.cefr;
const ielts = VocabularyPracticeKind.ielts;

VocabularyPracticeScore score(String id, int correct,
        {VocabularyPracticeKind kind = cefr, int day = 1}) =>
    VocabularyPracticeScore(
      attemptId: id,
      deckId: kind == cefr ? 'A1' : 'topic',
      kind: kind,
      correct: correct,
      total: 3,
      completedAt: DateTime.utc(2026, 12, day),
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
    UserScope.instance.selectForTesting('vocab-A');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  test('meaning-choice data is separate, no answer text or official score', () {
    final valid = score('attempt', 0);
    final json = valid.toJson();
    expect(json.keys, unorderedEquals([
      'attemptId', 'deckId', 'kind', 'correct', 'total', 'completedAt', 'origin'
    ]));
    expect(json['origin'], 'local_answer_key_v1');
    expect(VocabularyPracticeScore.fromJson(json, cefr).correct, 0);
    for (final invalid in [
      {...json, 'correct': 4},
      {...json, 'total': 0},
      {...json, 'origin': 'server_exact_v1'},
      {...json, 'completedAt': 'not a date'},
      {...json, 'deckId': ''},
      {...json, 'band': 5},
    ]) {
      expect(() => VocabularyPracticeScore.fromJson(invalid, cefr),
          throwsFormatException);
    }
    expect(() => VocabularyPracticeScore.fromJson(json, ielts),
        throwsFormatException);
  });

  test('zero differs from no data, repeats idempotent, kind isolated', () async {
    final repo = VocabularyPracticeScoreRepository();
    expect((await repo.readEvidence(cefr)).correct, isNull);
    final original = score('first', 0);
    await repo.record(original);
    await repo.record(original);
    await repo.record(score('another', 2, kind: ielts));
    final evidence = await repo.readEvidence(cefr);
    expect((evidence.correct, evidence.total, evidence.count), (0, 3, 1));
    expect((await repo.readEvidence(ielts)).correct, 2);
    await expectLater(repo.record(score('first', 1)), throwsFormatException);
    expect((await repo.readEvidence(cefr)).correct, 0);
  });

  test('only latest retained 20 per kind, stale receipts do not promote', () async {
    final repo = VocabularyPracticeScoreRepository();
    for (var day = 1; day <= 22; day++) {
      await repo.record(score('attempt-$day', day % 4, day: day));
    }
    await repo.record(score('attempt-1', 1));
    final history = await repo.readHistory(cefr);
    expect(history, hasLength(20));
    expect(history.first.attemptId, 'attempt-22');
    expect(history.last.attemptId, 'attempt-3');
  });

  test('logout/re-login and account switch cannot write stale evidence',
      () async {
    final old = VocabularyPracticeScoreRepository();
    await old.record(score('old', 1));
    UserScope.instance.selectForTesting('vocab-B');
    expect((await VocabularyPracticeScoreRepository().readHistory(cefr)), isEmpty);
    expect(() => old.record(score('stale', 3)),
        throwsA(isA<UserScopeException>()));
    UserScope.instance.selectForTesting('vocab-A');
    expect(() => old.record(score('stale', 3)),
        throwsA(isA<UserScopeException>()));
    expect((await VocabularyPracticeScoreRepository().readHistory(cefr)).single.correct, 1);
    UserScope.instance.selectForTesting(null);
    final guest = VocabularyPracticeScoreRepository();
    expect(await guest.readHistory(cefr), isEmpty);
    expect(() => guest.record(score('guest', 3)),
        throwsA(isA<UserScopeException>()));
  });

  test('malformed retained receipt fails closed without backfilling or overwrite',
      () async {
    final storage = UserScopedStorage();
    const key = 'vocabulary-meaning-score-receipts:cefr:v1';
    final broken = jsonEncode([score('one', 1).toJson(), score('one', 2).toJson()]);
    await storage.run(() async =>
        (await storage.open()).setString(key, broken));
    final repo = VocabularyPracticeScoreRepository();
    expect((await repo.readEvidence(cefr)).unavailable, isTrue);
    await expectLater(repo.record(score('new', 2)), throwsFormatException);
    expect(
        await storage.run(() async => (await storage.open()).getString(key)),
        broken);
  });

  test('failed platform commit can retry same original receipt once', () async {
    final platform = SharedPreferencesStorePlatform.instance;
    final failing = _FailOnce();
    SharedPreferencesStorePlatform.instance = failing;
    addTearDown(() => SharedPreferencesStorePlatform.instance = platform);
    final repo = VocabularyPracticeScoreRepository();
    final original = score('retry', 2);
    await expectLater(repo.record(original), throwsStateError);
    expect(await repo.readHistory(cefr), isEmpty);
    await repo.record(original);
    await repo.record(original);
    final history = await repo.readHistory(cefr);
    expect(history.single.attemptId, 'retry');
    expect(history.single.correct, 2);
  });
}
