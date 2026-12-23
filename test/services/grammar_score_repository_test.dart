import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/services/grammar_score_repository.dart';
import 'package:studydeck_ai/services/grammar_study_checkpoint_repository.dart';

GrammarPracticeScore score(String id, int correct, {int day = 1}) =>
    GrammarPracticeScore.fromOutcome(
        attemptId: id,
        expectedTotal: 3,
        receivedAt: DateTime.utc(2026, 12, day),
        outcome: {
          'result_id': id,
          'score': correct,
          'total_questions': 3,
          'band_score': null,
          'score_origin': 'server_exact_v1',
        });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('learner-A');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  test('only a matching server exact Grammar receipt is accepted', () {
    final valid = {
      'result_id': 'a',
      'score': 0,
      'total_questions': 3,
      'band_score': null,
      'score_origin': 'server_exact_v1',
    };
    GrammarPracticeScore parse(Map<String, dynamic> data) =>
        GrammarPracticeScore.fromOutcome(
            attemptId: 'a',
            expectedTotal: 3,
            receivedAt: DateTime.utc(2026, 12, 1),
            outcome: data);
    expect(parse(valid).correct, 0);
    for (final bad in [
      {...valid, 'result_id': 'b'},
      {...valid, 'score': 4},
      {...valid, 'total_questions': 4},
      {...valid, 'score_origin': 'legacy_client_unverified'},
      {...valid, 'band_score': 4.5},
      {...valid, 'answers': ['a']},
    ]) {
      expect(() => parse(bad), throwsFormatException);
    }
  });

  test('zero score differs from absence; duplicate retries preserve receipt',
      () async {
    final repo = GrammarScoreRepository();
    expect((await repo.readEvidence()).correct, isNull);
    await repo.record(score('attempt', 0));
    await repo.record(score('attempt', 0, day: 2));
    final result = await repo.readEvidence();
    expect(result.correct, 0);
    expect(result.total, 3);
    expect(result.count, 1);
    await expectLater(repo.record(score('attempt', 2)), throwsFormatException);
    final storage = UserScopedStorage();
    final raw = await storage.run(() async =>
        (await storage.open()).getString(GrammarScoreRepository.key));
    final entries = jsonDecode(raw!) as List;
    final row = entries.single as Map;
    expect(row.keys, unorderedEquals(
        ['attemptId', 'score', 'total', 'receivedAt', 'origin']));
    expect(row['receivedAt'], DateTime.utc(2026, 12, 1).toIso8601String());
  });

  test('latest 20 receipts capped with no stale attempt promotion', () async {
    final repo = GrammarScoreRepository();
    for (var i = 1; i <= 22; i++) {
      await repo.record(score('attempt-$i', i % 4, day: i));
    }
    await repo.record(score('attempt-1', 1, day: 1));
    final evidence = await repo.readEvidence();
    expect(evidence.count, 20);
    expect(evidence.correct, 2);
  });

  test('stale account and same-account re-login lease cannot write', () async {
    final old = GrammarScoreRepository();
    await old.record(score('first', 2));
    UserScope.instance.selectForTesting('learner-B');
    expect((await GrammarScoreRepository().readEvidence()).correct, isNull);
    expect(() => old.record(score('late', 3)), throwsA(isA<UserScopeException>()));
    UserScope.instance.selectForTesting('learner-A');
    expect(() => old.record(score('late', 3)), throwsA(isA<UserScopeException>()));
    final fresh = GrammarScoreRepository();
    expect((await fresh.readEvidence()).correct, 2);
    expect((await fresh.readEvidence()).count, 1);
  });

  test('old submitted drafts are not backfilled; corrupt receipts fail closed',
      () async {
    final storage = UserScopedStorage();
    await storage.run(() async {
      final prefs = await storage.open();
      await prefs.setString(GrammarStudyCheckpointRepository.draftKey('lesson'),
          jsonEncode({'section': {'submitted': true, 'attemptId': 'old',
            'answers': {'0': 0}, 'finished': true}}));
    });
    final repo = GrammarScoreRepository();
    expect((await repo.readEvidence()).correct, isNull);
    await storage.run(() async {
      await (await storage.open()).setString(GrammarScoreRepository.key, 'broken');
    });
    expect((await repo.readEvidence()).unavailable, isTrue);
    await expectLater(repo.record(score('new', 3)), throwsFormatException);
    expect(await storage.run(() async =>
        (await storage.open()).getString(GrammarScoreRepository.key)), 'broken');
  });
}
