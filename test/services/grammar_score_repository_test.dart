import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/grammar/models/grammar_lesson_model.dart';
import 'package:studydeck_ai/services/grammar_score_repository.dart';
import 'package:studydeck_ai/services/grammar_study_checkpoint_repository.dart';

GrammarPracticeScore score(String id, int correct,
        {int day = 1, String? lesson, String? section, String? fingerprint}) =>
    GrammarPracticeScore.fromOutcome(
        attemptId: id,
        expectedTotal: 3,
        receivedAt: DateTime.utc(2026, 12, day),
        lessonId: lesson,
        subtopicId: section,
        contentFingerprint: fingerprint,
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

  test('receipt lookup is exact by attempt and account, no identity promotion',
      () async {
    final repo = GrammarScoreRepository();
    final hash = List.filled(64, 'a').join();
    await repo.record(score('legacy', 0));
    await repo.record(score('exact', 2, lesson: 'lesson-a', section: 'part',
        fingerprint: hash));
    expect(await repo.readReceiptForAttempt('missing'), isNull);
    final legacy = (await repo.readReceiptForAttempt('legacy'))!;
    expect(legacy.hasExactSection, isFalse);
    expect(legacy.correct, 0);
    final exact = (await repo.readReceiptForAttempt('exact'))!;
    expect(exact.contentFingerprint, hash);
    expect(exact.correct, 2);
    UserScope.instance.selectForTesting('learner-B');
    expect(await GrammarScoreRepository().readReceiptForAttempt('exact'), isNull);
    await expectLater(repo.readReceiptForAttempt('exact'),
        throwsA(isA<UserScopeException>()));
  });

  test('latest 20 receipts capped with no stale attempt promotion', () async {
    final repo = GrammarScoreRepository();
    for (var i = 1; i <= 22; i++) {
      await repo.record(score('attempt-$i', i % 4, day: i));
    }
    await repo.record(score('attempt-1', 1, day: 1));
    final evidence = await repo.readEvidence();
    final history = await repo.readHistory();
    expect(history, hasLength(evidence.count));
    expect(history.first.attemptId, 'attempt-22');
    expect(history.last.attemptId, 'attempt-3');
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

  test('future exact section identity is validated and snapshot sensitive', () {
    const first = GrammarSubTopic(
      id: 'part',
      title: 'Practice',
      orderIndex: 0,
      questions: [
        GrammarQuestion(
          id: 'q', questionText: 'Choose a word.', options: ['a', 'b'],
          correctIndex: -1, explanation: ''),
      ],
    );
    const changed = GrammarSubTopic(
      id: 'part',
      title: 'Practice',
      orderIndex: 0,
      questions: [
        GrammarQuestion(
          id: 'q', questionText: 'Choose a word.', options: ['b', 'a'],
          correctIndex: -1, explanation: ''),
      ],
    );
    final hash = grammarSectionFingerprint(first);
    expect(hash, hasLength(64));
    expect(grammarSectionFingerprint(first), hash);
    expect(grammarSectionFingerprint(changed), isNot(hash));
    final receipt = score('new', 2, lesson: 'lesson-a', section: 'part',
        fingerprint: hash);
    expect(receipt.hasExactSection, isTrue);
    final decoded = GrammarPracticeScore.fromJson(receipt.toJson());
    expect(decoded.lessonId, 'lesson-a');
    expect(decoded.subtopicId, 'part');
    expect(decoded.contentFingerprint, hash);
    expect(score('old', 1).hasExactSection, isFalse);
    expect(() => score('bad', 1, lesson: 'lesson-a'), throwsFormatException);
    expect(() => score('bad', 1, lesson: 'lesson-a', section: 'part',
        fingerprint: 'bad digest'), throwsFormatException);
    final raw = receipt.toJson();
    expect(() => GrammarPracticeScore.fromJson({...raw, 'lessonId': ''}),
        throwsFormatException);
    final missing = {...raw}..remove('contentFingerprint');
    expect(() => GrammarPracticeScore.fromJson(missing), throwsFormatException);
  });

  test('legacy aggregate is never inferred or silently upgraded to section',
      () async {
    final repo = GrammarScoreRepository();
    final hash = List.filled(64, 'a').join();
    final otherHash = List.filled(64, 'b').join();
    await repo.record(score('legacy', 3, day: 3));
    await repo.record(score('bound', 1, day: 1, lesson: 'lesson-a',
        section: 'part', fingerprint: hash));
    await repo.record(score('new-bound', 2, day: 2, lesson: 'lesson-a',
        section: 'part', fingerprint: otherHash));
    await repo.record(score('other-lesson', 0, day: 2, lesson: 'lesson-b',
        section: 'part', fingerprint: hash));
    expect((await repo.readEvidence()).count, 4);
    expect((await repo.readEvidence()).correct, 3);
    expect((await repo.readEvidenceForLesson('missing')).correct, isNull);
    expect((await repo.readEvidenceForLesson('lesson-a')).correct, 2);
    expect((await repo.readEvidenceForLesson('lesson-a',
        subtopicId: 'part', contentFingerprint: hash)).correct, 1);
    expect((await repo.readEvidenceForLesson('lesson-b',
        subtopicId: 'part', contentFingerprint: hash)).correct, 0);
    expect((await repo.readEvidenceForLesson('lesson-a',
        subtopicId: 'different')).correct, isNull);
    expect(await repo.readRecentScoredSubtopicsByLesson(), {
      'lesson-a': {'part'}, 'lesson-b': {'part'}
    });
    await expectLater(repo.record(score('legacy', 3, day: 3,
        lesson: 'lesson-a', section: 'part', fingerprint: hash)),
        throwsFormatException);
    expect((await repo.readEvidenceForLesson('lesson-a')).count, 2);
  });

  test('recent section labels only represent the retained history', () async {
    final repo = GrammarScoreRepository();
    final hash = List.filled(64, 'a').join();
    await repo.record(score('first', 3, lesson: 'old-lesson',
        section: 'part', fingerprint: hash));
    for (var day = 2; day <= 22; day++) {
      await repo.record(score('attempt-$day', 1, day: day,
          lesson: 'new-lesson', section: 'part', fingerprint: hash));
    }
    expect(await repo.readRecentScoredSubtopicsByLesson(), {
      'new-lesson': {'part'}
    });
    expect((await repo.readEvidenceForLesson('old-lesson')).correct, isNull);
    expect((await repo.readEvidence()).count, 20);
  });
}
