import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../core/storage/user_scope.dart';
import '../core/storage/user_scoped_storage.dart';
import '../features/learning/topic_flashcard_entry.dart';
import '../models/edu_word.dart';
import '../models/user_deck_progress.dart';
import '../models/vocabulary_catalog.dart';
import '../models/vocabulary_completeness.dart';
import 'cloud_learning_catalog.dart';
import 'current_dictation_review_recommendation.dart';
import 'entry_check_recommendation.dart';
import 'first_lesson_service.dart';
import 'grammar_review_recommendation.dart';
import 'hybrid_review_ranker.dart';
import 'ipa_exact_review_recommendation.dart';
import 'original_dictation_review_recommendation.dart';
import 'original_listening_review_recommendation.dart';
import 'practice_review_deadline.dart';
import 'reading_review_recommendation.dart';
import 'vocabulary_practice_score_repository.dart';
import 'vocabulary_practice_source.dart';

typedef VocabularyReviewHistoryReader = Future<List<VocabularyPracticeScore>> Function(
    VocabularyPracticeKind kind);
typedef VocabularyReviewCefrPageReader = Future<VocabularyCatalogPage> Function(int offset);
typedef VocabularyReviewPageReader = Future<VocabularyCatalogPage> Function(
    VocabularyCollection collection, int offset);
typedef VocabularyReviewTopicReader = Future<Map<String, dynamic>> Function(
    VocabularyTopicSummary summary);

typedef _ReviewResolution = ({
  EntryCheckRecommendation suggestion,
  String sourceKey,
});
typedef _ReviewOption = ({
  HybridReviewInput evidence,
  String receiptKey,
  Future<_ReviewResolution?> Function(bool verifyHybrid) resolve,
});
typedef _ReviewChoice = ({
  _ReviewOption option,
  _ReviewResolution result,
  bool ranked,
});

/// A bounded review signal from original scored practice rounds.
/// Optional Grammar and Reading reviews share this deadline, not new budgets.
/// Hybrid can compare observed missed-practice signals, never proficiency;
/// no learner level or mastery is inferred,
/// and no result or checkpoint is written during recommendation.
class VocabularyReviewRecommendation {
  VocabularyReviewRecommendation({
    required Map<String, UserDeckProgress> decks,
    UserScope? scope,
    DateTime Function()? now,
    Duration maxWait = defaultMaxWait,
    Duration Function()? monotonicNow,
    VocabularyReviewHistoryReader? readHistory,
    VocabularyReviewCefrPageReader? readCefrPage,
    VocabularyReviewPageReader? readPage,
    VocabularyReviewTopicReader? readTopic,
  })  : _lease = (scope ?? UserScope.instance).capture(),
        _decks = Map.unmodifiable(decks),
        _now = now ?? DateTime.now,
        _maxWait = maxWait,
        _monotonicNow = monotonicNow,
        _readHistory = readHistory ??
            VocabularyPracticeScoreRepository(
                    storage: UserScopedStorage(scope: scope))
                .readHistory,
        _readCefrPage = readCefrPage ??
            ((offset) => CloudLearningCatalog.instance
                .combinedCefrPage(offset: offset)),
        _readPage = readPage ??
            ((collection, offset) => CloudLearningCatalog.instance
                .vocabularyPage(collection, offset: offset)),
        _readTopic =
            readTopic ?? CloudLearningCatalog.instance.vocabularyTopic,
        _readFreshTopic = readTopic ??
            ((summary) => CloudLearningCatalog().vocabularyTopic(summary));

  final UserLease _lease;
  final Map<String, UserDeckProgress> _decks;
  final DateTime Function() _now;
  final Duration _maxWait;
  final Duration Function()? _monotonicNow;
  final VocabularyReviewHistoryReader _readHistory;
  final VocabularyReviewCefrPageReader _readCefrPage;
  final VocabularyReviewPageReader _readPage;
  final VocabularyReviewTopicReader _readTopic, _readFreshTopic;
  static const recentWindow = Duration(days: 14);
  static const defaultMaxWait = Duration(seconds: 3);

  Future<EntryCheckRecommendation?> suggest(
      Set<VocabularyPracticeKind> allowed, {
      GrammarReviewRecommendation? grammar,
      ReadingReviewRecommendation? reading,
      OriginalDictationReviewRecommendation? dictation,
      CurrentDictationReviewRecommendation? currentDictation,
      IpaExactReviewRecommendation? ipa,
      OriginalListeningReviewRecommendation? listening,
      HybridReviewPreferences? hybrid,
      Future<Map<String, UserDeckProgress>> Function()? readFreshDecks,
      Future<bool> Function()? validateHybridContext,
  }) async {
    final choice = await _choose(allowed, grammar: grammar, reading: reading,
        currentDictation: currentDictation, ipa: ipa, hybrid: hybrid, decks: _decks);
    if (choice == null || !_lease.isCurrent) return null;
    final suggestion = choice.result.suggestion;
    if (!choice.ranked || hybrid == null) return suggestion;
    // A displayed Hybrid choice carries no new route permission. At tap,
    // rerank from fresh local evidence and current source/access, then accept
    // only the same exact winner. Never place a receipt in the route extra.
    return EntryCheckRecommendation(suggestion.lesson,
        'Hybrid theo dữ liệu học hiện có. ${suggestion.reason}',
        revalidateHybrid: () async {
          if (!_lease.isCurrent || _lease.owner == null) return false;
          try {
            final deadline = PracticeReviewDeadline(_maxWait,
                monotonicNow: _monotonicNow);
            if (validateHybridContext != null &&
                !await deadline.run(validateHybridContext)) {
              return false;
            }
            if (!_lease.isCurrent || deadline.expired) return false;
            final freshDecks = readFreshDecks == null
                ? _decks : await deadline.run(readFreshDecks);
            if (!_lease.isCurrent || deadline.expired) return false;
            final next = await _choose(allowed, grammar: grammar, reading: reading,
                currentDictation: currentDictation, ipa: ipa, hybrid: hybrid,
                decks: freshDecks, deadline: deadline);
            return _lease.isCurrent && !deadline.expired && next != null &&
                next.ranked &&
                next.option.evidence.id == choice.option.evidence.id &&
                next.option.receiptKey == choice.option.receiptKey &&
                next.result.sourceKey == choice.result.sourceKey &&
                next.result.suggestion.lesson.id == suggestion.lesson.id &&
                next.result.suggestion.lesson.route == suggestion.lesson.route &&
                next.result.suggestion.reason == suggestion.reason &&
                _sameTypedReview(suggestion.lesson.extra,
                    next.result.suggestion.lesson.extra);
          } catch (_) {
            return false;
          }
        });
  }

  static bool _sameTypedReview(Object? shown, Object? fresh) {
    if (shown is IpaExactReviewLaunch || fresh is IpaExactReviewLaunch) {
      return shown is IpaExactReviewLaunch && fresh is IpaExactReviewLaunch &&
          shown.sameIdentity(fresh);
    }
    return true;
  }

  Future<_ReviewChoice?> _choose(
      Set<VocabularyPracticeKind> allowed, {
      required GrammarReviewRecommendation? grammar,
      required ReadingReviewRecommendation? reading,
      required CurrentDictationReviewRecommendation? currentDictation,
      required IpaExactReviewRecommendation? ipa,
      required HybridReviewPreferences? hybrid,
      required Map<String, UserDeckProgress> decks,
      PracticeReviewDeadline? deadline,
  }) async {
    if (_lease.owner == null || !_lease.isCurrent ||
        (allowed.isEmpty && grammar == null && reading == null &&
            currentDictation == null && ipa == null)) {
      return null;
    }
    // Historical original practice receipts are retained, but their bundled
    // lesson routes no longer form an eligible recommendation candidate.
    final now = _now().toUtc();
    final budget = deadline ??
        PracticeReviewDeadline(_maxWait, monotonicNow: _monotonicNow);
    final candidates = <_ReviewOption>[];
    for (final kind in VocabularyPracticeKind.values.where(allowed.contains)) {
      try {
        final rows = await budget.run(() => _readHistory(kind));
        _lease.validate(writing: true);
        if (budget.expired) return null;
        final candidate = _latestMissed(rows, kind, now);
        if (candidate != null) {
          candidates.add((
            evidence: HybridReviewInput(
              id: '${kind.name}:${candidate.attemptId}',
              skill: kind.name, timestamp: candidate.completedAt,
              tieOrder: kind.index,
              // Provisional only until _resolve proves exact current source
              // and checkpoint membership. V1 history never supplies missRate.
              missRate: candidate.hasExactSource
                  ? (candidate.total - candidate.correct) / candidate.total
                  : null,
            ),
            receiptKey: jsonEncode(candidate.toJson()),
            resolve: (verifyHybrid) => _resolve(candidate, budget, decks,
                verifyLatest: verifyHybrid),
          ));
        }
      } catch (_) {
        // An unreadable history is not a score of zero.
        if (!_lease.isCurrent || budget.expired) return null;
      }
    }
    final grammarReview = grammar;
    if (grammarReview != null) {
      try {
        final candidate = await grammarReview.readCandidate(budget, now);
        _lease.validate(writing: true);
        if (budget.expired) return null;
        if (candidate != null) {
          candidates.add((
            evidence: HybridReviewInput(
              id: 'grammar:${candidate.attemptId}', skill: 'grammar',
              timestamp: candidate.receivedAt,
              tieOrder: VocabularyPracticeKind.values.length,
              // Existing Grammar rule opens a numeric index; until the
              // independently verified stable launch exists, it is not
              // an eligible Hybrid action. Preserve the rule fallback.
            ),
            receiptKey: jsonEncode(candidate.toJson()),
            resolve: (_) async {
              final suggestion = await grammarReview.resolve(candidate, budget, now: _now);
              return suggestion == null ? null :
                  (suggestion: suggestion, sourceKey: jsonEncode([
                    candidate.subtopicId, candidate.contentFingerprint,
                    suggestion.lesson.extra,
                  ]));
            },
          ));
        }
      } catch (_) {
        if (!_lease.isCurrent || budget.expired) return null;
      }
    }
    final readingReview = reading;
    if (readingReview != null) {
      try {
        final candidate = await readingReview.readCandidate(budget, now);
        _lease.validate(writing: true);
        if (budget.expired) return null;
        if (candidate != null) {
          candidates.add((
            evidence: HybridReviewInput(
              id: 'reading:${candidate.attemptId}', skill: 'reading',
              timestamp: candidate.receivedAt,
              tieOrder: VocabularyPracticeKind.values.length + 1,
              // Blank questions never become a miss-rate denominator.
              missRate: candidate.answeredCount == null || candidate.answeredCount == 0
                  ? null : (candidate.answeredCount! - candidate.correct) /
                      candidate.answeredCount!,
            ),
            receiptKey: jsonEncode(candidate.toJson()),
            resolve: (_) async {
              final suggestion = await readingReview.resolve(candidate, budget);
              return suggestion == null ? null :
                  (suggestion: suggestion, sourceKey: suggestion.lesson.id);
            },
          ));
        }
      } catch (_) {
        if (!_lease.isCurrent || budget.expired) return null;
      }
    }
    final dictationReview = currentDictation;
    if (dictationReview != null) {
      try {
        final candidate = await dictationReview.readCandidate(budget, now);
        _lease.validate(writing: true);
        if (budget.expired) return null;
        if (candidate != null) {
          candidates.add((
            evidence: HybridReviewInput(
              id: 'dictation:${candidate.attemptId}', skill: 'dictation',
              timestamp: candidate.completedAt,
              tieOrder: VocabularyPracticeKind.values.length + 2,
              missRate: (candidate.checkedCount - candidate.exactCount) /
                  candidate.checkedCount,
            ),
            receiptKey: jsonEncode(candidate.toJson()),
            resolve: (_) async {
              final suggestion = await dictationReview.resolve(candidate, budget);
              final launch = suggestion?.lesson.extra;
              return suggestion == null || launch is! CurrentDictationReviewLaunch
                  ? null : (suggestion: suggestion, sourceKey: launch.sourceFingerprint);
            },
          ));
        }
      } catch (_) {
        if (!_lease.isCurrent || budget.expired) return null;
      }
    }
    if (ipa != null) {
      try {
        final candidate = await ipa.readCandidate(budget, now);
        _lease.validate(writing: true);
        if (budget.expired) return null;
        if (candidate != null) {
          candidates.add((
            evidence: HybridReviewInput(
              id: 'ipa:${candidate.attemptId}', skill: 'ipa',
              timestamp: candidate.completedAt,
              tieOrder: VocabularyPracticeKind.values.length + 3,
              // Completed original answer choices, never a Listening band.
              missRate: (candidate.total - candidate.correct) / candidate.total,
            ),
            receiptKey: jsonEncode([candidate.attemptId, candidate.categoryId,
                candidate.completedAt.toIso8601String(), candidate.correct,
                candidate.total, candidate.contentFingerprint]),
            resolve: (_) async {
              final suggestion = await ipa.resolve(candidate, budget);
              final launch = suggestion?.lesson.extra;
              return suggestion == null || launch is! IpaExactReviewLaunch
                  ? null : (suggestion: suggestion, sourceKey: launch.sourceFingerprint);
            },
          ));
        }
      } catch (_) {
        if (!_lease.isCurrent || budget.expired) return null;
      }
    }
    // Stable existing recency policy also owns the truthful fallback.
    candidates.sort((a, b) {
      final date = b.evidence.timestamp.compareTo(a.evidence.timestamp);
      return date != 0 ? date :
          a.evidence.tieOrder.compareTo(b.evidence.tieOrder);
    });
    // Do not hydrate extra catalogs if the known evidence cannot support a
    // Hybrid choice at all. This preserves the ordinary one-candidate path.
    final attemptHybrid = hybrid != null && HybridReviewRanker.choose(
        candidates.where((item) => item.evidence.skill != 'grammar')
            .map((item) => item.evidence).toList(), hybrid) != null;
    final resolved = <_ReviewChoice>[];
    for (final candidate in candidates) {
      try {
        final result = await candidate.resolve(attemptHybrid);
        _lease.validate(writing: true);
        if (budget.expired) return null;
        if (result != null) {
          final choice = (option: candidate, result: result, ranked: false);
          if (!attemptHybrid) return choice;
          resolved.add(choice);
        }
      } catch (_) {
        if (!_lease.isCurrent || budget.expired) return null;
      }
    }
    if (resolved.isEmpty) return null;
    final rankable = resolved.where((item) =>
        item.option.evidence.skill != 'grammar').toList();
    final winner = hybrid == null ? null : HybridReviewRanker.choose(
        rankable.map((item) => item.option.evidence).toList(), hybrid);
    if (winner == null) return resolved.first;
    final choice = resolved.singleWhere((item) => item.option.evidence.id == winner);
    return (option: choice.option, result: choice.result, ranked: true);
  }

  static int _recentFirst(VocabularyPracticeScore a,
      VocabularyPracticeScore b) {
    final date = b.completedAt.compareTo(a.completedAt);
    if (date != 0) return date;
    final kind = a.kind.index.compareTo(b.kind.index);
    if (kind != 0) return kind;
    final deck = a.deckId.compareTo(b.deckId);
    return deck != 0 ? deck : a.attemptId.compareTo(b.attemptId);
  }

  static VocabularyPracticeScore? _latestMissed(
      List<VocabularyPracticeScore> rows, VocabularyPracticeKind kind,
      DateTime now) {
    if (rows.length > VocabularyPracticeScoreRepository.historyLimit) {
      return null;
    }
    final ids = <String>{};
    final latest = <String, VocabularyPracticeScore>{};
    final tied = <String>{};
    for (final row in rows.toList()..sort(_recentFirst)) {
      if (row.kind != kind || !ids.add(row.attemptId)) return null;
      // A newer unbound CEFR alias must suppress an older bound weak round.
      final key = kind == VocabularyPracticeKind.cefr &&
              row.deckId.startsWith('CEFR_') &&
              cefrLevels.contains(row.deckId.substring(5))
          ? row.deckId.substring(5) : row.deckId;
      final prior = latest[key];
      if (prior == null) {
        latest[key] = row;
      } else if (prior.completedAt == row.completedAt &&
          (prior.correct != row.correct || prior.total != row.total ||
              jsonEncode(prior.sourceBinding?.toJson()) !=
                  jsonEncode(row.sourceBinding?.toJson()) ||
              jsonEncode(prior.questionWordIds) != jsonEncode(row.questionWordIds))) {
        // Simultaneous conflicting evidence cannot choose a review target.
        tied.add(key);
      }
    }
    final eligible = latest.entries.where((entry) {
      final row = entry.value;
      return !tied.contains(entry.key) &&
        !row.completedAt.isAfter(now) &&
        !row.completedAt.isBefore(now.subtract(recentWindow)) &&
        row.total - row.correct >= 2;
    }).map((entry) => entry.value);
    // At most one candidate per kind. If its current catalog ID is absent,
    // try the other kind or the original rule, not an unbounded old score scan.
    return eligible.firstOrNull;
  }

  Future<_ReviewResolution?> _resolve(VocabularyPracticeScore score,
      PracticeReviewDeadline deadline, Map<String, UserDeckProgress> decks,
      {required bool verifyLatest}) async {
    final VocabularyTopicSummary? summary;
    if (score.kind == VocabularyPracticeKind.cefr) {
      if (!cefrLevels.contains(score.deckId)) return null;
      summary = await _uniqueSummary(
        deadline,
        _readCefrPage,
        (row) => row.collection.isCefr &&
            row.cefrLevel == score.deckId &&
            row.lessonId == 'combined-cefr-${score.deckId}',
      );
    } else {
      // Topic receipts use the external payload ID. The already scoped deck
      // checkpoint carries the exact public catalog UUID + collection.
      final progress = decks[score.deckId.toUpperCase()];
      if (progress == null ||
          progress.deckId.toUpperCase() != score.deckId.toUpperCase() ||
          progress.catalogLessonId == null) {
        return null;
      }
      final collection = VocabularyCollection.values.where((value) =>
          !value.isCefr && value.name == progress.catalogCollection).firstOrNull;
      if (collection == null) return null;
      summary = await _uniqueSummary(
          deadline,
          (offset) => _readPage(collection, offset),
          (row) => row.collection == collection &&
              row.lessonId == progress.catalogLessonId);
    }
    final selectedSummary = summary;
    if (selectedSummary == null) return null;
    _lease.validate(writing: true);
    final topic = await deadline.run(() => score.hasExactSource
        ? _readFreshTopic(selectedSummary) : _readTopic(selectedSummary));
    _lease.validate(writing: true);
    if (topic['id'] != score.deckId ||
        topic['title'] is! String ||
        (topic['title'] as String).trim().isEmpty ||
        topic['words'] is! List ||
        (topic['words'] as List).isEmpty ||
        isVocabularyTopicPreview(topic) ||
        (const ['pending', 'pending_review', 'rejected']
            .contains(topic['review_status']) &&
            !isOwnerApprovedPendingExpandedTopic(topic, selectedSummary.collection))) {
      return null;
    }
    final ids = <int>{};
    for (final raw in (topic['words'] as List).cast<Map<String, dynamic>>()) {
      if (raw['id'] is! int || !ids.add(raw['id'] as int)) return null;
      final word = EduWord.fromJson(raw);
      if (word.title.isEmpty) return null;
    }
    if (score.kind == VocabularyPracticeKind.ielts &&
        (topic['catalog_lesson_id'] != selectedSummary.lessonId ||
            topic['catalog_collection'] != selectedSummary.collection.name)) {
      return null;
    }
    final binding = score.sourceBinding;
    if (binding != null) {
      final current = VocabularyPracticeSourceBinding.fromTopic(topic);
      final checkpoint = decks[score.deckId.toUpperCase()];
      if (current == null || !binding.sameSource(current) ||
          !_matchesCurrentSummary(selectedSummary, topic) ||
          checkpoint == null ||
          checkpoint.deckId.toUpperCase() != score.deckId.toUpperCase() ||
          checkpoint.contentWordIds == null ||
          !binding.sameMembership(checkpoint.contentWordIds!) ||
          (score.kind == VocabularyPracticeKind.cefr &&
              checkpoint.catalogCollection != 'cefr') ||
          (score.kind == VocabularyPracticeKind.ielts &&
              (checkpoint.catalogCollection != selectedSummary.collection.name ||
                  checkpoint.catalogLessonId != selectedSummary.lessonId))) {
        // A changed source is not the scored deck. Do not degrade a bound
        // receipt into an unbound weak signal or attribute it to new words.
        return null;
      }
    }
    // The receipt may change while the current catalog is being hydrated,
    // even when only a single eligible rule candidate exists.
    final latest = _latestMissed(await deadline.run(() => _readHistory(score.kind)),
        score.kind, _now().toUtc());
    _lease.validate(writing: true);
    if (deadline.expired || latest == null ||
        jsonEncode(latest.toJson()) != jsonEncode(score.toJson())) {
      return null;
    }
    var sourceKey = '';
    if (verifyLatest) {
      // The current public route is rechecked at display and tap. This does
      // V1 still does not bind the old attempt; V2 was independently checked above.
      Object summaryKey(VocabularyTopicSummary summary) => [
        summary.collection.name, summary.courseId, summary.lessonId,
        summary.orderIndex, summary.releaseDescription, summary.cefrLevel,
        for (final source in summary.sources) summaryKey(source),
      ];
      sourceKey = sha256.convert(utf8.encode(jsonEncode([
        summaryKey(selectedSummary),
        for (final raw in (topic['words'] as List).cast<Map<String, dynamic>>())
          EduWord.fromJson(raw).toJson(),
      ]))).toString();
    }
    final kindLabel = score.kind == VocabularyPracticeKind.cefr ? 'CEFR' : 'IELTS';
    final suggestion = EntryCheckRecommendation(
      FirstLessonSuggestion(
        id: score.deckId,
        title: topic['title'] as String,
        route: '/ielts-topic',
        extra: selectedSummary,
      ),
      'Lần luyện nghĩa từ vựng $kindLabel gần đây, bạn đúng '
      '${score.correct}/${score.total} câu. '
      '${binding == null ? 'Kết quả lượt trước, chưa đối chiếu phiên bản hiện tại. ' : ''}'
      'Ôn lại bộ từ để luyện thêm.',
    );
    return (suggestion: suggestion, sourceKey: sourceKey);
  }

  static bool _matchesCurrentSummary(
      VocabularyTopicSummary summary, Map<String, dynamic> topic) {
    String release(VocabularyTopicSummary row) =>
        sha256.convert(utf8.encode(row.releaseDescription)).toString();
    bool matches(VocabularyTopicSummary row, Map source) =>
        source['catalog_collection'] == row.collection.name &&
        source['catalog_course_id'] == row.courseId &&
        source['catalog_lesson_id'] == row.lessonId &&
        source['catalog_release_fingerprint'] == release(row);
    if (summary.sources.isEmpty) return matches(summary, topic);
    final sources = topic['catalog_source_topics'];
    if (sources is! List || sources.length != summary.sources.length) {
      return false;
    }
    for (var i = 0; i < sources.length; i++) {
      final source = sources[i];
      if (source is! Map || !matches(summary.sources[i], source)) return false;
    }
    return true;
  }

  Future<VocabularyTopicSummary?> _uniqueSummary(
      PracticeReviewDeadline deadline,
      Future<VocabularyCatalogPage> Function(int offset) read,
      bool Function(VocabularyTopicSummary row) match) async {
    VocabularyTopicSummary? found;
    String? release;
    int? total;
    final seen = <String>{};
    var offset = 0;
    // Bounded summary paging, no bulk word hydration. Reject incomplete,
    // ambiguous or changed release rather than guessing by title.
    for (var pageIndex = 0; pageIndex < 20; pageIndex++) {
      _lease.validate(writing: true);
      final page = await deadline.run(() => read(offset));
      _lease.validate(writing: true);
      if ((release != null && release != page.releaseDescription) ||
          (total != null && total != page.totalTopics) ||
          page.totalTopics < 0 ||
          page.items.length + offset > page.totalTopics) {
        return null;
      }
      release = page.releaseDescription;
      total = page.totalTopics;
      for (final row in page.items) {
        if (row.releaseDescription != release ||
            row.orderIndex != seen.length ||
            !seen.add(row.lessonId)) {
          return null;
        }
        if (match(row)) {
          if (found != null) return null;
          found = row;
        }
      }
      final next = page.nextOffset;
      if (next == null) {
        return seen.length == total ? found : null;
      }
      if (next <= offset || next != seen.length) return null;
      offset = next;
    }
    return null;
  }
}
