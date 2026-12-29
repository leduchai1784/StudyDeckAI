import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/models/vocabulary_catalog.dart';
import 'package:studydeck_ai/services/hybrid_review_ranker.dart';
import 'package:studydeck_ai/services/vocabulary_practice_score_repository.dart';
import 'package:studydeck_ai/services/vocabulary_practice_source.dart';
import 'package:studydeck_ai/services/vocabulary_review_recommendation.dart';

const cefr = VocabularyPracticeKind.cefr;
const ielts = VocabularyPracticeKind.ielts;
const base = VocabularyTopicSummary(
    collection: VocabularyCollection.cefr, courseId: 'base-course',
    lessonId: 'base-lesson', title: 'CEFR A1', orderIndex: 0,
    releaseDescription: 'base-release');
const ce = VocabularyTopicSummary(
    collection: VocabularyCollection.cefr, courseId: 'combined-cefr',
    lessonId: 'combined-cefr-A1', title: 'CEFR A1', cefrLevel: 'A1',
    orderIndex: 0, releaseDescription: 'combined-release', sources: [base]);
const ie = VocabularyTopicSummary(
    collection: VocabularyCollection.ieltsLegacy, courseId: 'ielts-course',
    lessonId: 'ielts-lesson', title: 'Travel', orderIndex: 0,
    releaseDescription: 'ielts-release');
final now = DateTime.utc(2026, 12, 30);

Map<String, dynamic> source(VocabularyTopicSummary summary, String id) => {
  'id': id,
  'catalog_collection': summary.collection.name,
  'catalog_course_id': summary.courseId,
  'catalog_lesson_id': summary.lessonId,
  'catalog_release_fingerprint': sha256.convert(
      utf8.encode(summary.releaseDescription)).toString(),
};

Map<String, dynamic> topic(VocabularyTopicSummary summary) {
  final isCefr = summary.collection.isCefr;
  return {
    'id': isCefr ? 'A1' : 'travel',
    'title': summary.title,
    'catalog_preview': false,
    if (isCefr)
      'catalog_source_topics': [source(base, 'CEFR_A1')]
    else ...source(ie, 'travel'),
    'words': [
      for (var i = 1; i <= 6; i++)
        {'id': i, 'title': 'Word $i', 'viword': 'Nghĩa $i'},
    ],
  };
}

VocabularyPracticeScore bound(String attempt, VocabularyPracticeKind kind,
    int correct, DateTime completed, {Map<String, dynamic>? payload}) =>
    VocabularyPracticeScore(
      attemptId: attempt, deckId: kind == cefr ? 'A1' : 'travel',
      kind: kind, correct: correct, total: 5, completedAt: completed,
      sourceBinding: VocabularyPracticeSourceBinding.fromTopic(
          payload ?? topic(kind == cefr ? ce : ie))!,
      questionWordIds: [1, 2, 3, 4, 5],
    );

VocabularyCatalogPage page(VocabularyTopicSummary row) =>
    VocabularyCatalogPage(items: [row], totalTopics: 1, nextOffset: null,
        releaseDescription: row.releaseDescription);

Map<String, UserDeckProgress> checkpoints() => {
  'A1': UserDeckProgress(deckId: 'A1', totalCards: 6,
      catalogCollection: 'cefr', contentWordIds: [1, 2, 3, 4, 5, 6]),
  'TRAVEL': UserDeckProgress(deckId: 'TRAVEL', totalCards: 6,
      catalogCollection: 'ieltsLegacy', catalogLessonId: ie.lessonId,
      contentWordIds: [1, 2, 3, 4, 5, 6]),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late UserScope scope;
  late VocabularyPracticeScoreRepository repo;
  final preferences = HybridReviewPreferences(skills: {'cefr', 'ielts'});
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    scope = UserScope.forTesting()..selectForTesting('bound-vocab-owner');
    repo = VocabularyPracticeScoreRepository(storage: UserScopedStorage(scope: scope));
  });
  tearDown(() => scope.dispose());

  VocabularyReviewRecommendation service({
    Map<String, UserDeckProgress>? decks,
    VocabularyReviewTopicReader? readTopic,
  }) => VocabularyReviewRecommendation(
    decks: decks ?? checkpoints(),
    scope: scope,
    now: () => now,
    readCefrPage: (_) async => page(ce),
    readPage: (_, __) async => page(ie),
    readTopic: readTopic ?? (row) async => topic(row),
  );

  test('V2 exact proof records immutable question IDs, V1 stays historical', () async {
    final v1 = VocabularyPracticeScore(
      attemptId: 'old', deckId: 'A1', kind: cefr, correct: 1, total: 5,
      completedAt: now.subtract(const Duration(days: 2)));
    final v2 = bound('new', cefr, 2, now.subtract(const Duration(days: 1)));
    await repo.record(v1);
    await repo.record(v2);
    await repo.record(v2);
    final rows = await repo.readHistory(cefr);
    expect(rows.length, 2);
    expect(rows.first.toJson(), v2.toJson());
    expect(rows.first.hasExactSource, isTrue);
    expect(rows.last.toJson(), v1.toJson());
    expect(rows.last.hasExactSource, isFalse);
    expect(rows.first.questionWordIds, [1, 2, 3, 4, 5]);
    expect(rows.first.sourceBinding!.wordIds, [1, 2, 3, 4, 5, 6]);
    expect(rows.first.toJson()['origin'], 'local_answer_key_v2');
    expect(jsonEncode(rows.first.toJson()), isNot(contains('Nghĩa')));
    expect(() => VocabularyPracticeScore.fromJson(
        {...v2.toJson(), 'questionWordIds': [1, 2, 3, 4, 7]}, cefr),
        throwsFormatException);
    expect(() => VocabularyPracticeScore.fromJson(
        {...v2.toJson(), 'questionWordIds': [1, 2, 3, 4, 4]}, cefr),
        throwsFormatException);
    expect(() => VocabularyPracticeScore(
      attemptId: 'wrong-kind', deckId: 'A1', kind: ielts, correct: 2, total: 5,
      completedAt: now, sourceBinding: v2.sourceBinding,
      questionWordIds: [1, 2, 3, 4, 5]), throwsFormatException);
    await expectLater(repo.record(VocabularyPracticeScore(
      attemptId: 'new', deckId: 'A1', kind: cefr, correct: 2, total: 5,
      completedAt: v2.completedAt)), throwsFormatException);
  });

  test('exact composite, release, ordered word content and IDs are independent', () {
    final original = topic(ce);
    final binding = VocabularyPracticeSourceBinding.fromTopic(original)!;
    final words = (original['words'] as List).cast<Map<String, dynamic>>()
        .map(EduWord.fromJson).toList();
    expect(binding.matchesWords(words), isTrue);
    expect(binding.matchesWords(words.reversed.toList()), isFalse);
    final direct = {...original}
      ..remove('catalog_source_topics');
    direct.addAll(source(base, 'CEFR_A1'));
    final single = VocabularyPracticeSourceBinding.fromTopic(direct)!;
    expect(single.deckId, 'A1');
    expect(single.sameSource(binding), isFalse);
    final differentRelease = topic(ce);
    (differentRelease['catalog_source_topics'] as List).first[
        'catalog_release_fingerprint'] = 'f' * 64;
    expect(VocabularyPracticeSourceBinding.fromTopic(differentRelease)!
        .sameSource(binding), isFalse);
    final changed = topic(ce);
    (changed['words'] as List).first['viword'] = 'Nghĩa đã đổi';
    expect(VocabularyPracticeSourceBinding.fromTopic(changed)!
        .sameSource(binding), isFalse);
    final missing = topic(ce);
    (missing['catalog_source_topics'] as List).first.remove(
        'catalog_release_fingerprint');
    expect(VocabularyPracticeSourceBinding.fromTopic(missing), isNull);
  });

  test('exact imported cloud topic ID is permitted, unrelated deck ID denied', () {
    for (final row in [ce, ie]) {
      final payload = topic(row);
      final external = row.collection.isCefr ? 'CEFR_A1' : 'travel';
      for (final word in payload['words'] as List) {
        word['custom_deck_id'] = external;
      }
      final binding = VocabularyPracticeSourceBinding.fromTopic(payload);
      expect(binding, isNotNull);
      expect(binding!.matchesWords((payload['words'] as List)
          .cast<Map<String, dynamic>>().map(EduWord.fromJson).toList()), isTrue);
      (payload['words'] as List).first['custom_deck_id'] = 'personal-unrelated';
      expect(VocabularyPracticeSourceBinding.fromTopic(payload), isNull);
    }
  });

  Future<void> seed() async {
    await repo.record(bound('older-cefr', cefr, 1,
        now.subtract(const Duration(days: 2))));
    await repo.record(bound('newer-ielts', ielts, 3,
        now.subtract(const Duration(days: 1))));
  }

  test('post-quiz exact weak evidence changes Hybrid rank; latest good supersedes',
      () async {
    await seed();
    final resolver = service();
    final result = await resolver.suggest({cefr, ielts}, hybrid: preferences,
        readFreshDecks: () async => checkpoints());
    expect(result?.lesson.id, 'A1'); // older but higher observed miss
    expect(result?.reason, contains('Hybrid theo dữ liệu học hiện có'));
    expect(result?.reason, contains('1/5 câu'));
    expect(await result!.revalidateHybrid!(), isTrue);
    await repo.record(bound('new-cefr-good', cefr, 5,
        now.subtract(const Duration(minutes: 1))));
    expect(await result.revalidateHybrid!(), isFalse);
    final updated = await resolver.suggest({cefr, ielts}, hybrid: preferences);
    expect(updated?.lesson.id, 'travel');
    expect(updated?.revalidateHybrid, isNull); // only one real review candidate
  });

  for (final mode in ['word', 'release', 'membership', 'checkpoint']) {
    test('changed $mode cannot reuse an exact old score', () async {
      await seed();
      var changed = false;
      final decks = checkpoints();
      final resolver = service(decks: decks, readTopic: (row) async {
        final payload = topic(row);
        if (changed && row.collection.isCefr) {
          switch (mode) {
            case 'word':
              (payload['words'] as List).first['viword'] = 'Changed';
            case 'release':
              (payload['catalog_source_topics'] as List).first[
                  'catalog_release_fingerprint'] = 'f' * 64;
            case 'membership':
              final rows = payload['words'] as List;
              rows.add(rows.removeAt(0));
            default:
              break;
          }
        }
        return payload;
      });
      final chosen = (await resolver.suggest({cefr, ielts}, hybrid: preferences,
          readFreshDecks: () async => changed && mode == 'checkpoint'
              ? {...decks, 'A1': UserDeckProgress(deckId: 'A1', totalCards: 6,
                  catalogCollection: 'cefr', contentWordIds: [2, 1, 3, 4, 5, 6])}
              : decks))!;
      expect(chosen.lesson.id, 'A1');
      changed = true;
      expect(await chosen.revalidateHybrid!(), isFalse);
      final fresh = await service(
        decks: mode == 'checkpoint'
            ? {...decks, 'A1': UserDeckProgress(deckId: 'A1', totalCards: 6,
                catalogCollection: 'cefr', contentWordIds: [2, 1, 3, 4, 5, 6])}
            : decks,
        readTopic: mode == 'checkpoint' ? null : (row) async {
          final data = topic(row);
          if (row.collection.isCefr) {
            (data['words'] as List).first['viword'] = 'Changed';
          }
          return data;
        },
      ).suggest({cefr, ielts}, hybrid: preferences);
      expect(fresh?.lesson.id, 'travel');
      expect(fresh?.revalidateHybrid, isNull);
    });
  }

  test('new unbound CEFR alias or account change never revives old exact miss',
      () async {
    await seed();
    final resolver = service();
    final old = (await resolver.suggest({cefr, ielts}, hybrid: preferences))!;
    await repo.record(VocabularyPracticeScore(
      attemptId: 'unbound-new', deckId: 'CEFR_A1', kind: cefr, correct: 5,
      total: 5, completedAt: now.subtract(const Duration(minutes: 1))));
    expect(await old.revalidateHybrid!(), isFalse);
    expect((await resolver.suggest({cefr, ielts}, hybrid: preferences))?.lesson.id,
        'travel');
    scope.selectForTesting('other-owner');
    expect(await old.revalidateHybrid!(), isFalse);
    expect(await resolver.suggest({cefr, ielts}, hybrid: preferences), isNull);
  });

  test('two unbound V1 scores do not create a Hybrid score', () async {
    await repo.record(VocabularyPracticeScore(
      attemptId: 'historical-cefr', deckId: 'A1', kind: cefr, correct: 1,
      total: 5, completedAt: now.subtract(const Duration(days: 2))));
    await repo.record(VocabularyPracticeScore(
      attemptId: 'historical-ielts', deckId: 'travel', kind: ielts, correct: 3,
      total: 5, completedAt: now.subtract(const Duration(days: 1))));
    final result = await service().suggest({cefr, ielts}, hybrid: preferences);
    expect(result?.lesson.id, 'travel');
    expect(result?.revalidateHybrid, isNull);
    expect(result?.reason, contains('chưa đối chiếu phiên bản hiện tại'));
    expect(result?.reason, isNot(contains('Hybrid')));
  });
}
