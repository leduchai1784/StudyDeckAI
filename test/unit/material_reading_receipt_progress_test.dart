import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/skills/reading/models/reading_cam15_three_pin.dart';
import 'package:studydeck_ai/features/skills/reading/models/reading_result_model.dart';
import 'package:studydeck_ai/features/skills/reading/services/reading_progress_service.dart';
import 'package:studydeck_ai/models/material_progress.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';
import 'package:studydeck_ai/services/reading_cam15_three_receipts.dart';
import 'package:studydeck_ai/services/reading_full_score_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('reading-progress-a');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  String id(int n) => '00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}';
  ReadingFullPracticeScore full(int n, int answered, int correct) =>
      ReadingFullPracticeScore.fromOutcome(
        examId: ReadingFullPracticeScore.testId,
        attemptId: id(n),
        answeredCount: answered,
        receivedAt: DateTime.utc(2026, 12, n),
        outcome: {
          'result_id': id(n),
          'score': correct,
          'total_questions': 40,
          'band_score': null,
          'score_origin': 'server_exact_v1',
        },
      );
  Cam15ThreeReceipt candidate(int n, int answered, int correct) =>
      Cam15ThreeReceipt.fromSubmit(
        id(n),
        answered,
        {
          'result_id': id(n),
          'score': correct,
          'total_questions': 40,
          'band_score': null,
          'score_origin': Cam15ThreeReceipt.origin,
          'release_sha': ReadingCam15ThreePin.releaseSha,
        },
        DateTime.utc(2026, 12, n),
      );

  Future<void> legacy(String testId, {bool answered = true}) =>
      ReadingProgressService().saveTestResult(ReadingTestResult(
        testId: testId,
        testTitle: 'Legacy fixture',
        completedAt: DateTime.utc(2026, 11, 1),
        durationSeconds: 1,
        correctCount: 0,
        totalQuestions: 40,
        bandScore: 0,
        userAnswers: answered ? {1: 'No'} : {},
      ));

  Future<RoadmapSectionProgress> reading(MaterialProgressRepository repo) async =>
      (await repo.loadRoadmapProgress())[RoadmapSection.reading];

  Future<MaterialModuleProgress> module(MaterialProgressRepository repo) async =>
      (await repo.load()).modules
          .singleWhere((module) => module.module == MaterialModule.reading);

  test('exact Cam15 receipts count distinct submitted tests, not empty or replay',
      () async {
    final repo = MaterialProgressRepository(loadIpa: false);
    final exact = ReadingFullScoreRepository();
    final three = Cam15ThreeReceipts();
    expect((await reading(repo)).completed, 0);
    await exact.record(full(1, 0, 0));
    await three.record(candidate(2, 0, 0));
    expect((await reading(repo)).completed, 0);
    expect((await module(repo)).activities, isEmpty);

    await exact.record(full(3, 9, 0));
    await exact.record(full(3, 9, 0)); // idempotent acknowledgement
    await three.record(candidate(4, 40, 8));
    await three.record(candidate(4, 40, 8));
    // A later blank submission must not erase the real historical attempt.
    await exact.record(full(5, 0, 0));
    await three.record(candidate(6, 0, 0));
    final result = await reading(repo);
    expect(result.completed, 2);
    expect(result.state, RoadmapProgressState.countOnly);
    expect(result.fraction, isNull);

    final activities = (await module(repo)).activities;
    expect(activities.map((a) => a.id).toSet(),
        {ReadingFullPracticeScore.testId, ReadingCam15ThreePin.testId});
    final four = activities.singleWhere(
        (a) => a.id == ReadingFullPracticeScore.testId);
    final third = activities.singleWhere(
        (a) => a.id == ReadingCam15ThreePin.testId);
    expect(four.done, 9);
    expect(four.total, 40);
    expect(four.status, MaterialProgressStatus.unavailable);
    expect(third.done, 40);
    expect(third.status, MaterialProgressStatus.completed);

    // A legacy result of the same exam is not a second test, nor a second
    // material row. Unrelated genuinely answered legacy tests still count.
    await legacy(ReadingFullPracticeScore.testId);
    await legacy(ReadingCam15ThreePin.testId);
    await legacy('other-test');
    await legacy('blank-legacy', answered: false);
    expect((await reading(repo)).completed, 3);
    final combined = (await module(repo)).activities;
    expect(combined.where((a) => a.id == ReadingFullPracticeScore.testId),
        hasLength(1));
    expect(combined.singleWhere((a) => a.id == ReadingFullPracticeScore.testId)
        .done, 9);

    // A subsequent partial retake never erases the completed receipt.
    await exact.record(full(7, 40, 12));
    await exact.record(full(8, 3, 0));
    await three.record(candidate(9, 5, 0));
    final retained = (await module(repo)).activities;
    final fourCompleted = retained.singleWhere(
        (a) => a.id == ReadingFullPracticeScore.testId);
    final threeCompleted = retained.singleWhere(
        (a) => a.id == ReadingCam15ThreePin.testId);
    expect(fourCompleted.status, MaterialProgressStatus.completed);
    expect(fourCompleted.done, 40);
    expect(fourCompleted.updatedAt, DateTime.utc(2026, 12, 7));
    expect(threeCompleted.status, MaterialProgressStatus.completed);
    expect(threeCompleted.done, 40);
    expect(threeCompleted.updatedAt, DateTime.utc(2026, 12, 4));
    expect((await reading(repo)).completed, 3);

    final storage = UserScopedStorage();
    final prefs = await SharedPreferences.getInstance();
    final before = prefs.getString(storage.namespace!);
    await reading(repo);
    await module(repo);
    expect(prefs.getString(storage.namespace!), before);

    UserScope.instance.selectForTesting('reading-progress-b');
    await expectLater(repo.loadRoadmapProgress(),
        throwsA(isA<UserScopeException>()));
    final other = MaterialProgressRepository(loadIpa: false);
    expect((await reading(other)).completed, 0);
    expect((await module(other)).activities, isEmpty);
  });

  test('old unknown zero is not a verified zero or a guessed partial total',
      () async {
    final storage = UserScopedStorage();
    final row = full(1, 0, 0).toJson()..remove('answeredCount');
    await storage.run(() async => (await storage.open()).setString(
        ReadingFullScoreRepository.key, jsonEncode([row])));
    final repo = MaterialProgressRepository(loadIpa: false);
    expect((await reading(repo)).state, RoadmapProgressState.readFailed);
    expect((await reading(repo)).completed, isNull);
    expect((await module(repo)).error, isNotNull);

    // An independently acknowledged answered attempt establishes the exam,
    // even while the old unknown receipt remains retained.
    await ReadingFullScoreRepository().record(full(2, 4, 0));
    expect((await reading(repo)).completed, 1);
    final four = (await module(repo)).activities.single;
    expect(four.done, 4);
    expect(four.updatedAt, DateTime.utc(2026, 12, 2));

    // An old positive score proves at least one answer, not an exact count.
    final positive = full(3, 8, 4).toJson()..remove('answeredCount');
    await storage.run(() async => (await storage.open()).setString(
        ReadingFullScoreRepository.key, jsonEncode([positive])));
    expect((await reading(repo)).completed, 1);
    final old = (await module(repo)).activities.single;
    expect(old.done, isNull);
    expect(old.fraction, isNull);
    expect(old.finished, isFalse);
  });

  test('corrupt either exact receipt source cannot report partial progress',
      () async {
    final storage = UserScopedStorage();
    final repo = MaterialProgressRepository(loadIpa: false);
    await legacy('verified-legacy');
    await ReadingFullScoreRepository().record(full(1, 9, 1));
    await Cam15ThreeReceipts().record(candidate(2, 5, 0));
    expect((await reading(repo)).completed, 3);
    for (final key in [
      ReadingFullScoreRepository.key,
      Cam15ThreeReceipts.key,
    ]) {
      final raw = await storage.run(() async {
        final prefs = await storage.open();
        final raw = prefs.getString(key)!;
        await prefs.setString(key, 'invalid');
        return raw;
      });
      final failed = await reading(repo);
      expect(failed.state, RoadmapProgressState.readFailed);
      expect(failed.completed, isNull);
      expect((await module(repo)).error, isNotNull);
      await storage.run(() async =>
          (await storage.open()).setString(key, raw));
      expect((await reading(repo)).completed, 3);
    }
  });
}
