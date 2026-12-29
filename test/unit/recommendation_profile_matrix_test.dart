// Predeclared technical QA matrix. Synthetic profile receipts and catalog words;
// these are not learner observations or a measure of learning improvement.
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/models/vocabulary_catalog.dart';
import 'package:studydeck_ai/services/hybrid_review_ranker.dart';
import 'package:studydeck_ai/services/vocabulary_practice_score_repository.dart';
import 'package:studydeck_ai/services/vocabulary_practice_source.dart';
import 'package:studydeck_ai/services/vocabulary_review_recommendation.dart';

const _cefr = VocabularyPracticeKind.cefr;
const _ielts = VocabularyPracticeKind.ielts;
const _topicId = 'VOCAB_TOPIC_QA';
const _source = VocabularyTopicSummary(
  collection: VocabularyCollection.cefr,
  courseId: 'fixture-cefr-course',
  lessonId: 'fixture-cefr-lesson',
  title: 'CEFR A1',
  orderIndex: 0,
  releaseDescription: 'fixture-cefr-release',
);
const _ce = VocabularyTopicSummary(
  collection: VocabularyCollection.cefr,
  courseId: 'combined-cefr',
  lessonId: 'combined-cefr-A1',
  title: 'CEFR A1',
  cefrLevel: 'A1',
  orderIndex: 0,
  releaseDescription: 'fixture-combined-release',
  sources: [_source],
);
const _ie = VocabularyTopicSummary(
  collection: VocabularyCollection.expandedTopic,
  courseId: 'fixture-expanded-course',
  lessonId: 'fixture-expanded-lesson',
  title: 'QA expanded topic',
  orderIndex: 0,
  releaseDescription: 'fixture-pending-release',
);
final _now = DateTime.utc(2026, 12, 30, 12);

class _Case {
  const _Case(this.id, this.ceCorrect, this.ieCorrect, this.winner, this.hybrid,
      {this.skills = const {'cefr', 'ielts'},
      this.allowed = const {_cefr, _ielts},
      this.goal,
      this.ceNewer = false,
      this.drift = false,
      this.legacy = false,
      this.changeOwner = false});
  final String id;
  final int ceCorrect, ieCorrect;
  final String? winner;
  final bool hybrid;
  final Set<String> skills;
  final Set<VocabularyPracticeKind> allowed;
  final String? goal;
  final bool ceNewer, drift, legacy, changeOwner;
}

// Predictions fixed before first execution; they express the current routing
// policy, not independent judgments of pedagogical relevance.
const _profiles = [
  _Case('P01_weak_cefr', 3, 18, 'A1', true),
  _Case('P02_one_cefr_miss', 4, 18, _topicId, false),
  _Case('P03_cefr_higher_miss', 2, 10, 'A1', true),
  _Case('P04_ielts_higher_miss', 3, 8, _topicId, true),
  _Case('P05_equal_newer_ielts', 3, 12, _topicId, true),
  _Case('P06_equal_newer_cefr', 3, 12, 'A1', true, ceNewer: true),
  _Case('P07_cefr_only', 3, 2, 'A1', false,
      skills: {'cefr'}, allowed: {_cefr}),
  _Case('P08_ielts_only', 1, 18, _topicId, false,
      skills: {'ielts'}, allowed: {_ielts}),
  _Case('P09_ielts_goal', 3, 18, _topicId, true,
      skills: {}, goal: 'luyện thi ielts'),
  _Case('P10_foundation_goal', 3, 2, 'A1', true,
      skills: {}, goal: 'xây nền tảng'),
  _Case('P11_source_drift', 1, 18, _topicId, false, drift: true),
  _Case('P12_historical_v1_only', 1, 12, _topicId, false, legacy: true),
  _Case('P13_owner_switch', 1, 12, null, false, changeOwner: true),
  _Case('P14_no_preference', 1, 18, _topicId, false,
      skills: {}, goal: 'cơ hội nghề nghiệp & thăng tiến'),
];

Map<String, dynamic> _sourceIdentity(
    VocabularyTopicSummary row, String externalId) => {
  'id': externalId,
  'catalog_collection': row.collection.name,
  'catalog_course_id': row.courseId,
  'catalog_lesson_id': row.lessonId,
  'catalog_release_fingerprint':
      sha256.convert(utf8.encode(row.releaseDescription)).toString(),
};

Map<String, dynamic> _topic(VocabularyTopicSummary row, {bool drift = false}) {
  final isCefr = row.collection.isCefr;
  return {
    'id': isCefr ? 'A1' : _topicId,
    'title': row.title,
    'catalog_preview': false,
    if (isCefr)
      'catalog_source_topics': [_sourceIdentity(_source, 'CEFR_A1')]
    else ...{
      ..._sourceIdentity(_ie, _topicId),
      'review_status': 'pending_review',
      'catalog_owner_approved': true,
    },
    'words': [
      for (var i = 1; i <= (isCefr ? 40 : 20); i++)
        {
          'id': isCefr ? i : 100 + i,
          'title': 'Fixture word $i',
          'viword': drift && isCefr && i == 1
              ? 'Fixture changed meaning' : 'Nghĩa giả lập $i',
          'review_status': 'approved',
          'custom_deck_id': isCefr ? 'CEFR_A1' : _topicId,
        },
    ],
  };
}

VocabularyCatalogPage _page(VocabularyTopicSummary row) =>
    VocabularyCatalogPage(items: [row], totalTopics: 1, nextOffset: null,
        releaseDescription: row.releaseDescription);

List<int> _ids(bool cefr, int count) =>
    List.generate(count, (i) => (cefr ? 1 : 101) + i);

Map<String, UserDeckProgress> _decks() => {
  'A1': UserDeckProgress(deckId: 'A1', totalCards: 40,
      catalogCollection: 'cefr', contentWordIds: _ids(true, 40)),
  _topicId: UserDeckProgress(deckId: _topicId, totalCards: 20,
      catalogCollection: 'expandedTopic', catalogLessonId: _ie.lessonId,
      contentWordIds: _ids(false, 20)),
};

VocabularyPracticeScore _receipt(_Case profile, bool cefr) {
  final total = cefr ? 5 : 20;
  final binding = profile.legacy ? null :
      VocabularyPracticeSourceBinding.fromTopic(_topic(cefr ? _ce : _ie))!;
  return VocabularyPracticeScore(
    attemptId: '${profile.id}-${cefr ? 'cefr' : 'ielts'}',
    deckId: cefr ? 'A1' : _topicId,
    kind: cefr ? _cefr : _ielts,
    correct: cefr ? profile.ceCorrect : profile.ieCorrect,
    total: total,
    completedAt: _now.subtract(
      Duration(minutes: cefr == profile.ceNewer ? 10 : 20)),
    sourceBinding: binding,
    questionWordIds: binding == null ? null : _ids(cefr, total),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late UserScope scope;
  late VocabularyPracticeScoreRepository receipts;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    scope = UserScope.forTesting()..selectForTesting('fixture-profile');
    receipts = VocabularyPracticeScoreRepository(
        storage: UserScopedStorage(scope: scope));
  });
  tearDown(() => scope.dispose());

  for (final profile in _profiles) {
    test('REC-MATRIX ${profile.id}', () async {
      await receipts.record(_receipt(profile, true));
      await receipts.record(_receipt(profile, false));
      final resolver = VocabularyReviewRecommendation(
        decks: _decks(),
        scope: scope,
        now: () => _now,
        readCefrPage: (_) async => _page(_ce),
        readPage: (_, __) async => _page(_ie),
        readTopic: (row) async {
          if (profile.changeOwner) {
            scope.selectForTesting('different-fixture-owner');
          }
          return _topic(row, drift: profile.drift);
        },
      );
      final stopwatch = Stopwatch()..start();
      final result = await resolver.suggest(
        profile.allowed,
        hybrid: HybridReviewPreferences(
            skills: profile.skills, goal: profile.goal),
        readFreshDecks: () async => _decks(),
      );
      stopwatch.stop();
      final hybrid = result?.reason.contains(
          'Hybrid theo dữ liệu học hiện có') ?? false;
      final actualId = result?.lesson.id;
      // ignore: avoid_print
      print('REC_MATRIX ${jsonEncode({
        'id': profile.id,
        'cefrCorrect': profile.ceCorrect,
        'cefrTotal': 5,
        'ieltsCorrect': profile.ieCorrect,
        'ieltsTotal': 20,
        'expected': profile.winner,
        'actual': actualId,
        'expectedHybrid': profile.hybrid,
        'actualHybrid': hybrid,
        'fixtureLookupUs': stopwatch.elapsedMicroseconds,
      })}');
      expect(actualId, profile.winner);
      expect(hybrid, profile.hybrid);
      if (result == null) return;
      expect(result.lesson.route, '/ielts-topic');
      expect(result.lesson.extra,
          same(actualId == 'A1' ? _ce : _ie));
      expect(result.revalidateHybrid != null, profile.hybrid);
      if (profile.hybrid) {
        expect(await result.revalidateHybrid!(), isTrue);
      }
      if (profile.legacy) {
        expect(result.reason, contains('chưa đối chiếu phiên bản hiện tại'));
      } else {
        expect(result.reason, isNot(contains('chưa đối chiếu phiên bản hiện tại')));
      }
    });
  }
}
