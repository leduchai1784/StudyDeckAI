import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/services/reading_full_score_repository.dart';

String id(int value) =>
    '00000000-0000-4000-8000-${value.toString().padLeft(12, '0')}';

Map<String, dynamic> outcome(String attempt, int correct) => {
      'result_id': attempt,
      'score': correct,
      'total_questions': 40,
      'band_score': null,
      'score_origin': 'server_exact_v1',
    };

ReadingFullPracticeScore score(int i, int correct, {int day = 1, int answered = 40}) =>
    ReadingFullPracticeScore.fromOutcome(
        examId: ReadingFullPracticeScore.testId,
        attemptId: id(i),
        answeredCount: answered,
        receivedAt: DateTime.utc(2026, 12, day),
        outcome: outcome(id(i), correct));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('learner-A');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  test('receipt is bound to exact exam and server attempt, not client/band', () {
    final valid = outcome(id(1), 0);
    ReadingFullPracticeScore parse(Map<String, dynamic> data,
            {String exam = 'cam-15-4',
            String? attempt,
            int answered = 0}) =>
        ReadingFullPracticeScore.fromOutcome(
            examId: exam,
            attemptId: attempt ?? id(1),
            answeredCount: answered,
            receivedAt: DateTime.utc(2026, 12, 1),
            outcome: data);
    expect(parse(valid).correct, 0);
    expect(parse(valid).answeredCount, 0);
    expect(() => parse(valid, exam: 'cam-15-3'), throwsFormatException);
    expect(() => parse(valid, answered: 41), throwsFormatException);
    expect(() => parse(valid, answered: -1), throwsFormatException);
    expect(() => parse(outcome('not-a-uuid', 0), attempt: 'not-a-uuid'),
        throwsFormatException);
    for (final bad in [
      {...valid, 'result_id': id(2)},
      {...valid, 'score': 1},
      {...valid, 'score': -1},
      {...valid, 'total_questions': 39},
      {...valid, 'score_origin': 'legacy_client_unverified'},
      {...valid, 'band_score': 7.0},
      {...valid, 'answer': 'fixture'},
    ]) {
      expect(() => parse(bad), throwsFormatException);
    }
  });

  test('zero score distinct from none and retries preserve original receipt',
      () async {
    final repo = ReadingFullScoreRepository();
    expect((await repo.readEvidence()).correct, isNull);
    await repo.record(score(1, 0));
    await repo.record(score(1, 0, day: 2));
    final evidence = await repo.readEvidence();
    expect(evidence.correct, 0);
    expect(evidence.total, 40);
    expect(evidence.count, 1);
    expect((await repo.readReceipts()).single.receivedAt,
        DateTime.utc(2026, 12, 1));
    await expectLater(repo.record(score(1, 1)), throwsFormatException);
    await expectLater(repo.record(score(1, 0, answered: 2)), throwsFormatException);
    expect((await repo.readReceipts()).single.answeredCount, 40);
    final storage = UserScopedStorage();
    final raw = await storage.run(() async =>
        (await storage.open()).getString(ReadingFullScoreRepository.key));
    final row = (jsonDecode(raw!) as List).single as Map;
    expect(row.keys, unorderedEquals(['attemptId', 'testId', 'releaseId',
      'score', 'total', 'receivedAt', 'origin', 'answeredCount']));
    expect(row['testId'], 'cam-15-4');
    expect(row['releaseId'], ReadingFullPracticeScore.releaseId);
    expect(row['origin'], 'server_exact_v1');
    expect(row['answeredCount'], 40);
  });

  test('legacy seven fields stay visible but never gain a frozen answer count',
      () async {
    final repo = ReadingFullScoreRepository();
    final raw = score(1, 3, answered: 5).toJson()..remove('answeredCount');
    final legacy = ReadingFullPracticeScore.fromJson(raw);
    expect(legacy.answeredCount, isNull);
    expect(legacy.toJson(), raw);
    await repo.record(legacy);
    await repo.record(score(1, 3, day: 2, answered: 5));
    final saved = (await repo.readReceipts()).single;
    expect(saved.correct, 3);
    expect(saved.answeredCount, isNull);
    expect(saved.receivedAt, DateTime.utc(2026, 12, 1));
    expect((await repo.readEvidence()).correct, 3);
    for (final invalid in [null, -1, 2, 41, 5.0, '5']) {
      expect(() => ReadingFullPracticeScore.fromJson({
        ...raw, 'answeredCount': invalid,
      }), throwsFormatException);
    }
    final exact = ReadingFullPracticeScore.fromJson({
      ...raw, 'answeredCount': 5,
    });
    expect(exact.answeredCount, 5);
  });

  test('latest 20 bounded; stale duplicate does not replace newer evidence',
      () async {
    final repo = ReadingFullScoreRepository();
    for (var i = 1; i <= 22; i++) {
      await repo.record(score(i, i, day: i));
    }
    await repo.record(score(1, 1, day: 1));
    final evidence = await repo.readEvidence();
    expect(evidence.count, 20);
    expect(evidence.correct, 22);
  });

  test('account boundary A B A discards stale write leases', () async {
    final old = ReadingFullScoreRepository();
    await old.record(score(1, 9));
    UserScope.instance.selectForTesting('learner-B');
    expect((await ReadingFullScoreRepository().readEvidence()).correct, isNull);
    expect(() => old.record(score(2, 2)), throwsA(isA<UserScopeException>()));
    UserScope.instance.selectForTesting('learner-A');
    expect(() => old.record(score(2, 2)), throwsA(isA<UserScopeException>()));
    final fresh = ReadingFullScoreRepository();
    expect((await fresh.readEvidence()).correct, 9);
    expect((await fresh.readEvidence()).count, 1);
  });

  test('old attempts not backfilled; corrupt local receipts fail closed',
      () async {
    final storage = UserScopedStorage();
    await storage.run(() async {
      final prefs = await storage.open();
      await prefs.setString('legacy-reading-fixture', '{"score":40}');
    });
    final repo = ReadingFullScoreRepository();
    expect((await repo.readEvidence()).correct, isNull);
    await storage.run(() async {
      await (await storage.open()).setString(
          ReadingFullScoreRepository.key, 'broken');
    });
    expect((await repo.readEvidence()).unavailable, isTrue);
    await expectLater(repo.record(score(1, 40)), throwsFormatException);
    expect(await storage.run(() async =>
        (await storage.open()).getString(ReadingFullScoreRepository.key)),
        'broken');
  });
}
