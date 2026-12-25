import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/grammar/models/grammar_lesson_model.dart';
import 'package:studydeck_ai/features/onboarding/domain/practice_priority.dart';
import 'package:studydeck_ai/models/vocabulary_catalog.dart';
import 'package:studydeck_ai/services/entry_check_recommendation.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/services/grammar_nouns_assessment_service.dart';
import 'package:studydeck_ai/services/grammar_remaining_assessment_service.dart';
import 'package:studydeck_ai/services/grammar_review_recommendation.dart';
import 'package:studydeck_ai/services/grammar_score_repository.dart';
import 'package:studydeck_ai/services/recommendation_service.dart';
import 'package:studydeck_ai/services/vocabulary_practice_score_repository.dart';
import 'package:studydeck_ai/services/vocabulary_review_recommendation.dart';

const _nouns = GrammarNounsAssessmentService.lessonId;
const _advanced = 'b8_inversion';
const _cefr = VocabularyPracticeKind.cefr;
final _now = DateTime.utc(2026, 12, 24);

Map<String, dynamic> publicLesson(String id, Map<String, int> manifest) => {
      'id': id,
      'slug': '$id-slug',
      'title': 'Grammar fixture',
      'category': id == _nouns ? 'reference' : 'advanced',
      // Real enabled exact self-practice catalogs retain reference status.
      'review_status': 'pending',
      'subtopics': [
        for (final (index, section) in manifest.entries.indexed)
          {
            'id': section.key,
            'title': 'Section ${index + 1}',
            'orderIndex': index + 1,
            'review_status': 'pending',
            'questions': [
              for (var q = 0; q < section.value; q++)
                {
                  'id': '${section.key}-q$q',
                  'questionText': 'Fixture prompt $q',
                  'options': ['A', 'B'],
                },
            ],
          },
      ],
    };

Map<String, dynamic> nouns() =>
    publicLesson(_nouns, GrammarNounsAssessmentService.sectionCounts);
Map<String, dynamic> advanced() => publicLesson(
    _advanced, GrammarRemainingAssessmentService.sectionCounts[_advanced]!);

GrammarPracticeScore receipt(Map<String, dynamic> row, int index, int correct, {
  int day = 23,
  int id = 1,
  bool legacy = false,
  String? fingerprint,
}) {
  final model = GrammarLessonModel.fromJson(row);
  final section = model.subtopics[index];
  final attempt = '00000000-0000-4000-8000-${id.toString().padLeft(12, '0')}';
  return GrammarPracticeScore.fromOutcome(
    attemptId: attempt,
    expectedTotal: section.questions.length,
    receivedAt: DateTime.utc(2026, 12, day),
    lessonId: legacy ? null : model.id,
    subtopicId: legacy ? null : section.id,
    contentFingerprint: legacy ? null : fingerprint ?? grammarSectionFingerprint(section),
    outcome: {
      'result_id': attempt,
      'score': correct,
      'total_questions': section.questions.length,
      'band_score': null,
      'score_origin': 'server_exact_v1',
    },
  );
}

const _summary = VocabularyTopicSummary(
    collection: VocabularyCollection.cefr,
    courseId: 'combined-cefr',
    lessonId: 'combined-cefr-A1',
    title: 'CEFR A1',
    cefrLevel: 'A1',
    orderIndex: 0,
    releaseDescription: 'fixture');

VocabularyPracticeScore vocab(int day) => VocabularyPracticeScore(
    attemptId: 'vocab-fixture',
    deckId: 'A1',
    kind: _cefr,
    correct: 0,
    total: 5,
    completedAt: DateTime.utc(2026, 12, day));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late UserScope scope;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    scope = UserScope.forTesting()..selectForTesting('grammar-review-A');
  });
  tearDown(() => scope.dispose());

  GrammarReviewRecommendation grammar({
    List<Map<String, dynamic>>? rows,
    GrammarReviewHistoryReader? readHistory,
    GrammarReviewCatalogReader? readCatalog,
    GrammarReviewModelsReader? readModels,
    GrammarReviewSectionCheck? checkSection,
    bool cloudEnabled = true,
  }) =>
      GrammarReviewRecommendation(
        scope: scope,
        cloudEnabled: cloudEnabled,
        readHistory: readHistory,
        readCatalog: readCatalog ?? () async => rows ?? [nouns()],
        readModels: readModels ?? () async =>
            (rows ?? [nouns()]).map(GrammarLessonModel.fromJson).toList(),
        checkSection: checkSection ?? (_, __) async {},
      );

  VocabularyReviewRecommendation combined({
    VocabularyReviewHistoryReader? readHistory,
    Duration maxWait = VocabularyReviewRecommendation.defaultMaxWait,
    Duration Function()? monotonicNow,
  }) => VocabularyReviewRecommendation(
      decks: {},
      scope: scope,
      now: () => _now,
      maxWait: maxWait,
      monotonicNow: monotonicNow,
      readHistory: readHistory ?? (_) async => [],
      readCefrPage: (_) async => VocabularyCatalogPage(
          items: [_summary], totalTopics: 1, nextOffset: null,
          releaseDescription: 'fixture'),
      readTopic: (_) async => {
        'id': 'A1',
        'title': 'CEFR A1',
        'words': [{'id': 1, 'title': 'word', 'viword': 'từ'}],
        'catalog_preview': false,
      },
    );

  test('pending Nouns reference becomes review only through exact active gate',
      () async {
    final row = nouns();
    final repo = GrammarScoreRepository(storage: UserScopedStorage(scope: scope));
    final actual = receipt(row, 2, 41);
    await repo.record(actual);
    await repo.record(actual);
    await repo.record(receipt(row, 0, 0, id: 2, legacy: true));
    final checks = <String>[];
    final result = await combined().suggest({}, grammar: grammar(
      rows: [row],
      checkSection: (lessonId, section) async {
        checks.add('$lessonId:${section.id}');
        expect(GrammarNounsAssessmentService.supports(lessonId, section.id),
            isTrue);
        expect(grammarSectionFingerprint(section), actual.contentFingerprint);
      },
    ));
    expect(checks, ['$_nouns:grm-nouns_sub_3']);
    expect(result?.lesson.id, _nouns);
    expect(result?.lesson.route, '/grammar/lesson');
    expect(result?.lesson.extra,
        {'lessonId': _nouns, 'initialSubtopicIndex': 2});
    expect(result?.reason, contains('41/45'));
    expect(result?.reason, contains('Xem lại lý thuyết và bài tập'));
    expect(result?.reason, isNot(contains('Band')));
    expect((await repo.readHistory()).where((score) => score.hasExactSection)
        .single.attemptId, actual.attemptId);
    expect((await repo.readEvidence()).count, 2);
  });

  test('remaining advanced manifest is eligible only by current exact section',
      () async {
    final row = advanced();
    final actual = receipt(row, 4, 16);
    final result = await combined().suggest({}, grammar: grammar(
      rows: [row],
      readHistory: () async => [actual],
      checkSection: (lessonId, section) async {
        expect(GrammarRemainingAssessmentService.supports(lessonId, section.id),
            isTrue);
      },
    ));
    expect(result?.lesson.extra,
        {'lessonId': _advanced, 'initialSubtopicIndex': 4});
    expect(result?.reason, contains('16/20'));
  });

  test('latest good, legacy, old/future, duplicate, local mode never query',
      () async {
    final row = nouns();
    var catalogReads = 0;
    for (final scores in <List<GrammarPracticeScore>>[
      [],
      [receipt(row, 0, 0, day: 22), receipt(row, 0, 49, id: 2)],
      [receipt(row, 0, 0, legacy: true)],
      [receipt(row, 0, 0, day: 9)],
      [receipt(row, 0, 0, day: 25)],
      [receipt(row, 0, 48)],
      [receipt(row, 0, 0), receipt(row, 0, 0)],
      [receipt(row, 0, 0), receipt(row, 0, 49, id: 2)],
    ]) {
      expect(await combined().suggest({}, grammar: grammar(
        readHistory: () async => scores,
        readCatalog: () async {
          catalogReads++;
          return [row];
        },
      )), isNull);
    }
    expect(await combined().suggest({}, grammar: grammar(
      cloudEnabled: false,
      readHistory: () async => [receipt(row, 0, 0)],
      readCatalog: () async {
        catalogReads++;
        return [row];
      },
    )), isNull);
    expect(catalogReads, 0);
  });

  test('changed public key/order/fingerprint, duplicate or stale model denied',
      () async {
    final row = nouns();
    final actual = receipt(row, 0, 1);
    final key = nouns();
    final keyQuestion = ((key['subtopics'] as List).first['questions'] as List).first;
    keyQuestion['correctIndex'] = 0;
    final changed = nouns();
    final changedQuestion =
        ((changed['subtopics'] as List).first['questions'] as List).first;
    changedQuestion['questionText'] = 'Changed prompt';
    final reordered = nouns();
    final sections = reordered['subtopics'] as List;
    final first = sections.first;
    sections[0] = sections[1];
    sections[1] = first;
    var checked = 0;
    for (final invalid in [
      [key],
      [changed],
      [reordered],
      [row, row],
      [{...row, 'review_status': 'rejected'}],
    ]) {
      expect(await combined().suggest({}, grammar: grammar(
          rows: invalid, readHistory: () async => [actual],
          checkSection: (_, __) async { checked++; })), isNull);
    }
    expect(await combined().suggest({}, grammar: grammar(
        rows: [row],
        readHistory: () async => [actual],
        readModels: () async => [GrammarLessonModel.fromJson(changed)],
        checkSection: (_, __) async { checked++; })), isNull);
    expect(checked, 0);
    final wrongHash = receipt(row, 0, 1, fingerprint: List.filled(64, 'a').join());
    expect(await combined().suggest({}, grammar: grammar(
        rows: [row], readHistory: () async => [wrongHash])), isNull);
  });

  test('disabled or revoked dedicated release never recommends even with score',
      () async {
    final row = nouns();
    var checks = 0;
    final result = await combined().suggest({}, grammar: grammar(
      rows: [row], readHistory: () async => [receipt(row, 0, 1)],
      checkSection: (_, __) async {
        checks++;
        throw StateError('Release unavailable');
      },
    ));
    expect(checks, 1);
    expect(result, isNull);
  });

  test('account switch during release check rejects late score suggestion',
      () async {
    final row = nouns();
    final repo = GrammarScoreRepository(storage: UserScopedStorage(scope: scope));
    await repo.record(receipt(row, 0, 1));
    final checking = Completer<void>();
    final lateCheck = Completer<void>();
    final pending = combined().suggest({}, grammar: grammar(
      rows: [row], checkSection: (_, __) {
        checking.complete();
        return lateCheck.future;
      },
    ));
    await checking.future;
    scope.selectForTesting('grammar-review-B');
    lateCheck.complete();
    expect(await pending, isNull);
    expect(await combined().suggest({}, grammar: grammar(rows: [row])), isNull);
  });


  test('new acknowledged score during release check suppresses stale Grammar review',
      () async {
    final row = nouns();
    final repo = GrammarScoreRepository(storage: UserScopedStorage(scope: scope));
    final missed = receipt(row, 0, 1, day: 23);
    final good = receipt(row, 0, 49, day: 24, id: 2);
    await repo.record(missed);
    final checking = Completer<void>();
    final allow = Completer<void>();
    final pending = combined().suggest({}, grammar: grammar(
      rows: [row],
      checkSection: (_, __) {
        checking.complete();
        return allow.future;
      },
    ));
    await checking.future;
    await repo.record(good);
    allow.complete();
    expect(await pending, isNull,
        reason: 'Do not recommend the older missed result after the newer good receipt.');
    expect((await repo.readHistory()).map((r) => r.attemptId).toSet(),
        {missed.attemptId, good.attemptId});

    // A different, unchanged recent missed section remains a valid review.
    final stillMissed = receipt(row, 1, 50, day: 24, id: 3);
    await repo.record(stillMissed);
    var checks = 0;
    final stable = await combined().suggest({}, grammar: grammar(
      rows: [row],
      checkSection: (_, __) async { checks++; },
    ));
    expect(stable?.lesson.extra,
        {'lessonId': _nouns, 'initialSubtopicIndex': 1});
    expect(stable?.reason, contains('50/54'));
    expect(checks, 1);
    expect((await repo.readHistory()).map((r) => r.attemptId).toSet(),
        {missed.attemptId, good.attemptId, stillMissed.attemptId});

    // Even identical score/count on a different retained attempt is a
    // changed candidate; do not accept only because its percentage matches.
    final sameScore = receipt(row, 1, 50, day: 24, id: 4);
    final changedCheck = Completer<void>();
    final changedAllow = Completer<void>();
    final changed = combined().suggest({}, grammar: grammar(
      rows: [row],
      checkSection: (_, __) {
        changedCheck.complete();
        return changedAllow.future;
      },
    ));
    await changedCheck.future;
    await repo.record(sameScore);
    changedAllow.complete();
    expect(await changed, isNull);
    expect((await repo.readHistory()).map((r) => r.attemptId).toSet(),
        {missed.attemptId, good.attemptId, stillMissed.attemptId, sameScore.attemptId});
  });

  testWidgets('fresh Grammar receipt recheck shares the original optional deadline',
      (tester) async {
    var elapsed = Duration.zero;
    var reads = 0;
    var catalogReads = 0;
    var exactChecks = 0;
    final row = nouns();
    final original = receipt(row, 0, 1);
    final lateHistory = Completer<List<GrammarPracticeScore>>();
    EntryCheckRecommendation? result;
    var finished = false;
    unawaited(combined(
      maxWait: const Duration(milliseconds: 100),
      monotonicNow: () => elapsed,
    ).suggest({}, grammar: grammar(
      readHistory: () {
        reads++;
        if (reads == 1) return Future.value([original]);
        return lateHistory.future;
      },
      readCatalog: () async {
        catalogReads++;
        return [row];
      },
      checkSection: (_, __) async {
        exactChecks++;
        elapsed = const Duration(milliseconds: 70);
      },
    )).then((value) {
      result = value;
      finished = true;
    }));
    await tester.pump();
    expect(reads, 2);
    expect(finished, isFalse);
    await tester.pump(const Duration(milliseconds: 29));
    expect(finished, isFalse);
    elapsed = const Duration(milliseconds: 100);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(finished, isTrue);
    expect(result, isNull);
    lateHistory.complete([original]);
    await tester.pump();
    expect(result, isNull);
    expect(catalogReads, 1);
    expect(exactChecks, 1);
    expect(reads, 2);
  });

  test('grammar and vocabulary choose most recent, not smaller percentage',
      () async {
    final row = nouns();
    var checked = 0;
    final resolver = grammar(
      rows: [row], readHistory: () async => [receipt(row, 0, 47)],
      checkSection: (_, __) async { checked++; },
    );
    final newer = await combined(readHistory: (_) async => [vocab(22)])
        .suggest({_cefr}, grammar: resolver);
    expect(newer?.lesson.id, _nouns);
    expect(checked, 1);
    final older = await combined(readHistory: (_) async => [vocab(24)])
        .suggest({_cefr}, grammar: resolver);
    expect(older?.lesson.id, 'A1');
    expect(checked, 1);
  });

  testWidgets('Grammar and vocabulary share one deadline, no late detail check',
      (tester) async {
    var elapsed = Duration.zero;
    final row = nouns();
    final slowCatalog = Completer<List<Map<String, dynamic>>>();
    var catalogReads = 0;
    var modelReads = 0;
    var checks = 0;
    var finished = false;
    EntryCheckRecommendation? result;
    unawaited(combined(
      maxWait: const Duration(milliseconds: 100),
      monotonicNow: () => elapsed,
      readHistory: (_) async {
        elapsed = const Duration(milliseconds: 40);
        return [];
      },
    ).suggest({_cefr}, grammar: grammar(
      readHistory: () async {
        elapsed = const Duration(milliseconds: 70);
        return [receipt(row, 0, 1)];
      },
      readCatalog: () {
        catalogReads++;
        return slowCatalog.future;
      },
      readModels: () async {
        modelReads++;
        return [GrammarLessonModel.fromJson(row)];
      },
      checkSection: (_, __) async { checks++; },
    )).then((value) {
      result = value;
      finished = true;
    }));
    await tester.pump();
    expect(catalogReads, 1);
    await tester.pump(const Duration(milliseconds: 29));
    expect(finished, isFalse);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(finished, isTrue);
    expect(result, isNull);
    slowCatalog.complete([row]);
    await tester.pump();
    expect(modelReads, 0);
    expect(checks, 0);
  });

  test('due/resume and exact explicit skill filter retain rule priority',
      () async {
    final permitted = <(Set<VocabularyPracticeKind>, bool, bool)>[];
    const fallback = FirstLessonSuggestion(
        id: 'reading', title: 'Reading', route: '/reading');
    const review = EntryCheckRecommendation(FirstLessonSuggestion(
        id: _nouns, title: 'Grammar', route: '/grammar/lesson'), 'Review');
    final recommender = RecommendationService(
      recommender: EntryCheckRecommender(
        catalog: (_) async => [],
        firstLesson: FirstLessonService(load: (_) async => fallback),
      ),
      practiceReview: (allowed, grammar, reading) async {
        permitted.add((Set.of(allowed), grammar, reading));
        return grammar ? review : null;
      },
    );
    expect(await recommender.suggest(hasContinuing: true), isNull);
    expect(await recommender.suggest(dueCount: 3), isNull);
    expect(permitted, isEmpty);
    expect((await recommender.suggest(
        priority: PracticePriority.reading))?.lesson, same(fallback));
    expect(permitted.single.$1, isEmpty);
    expect(permitted.single.$2, isFalse);
    expect(permitted.single.$3, isTrue);
    expect(await recommender.suggest(priority: PracticePriority.grammar),
        same(review));
    expect(permitted.last.$1, isEmpty);
    expect(permitted.last.$2, isTrue);
    expect(permitted.last.$3, isFalse);
    expect(await recommender.suggest(roadmapSkills: {'cefr', 'grammar'}),
        same(review));
    expect(permitted.last.$1, {_cefr});
    expect(permitted.last.$2, isTrue);
    expect(permitted.last.$3, isFalse);
    expect(await recommender.suggest(roadmapSkills: {'ielts'}), isNull);
    expect(permitted.last.$1, {VocabularyPracticeKind.ielts});
    expect(permitted.last.$2, isFalse);
    expect(permitted.last.$3, isFalse);
  });
}
