import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/onboarding/domain/practice_priority.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/models/vocabulary_catalog.dart';
import 'package:studydeck_ai/services/entry_check_recommendation.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/services/recommendation_service.dart';
import 'package:studydeck_ai/services/vocabulary_practice_score_repository.dart';
import 'package:studydeck_ai/services/vocabulary_review_recommendation.dart';

const cefr = VocabularyPracticeKind.cefr;
const ielts = VocabularyPracticeKind.ielts;
const _release = 'review-fixture-release';
const _cefrSummary = VocabularyTopicSummary(
    collection: VocabularyCollection.cefr,
    courseId: 'combined-cefr',
    lessonId: 'combined-cefr-A1',
    title: 'CEFR A1',
    cefrLevel: 'A1',
    orderIndex: 0,
    releaseDescription: _release);
const _ieltsSummary = VocabularyTopicSummary(
    collection: VocabularyCollection.ieltsLegacy,
    courseId: 'ielts-course',
    lessonId: 'catalog-uuid',
    title: 'Travel topic',
    orderIndex: 0,
    releaseDescription: _release);
final _now = DateTime.utc(2026, 12, 24);

VocabularyPracticeScore score(String id, int correct, {
  VocabularyPracticeKind kind = cefr,
  int day = 23,
  int total = 5,
  String? deck,
}) => VocabularyPracticeScore(
    attemptId: id,
    deckId: deck ?? (kind == cefr ? 'A1' : 'travel'),
    kind: kind,
    correct: correct,
    total: total,
    completedAt: DateTime.utc(2026, 12, day));

VocabularyCatalogPage page(VocabularyTopicSummary summary) =>
    VocabularyCatalogPage(items: [summary], totalTopics: 1,
        nextOffset: null, releaseDescription: _release);

Map<String, dynamic> topic(VocabularyTopicSummary summary) => {
      'id': summary.collection.isCefr ? 'A1' : 'travel',
      'title': summary.title,
      'words': [
        {'id': 1, 'title': 'word', 'viword': 'từ'},
      ],
      'catalog_lesson_id': summary.lessonId,
      'catalog_collection': summary.collection.name,
      'catalog_preview': false,
    };

Map<String, UserDeckProgress> decks() => {
      'TRAVEL': UserDeckProgress(deckId: 'TRAVEL', totalCards: 1,
          catalogLessonId: _ieltsSummary.lessonId,
          catalogCollection: _ieltsSummary.collection.name),
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late UserScope scope;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    scope = UserScope.forTesting()..selectForTesting('review-A');
  });
  tearDown(() => scope.dispose());

  VocabularyReviewRecommendation service({
    VocabularyReviewHistoryReader? readHistory,
    VocabularyReviewCefrPageReader? readCefrPage,
    VocabularyReviewPageReader? readPage,
    VocabularyReviewTopicReader? readTopic,
    Map<String, UserDeckProgress>? progress,
    Duration maxWait = VocabularyReviewRecommendation.defaultMaxWait,
    Duration Function()? monotonicNow,
  }) =>
      VocabularyReviewRecommendation(
        decks: progress ?? decks(),
        scope: scope,
        now: () => _now,
        maxWait: maxWait,
        monotonicNow: monotonicNow,
        readHistory: readHistory,
        readCefrPage: readCefrPage ?? (_) async => page(_cefrSummary),
        readPage: readPage ?? (_, __) async => page(_ieltsSummary),
        readTopic: readTopic ?? (summary) async => topic(summary),
      );

  test('real local receipts pick the newer missed deck, not lowest ratio',
      () async {
    final repository = VocabularyPracticeScoreRepository(
        storage: UserScopedStorage(scope: scope));
    await repository.record(score('older', 0, day: 22));
    final newer = score('newer', 3, kind: ielts);
    await repository.record(newer);
    await repository.record(newer);
    final result = await service().suggest({cefr, ielts});
    expect(result?.lesson.id, 'travel');
    expect(result?.lesson.route, '/ielts-topic');
    expect(result?.lesson.extra, same(_ieltsSummary));
    expect(result?.reason, contains('3/5'));
    expect(result?.reason, contains('IELTS'));
    expect(result?.reason, isNot(contains('Band')));
    expect((await repository.readHistory(ielts)).length, 1);
    final onlyCefr = await service().suggest({cefr});
    expect(onlyCefr?.lesson.extra, same(_cefrSummary));
    expect(onlyCefr?.reason, contains('0/5'));
  });

  test('latest good same deck suppresses old bad, no history or stale/future'
      ' receipts never trigger a catalog lookup', () async {
    var calls = 0;
    for (final rows in <List<VocabularyPracticeScore>>[
      [],
      [score('old-miss', 1, day: 22), score('new-good', 5)],
      [score('too-old', 0, day: 9)],
      [score('future', 0, day: 25)],
      [score('one-miss', 4)],
      [score('repeat', 0), score('repeat', 0)],
      [score('tie-miss', 0), score('tie-good', 5)],
    ]) {
      final result = await service(
        readHistory: (_) async => rows,
        readCefrPage: (_) async {
          calls++;
          return page(_cefrSummary);
        },
      ).suggest({cefr});
      expect(result, isNull);
    }
    expect(calls, 0);
  });

  test('unreadable history does not read the catalog or invent zero',
      () async {
    final result = await service(
      readHistory: (_) async => throw const FormatException('bad history'),
      readCefrPage: (_) async => throw StateError('must not read'),
    ).suggest({cefr});
    expect(result, isNull);
  });

  test('missing IELTS mapping, pending/changed payload never recommends',
      () async {
    final rows = [score('miss', 1, kind: ielts)];
    var calls = 0;
    expect(await service(
      readHistory: (_) async => rows,
      progress: {},
      readPage: (_, __) async {
        calls++;
        return page(_ieltsSummary);
      },
    ).suggest({ielts}), isNull);
    expect(calls, 0);
    for (final invalid in [
      {...topic(_ieltsSummary), 'catalog_preview': true},
      {...topic(_ieltsSummary), 'id': 'other'},
      {...topic(_ieltsSummary), 'catalog_lesson_id': 'changed'},
      {...topic(_ieltsSummary), 'catalog_collection': 'expandedTopic'},
      {...topic(_ieltsSummary), 'words': []},
      {...topic(_ieltsSummary), 'words': [
        {'id': 1, 'title': 'word', 'review_status': 'pending'},
      ]},
    ]) {
      expect(await service(
        readHistory: (_) async => rows,
        readTopic: (_) async => invalid,
      ).suggest({ielts}), isNull);
    }
  });

  test('incomplete or duplicate catalog summary never hydrates a topic',
      () async {
    var topicReads = 0;
    for (final invalid in [
      VocabularyCatalogPage(items: [_cefrSummary], totalTopics: 2,
          nextOffset: null, releaseDescription: _release),
      VocabularyCatalogPage(items: [_cefrSummary, _cefrSummary], totalTopics: 2,
          nextOffset: null, releaseDescription: _release),
      VocabularyCatalogPage(items: [_cefrSummary], totalTopics: 1,
          nextOffset: null, releaseDescription: 'changed'),
    ]) {
      final result = await service(
        readHistory: (_) async => [score('miss', 1)],
        readCefrPage: (_) async => invalid,
        readTopic: (summary) async {
          topicReads++;
          return topic(summary);
        },
      ).suggest({cefr});
      expect(result, isNull);
    }
    expect(topicReads, 0);
  });

  test('account switch invalidates a late eligible topic; new owner no score',
      () async {
    final repository = VocabularyPracticeScoreRepository(
        storage: UserScopedStorage(scope: scope));
    await repository.record(score('A-private', 1));
    final opened = Completer<void>();
    final response = Completer<Map<String, dynamic>>();
    final pending = service(readTopic: (_) {
      opened.complete();
      return response.future;
    }).suggest({cefr});
    await opened.future;
    scope.selectForTesting('review-B');
    response.complete(topic(_cefrSummary));
    expect(await pending, isNull);
    expect(await service().suggest({cefr}), isNull);
    scope.selectForTesting(null);
    expect(await service().suggest({cefr}), isNull);
  });

  testWidgets('one deadline stops later source and catalog calls after a slow read',
      (tester) async {
    final slowHistory = Completer<List<VocabularyPracticeScore>>();
    var historyReads = 0;
    var catalogReads = 0;
    var completed = false;
    EntryCheckRecommendation? result;
    final pending = service(
      maxWait: const Duration(milliseconds: 100),
      // Deterministically simulate a timer firing before the stopwatch reaches
      // its deadline. The timer expiry itself must be terminal.
      monotonicNow: () => Duration.zero,
      readHistory: (_) {
        historyReads++;
        return slowHistory.future;
      },
      readCefrPage: (_) async {
        catalogReads++;
        return page(_cefrSummary);
      },
      readPage: (_, __) async {
        catalogReads++;
        return page(_ieltsSummary);
      },
    ).suggest({cefr, ielts});
    unawaited(pending.then((value) {
      result = value;
      completed = true;
    }));
    await tester.pump(const Duration(milliseconds: 99));
    expect(completed, isFalse);
    expect(historyReads, 1);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(completed, isTrue);
    expect(result, isNull);
    slowHistory.complete([score('late', 0)]);
    await tester.pump();
    expect(historyReads, 1);
    expect(catalogReads, 0);
  });

  testWidgets('one monotonic budget is shared with catalog summary reads',
      (tester) async {
    var elapsed = Duration.zero;
    final slowPage = Completer<VocabularyCatalogPage>();
    var summaryReads = 0;
    var detailReads = 0;
    var completed = false;
    EntryCheckRecommendation? result;
    unawaited(service(
      maxWait: const Duration(milliseconds: 100),
      monotonicNow: () => elapsed,
      readHistory: (_) async {
        elapsed = const Duration(milliseconds: 40);
        return [score('miss', 0)];
      },
      readCefrPage: (_) {
        summaryReads++;
        return slowPage.future;
      },
      readTopic: (summary) async {
        detailReads++;
        return topic(summary);
      },
    ).suggest({cefr}).then((value) {
      result = value;
      completed = true;
    }));
    await tester.pump();
    expect(summaryReads, 1);
    await tester.pump(const Duration(milliseconds: 59));
    expect(completed, isFalse);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(completed, isTrue);
    expect(result, isNull);
    slowPage.complete(page(_cefrSummary));
    await tester.pump();
    expect(summaryReads, 1);
    expect(detailReads, 0);
  });

  test('upstream source timeout before own deadline can try other proof',
      () async {
    final result = await service(
      monotonicNow: () => Duration.zero,
      readHistory: (kind) async {
        if (kind == cefr) throw TimeoutException('Source failed early');
        return [score('ielts-miss', 0, kind: ielts)];
      },
    ).suggest({cefr, ielts});
    expect(result?.lesson.extra, same(_ieltsSummary));
  });

  testWidgets('Home fallback does not wait beyond optional review deadline',
      (tester) async {
    final slowReview = Completer<EntryCheckRecommendation?>();
    const fallback = FirstLessonSuggestion(
        id: 'first', title: 'First', route: '/learning');
    final recommender = RecommendationService(
      recommender: EntryCheckRecommender(
        catalog: (_) async => [],
        firstLesson: FirstLessonService(load: (_) async => fallback),
      ),
      vocabularyReview: (_) => slowReview.future,
    );
    EntryCheckRecommendation? result;
    var completed = false;
    unawaited(recommender.suggest().then((value) {
      result = value;
      completed = true;
    }));
    await tester.pump(const Duration(seconds: 2));
    expect(completed, isFalse);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(completed, isTrue);
    expect(result?.lesson, same(fallback));
    slowReview.complete(null);
    await tester.pump();
  });

  test('Home rule keeps resume and due first, respects exact skill selection',
      () async {
    final permitted = <Set<VocabularyPracticeKind>>[];
    const fallback = FirstLessonSuggestion(
        id: 'reading', title: 'Reading', route: '/reading');
    const review = EntryCheckRecommendation(
        FirstLessonSuggestion(id: 'travel', title: 'Travel',
            route: '/ielts-topic', extra: _ieltsSummary),
        'Genuine local result');
    final recommender = RecommendationService(
      recommender: EntryCheckRecommender(
        catalog: (_) async => [],
        firstLesson: FirstLessonService(load: (_) async => fallback),
      ),
      vocabularyReview: (allowed) async {
        permitted.add(Set.of(allowed));
        return allowed.contains(ielts) ? review : null;
      },
    );
    expect(await recommender.suggest(hasContinuing: true), isNull);
    expect(await recommender.suggest(dueCount: 2), isNull);
    expect(permitted, isEmpty);
    expect((await recommender.suggest(
      priority: PracticePriority.reading,
    ))?.lesson, same(fallback));
    expect(permitted, isEmpty);
    expect((await recommender.suggest(
      roadmapSkills: {'ielts'}, studyMinutes: 30, remainingMinutes: 0,
    )), same(review));
    expect(permitted.single, {ielts});
    expect((await recommender.suggest(
      priority: PracticePriority.vocabulary,
    ))?.lesson, same(fallback));
    expect(permitted.last, {cefr});
  });
}
