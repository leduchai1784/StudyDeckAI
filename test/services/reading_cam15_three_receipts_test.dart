import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/services/reading_cam15_three_receipts.dart';
import 'package:studydeck_ai/services/reading_full_score_repository.dart';

const id = '01234567-1234-4567-8123-123456789abc';
const dto = <String, Object?>{
  'result_id': id,
  'score': 0,
  'total_questions': 40,
  'score_origin': 'server_exact_cam15_3_pending_v1',
  'release_sha':
      'ea9225f33a979ef3d10cb7c2533ca95ec81b7d08a03e2ec5190543ce35624f4c',
  'band_score': null,
};
Cam15ThreeReceipt make({int answered = 2, int score = 0, int day = 1}) =>
    Cam15ThreeReceipt.fromSubmit(
        id,
        answered,
        {
          ...dto,
          'score': score,
        },
        DateTime.utc(2026, 1, day));
void main() {
  late Cam15ThreeReceipts repo;
  late UserScopedStorage storage;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('a');
    repo = Cam15ThreeReceipts();
    storage = UserScopedStorage();
  });
  tearDown(() => UserScope.instance.selectForTesting(null));
  test('only exact submitted candidate receipts are accepted', () {
    for (final change in <Map<String, Object?>>[
      {'result_id': '01234567-1234-4567-8123-123456789abd'},
      {'release_sha': 'wrong'},
      {'release_sha': '49ee770d77c9e1325d4bdf6f4e8de670ebba6be742d4aad47236d8df130b0be8'},
      {'release_sha': '23aac363225eab66015b11fa0470843c1a9c8eec7b29472a276650090832d90a'},
      {'score_origin': 'server_exact_v1'},
      {'score': 1.0},
      {'score': -1},
      {'score': 3},
      {'total_questions': 39},
      {'total_questions': 40.0},
      {'band_score': 0},
      {'extra': true},
    ]) {
      expect(
        () => Cam15ThreeReceipt.fromSubmit(
            id,
            2,
            {
              ...dto,
              ...change,
            },
            DateTime.now()),
        throwsFormatException,
      );
    }
    expect(
      () => Cam15ThreeReceipt.fromSubmit(
          'invalid',
          2,
          {
            ...dto,
            'result_id': 'invalid',
          },
          DateTime.now()),
      throwsFormatException,
    );
    expect(() => make(answered: -1), throwsFormatException);
    expect(() => make(answered: 41), throwsFormatException);
    expect(make(answered: 40, score: 40).correct, 40);
  });
  test(
      'empty, true zero, first acknowledgement, conflicts, account and legacy isolation',
      () async {
    expect(await repo.read(), isEmpty);
    await ReadingFullScoreRepository().record(ReadingFullPracticeScore.fromOutcome(
      examId: ReadingFullPracticeScore.testId,
      attemptId: id,
      answeredCount: 40,
      receivedAt: DateTime.utc(2025),
      outcome: {
        'result_id': id, 'score': 31, 'total_questions': 40,
        'band_score': null, 'score_origin': 'server_exact_v1',
      },
    ));
    final legacy = await storage.run(() async =>
        (await storage.open()).getString(ReadingFullScoreRepository.key)!);
    await repo.record(make());
    await repo.record(make(day: 2));
    await expectLater(repo.record(make(score: 1)), throwsFormatException);
    await expectLater(repo.record(make(answered: 3)), throwsFormatException);
    final saved = (await repo.read()).single;
    expect(saved.correct, 0);
    expect(saved.answered, 2);
    expect(saved.receivedAt, DateTime.utc(2026));
    expect(saved.receivedAt.isUtc, isTrue);
    expect(
      await storage.run(
        () async =>
            (await storage.open()).getString(ReadingFullScoreRepository.key),
      ),
      legacy,
    );
    UserScope.instance.selectForTesting('b');
    await expectLater(repo.record(make()), throwsA(isA<UserScopeException>()));
    expect(await Cam15ThreeReceipts().read(), isEmpty);
  });
  test(
    'corrupt receipt or duplicate history cannot be replaced or displayed',
    () async {
      for (final raw in [
        'bad',
        '{}',
        jsonEncode([make(), make()]),
        jsonEncode([
          {...make().toJson(), 'receivedAt': '2026-01-01'},
        ]),
        jsonEncode([
          {
            ...make().toJson(),
            'result': {...dto, 'score_origin': 'server_exact_v1'},
          },
        ]),
      ]) {
        await storage.run(
          () async =>
              (await storage.open()).setString(Cam15ThreeReceipts.key, raw),
        );
        await expectLater(repo.read(), throwsFormatException);
        await expectLater(repo.record(make()), throwsFormatException);
      }
    },
  );
}
