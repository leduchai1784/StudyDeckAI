import '../core/storage/user_scope.dart';
import '../core/storage/user_scoped_storage.dart';
import '../features/learning/topic_flashcard_entry.dart';
import '../models/edu_word.dart';
import '../models/user_deck_progress.dart';
import '../models/vocabulary_catalog.dart';
import '../models/vocabulary_completeness.dart';
import 'cloud_learning_catalog.dart';
import 'entry_check_recommendation.dart';
import 'first_lesson_service.dart';
import 'grammar_review_recommendation.dart';
import 'original_reading_review_recommendation.dart';
import 'original_reading_typed_review_recommendation.dart';
import 'original_grammar_review_recommendation.dart';
import 'original_dictation_review_recommendation.dart';
import 'original_listening_review_recommendation.dart';
import 'practice_review_deadline.dart';
import 'reading_review_recommendation.dart';
import 'vocabulary_practice_score_repository.dart';

typedef VocabularyReviewHistoryReader = Future<List<VocabularyPracticeScore>> Function(
    VocabularyPracticeKind kind);
typedef VocabularyReviewCefrPageReader = Future<VocabularyCatalogPage> Function(int offset);
typedef VocabularyReviewPageReader = Future<VocabularyCatalogPage> Function(
    VocabularyCollection collection, int offset);
typedef VocabularyReviewTopicReader = Future<Map<String, dynamic>> Function(
    VocabularyTopicSummary summary);

/// A small rule-based review signal from original scored practice rounds.
/// Optional Grammar and Reading reviews share this deadline, not new budgets.
/// No rates are compared between skills, no learner level or mastery is inferred,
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
            readTopic ?? CloudLearningCatalog.instance.vocabularyTopic;

  final UserLease _lease;
  final Map<String, UserDeckProgress> _decks;
  final DateTime Function() _now;
  final Duration _maxWait;
  final Duration Function()? _monotonicNow;
  final VocabularyReviewHistoryReader _readHistory;
  final VocabularyReviewCefrPageReader _readCefrPage;
  final VocabularyReviewPageReader _readPage;
  final VocabularyReviewTopicReader _readTopic;
  static const recentWindow = Duration(days: 14);
  static const defaultMaxWait = Duration(seconds: 3);

  Future<EntryCheckRecommendation?> suggest(
      Set<VocabularyPracticeKind> allowed, {
      GrammarReviewRecommendation? grammar,
      ReadingReviewRecommendation? reading,
      OriginalDictationReviewRecommendation? dictation,
      OriginalListeningReviewRecommendation? listening,
  }) async {
    if (_lease.owner == null || !_lease.isCurrent ||
        (allowed.isEmpty && grammar == null && reading == null && dictation == null && listening == null)) {
      return null;
    }
    // A local original Reading review is considered only under the same
    // Reading skill filter as its separate server-exact counterpart.
    final originalReading = reading == null ? null :
        OriginalReadingReviewRecommendation(scope: _lease.scope, now: _now);
    final typedReading = reading == null ? null :
        OriginalReadingTypedReviewRecommendation(scope: _lease.scope, now: _now);
    final originalGrammar = grammar == null ? null :
        OriginalGrammarReviewRecommendation(scope: _lease.scope, now: _now);
    final now = _now().toUtc();
    final deadline = PracticeReviewDeadline(_maxWait, monotonicNow: _monotonicNow);
    final candidates = <({
      DateTime timestamp,
      int priority,
      Future<EntryCheckRecommendation?> Function() resolve,
    })>[];
    for (final kind in VocabularyPracticeKind.values.where(allowed.contains)) {
      try {
        final rows = await deadline.run(() => _readHistory(kind));
        _lease.validate(writing: true);
        if (deadline.expired) return null;
        final candidate = _latestMissed(rows, kind, now);
        if (candidate != null) {
          candidates.add((
            timestamp: candidate.completedAt,
            priority: kind.index,
            resolve: () => _resolve(candidate, deadline),
          ));
        }
      } catch (_) {
        // An unreadable history is not a score of zero.
        if (!_lease.isCurrent || deadline.expired) return null;
      }
    }
    final grammarReview = grammar;
    if (grammarReview != null) {
      try {
        final candidate = await grammarReview.readCandidate(deadline, now);
        _lease.validate(writing: true);
        if (deadline.expired) return null;
        if (candidate != null) {
          candidates.add((
            timestamp: candidate.receivedAt,
            priority: VocabularyPracticeKind.values.length,
            resolve: () => grammarReview.resolve(candidate, deadline, now: _now),
          ));
        }
      } catch (_) {
        if (!_lease.isCurrent || deadline.expired) return null;
      }
    }
    final readingReview = reading;
    if (readingReview != null) {
      try {
        final candidate = await readingReview.readCandidate(deadline, now);
        _lease.validate(writing: true);
        if (deadline.expired) return null;
        if (candidate != null) {
          candidates.add((
            timestamp: candidate.receivedAt,
            priority: VocabularyPracticeKind.values.length + 1,
            resolve: () => readingReview.resolve(candidate, deadline),
          ));
        }
      } catch (_) {
        if (!_lease.isCurrent || deadline.expired) return null;
      }
    }
    if (originalReading != null) {
      try {
        final candidate = await originalReading.readCandidate(deadline, now);
        _lease.validate(writing: true);
        if (deadline.expired) return null;
        if (candidate != null) {
          candidates.add((
            timestamp: candidate.receivedAt,
            priority: VocabularyPracticeKind.values.length + 2,
            resolve: () => originalReading.resolve(candidate, deadline),
          ));
        }
      } catch (_) {
        // Corrupt, stale or unavailable original history is not a zero score.
        if (!_lease.isCurrent || deadline.expired) return null;
      }
    }
    if (typedReading != null) {
      try {
        final candidate = await typedReading.readCandidate(deadline, now);
        _lease.validate(writing: true);
        if (deadline.expired) return null;
        if (candidate != null) {
          candidates.add((
            timestamp: candidate.receivedAt,
            priority: VocabularyPracticeKind.values.length + 6,
            resolve: () => typedReading.resolve(candidate, deadline),
          ));
        }
      } catch (_) {
        if (!_lease.isCurrent || deadline.expired) return null;
      }
    }
    if (originalGrammar != null) {
      try {
        final candidate = await originalGrammar.readCandidate(deadline, now);
        _lease.validate(writing: true);
        if (deadline.expired) return null;
        if (candidate != null) {
          candidates.add((
            timestamp: candidate.receivedAt,
            priority: VocabularyPracticeKind.values.length + 3,
            resolve: () => originalGrammar.resolve(candidate, deadline),
          ));
        }
      } catch (_) {
        if (!_lease.isCurrent || deadline.expired) return null;
      }
    }
    if (dictation != null && dictation.owns(_lease)) {
      try {
        final candidate = await dictation.readCandidate(deadline, now);
        _lease.validate(writing: true);
        if (deadline.expired) return null;
        if (candidate != null) {
          candidates.add((
            timestamp: candidate.completedAt,
            priority: VocabularyPracticeKind.values.length + 4,
            resolve: () => dictation.resolve(candidate, deadline),
          ));
        }
      } catch (_) {
        if (!_lease.isCurrent || deadline.expired) return null;
      }
    }
    if (listening != null && listening.owns(_lease)) {
      try {
        final candidate = await listening.readCandidate(deadline, now);
        _lease.validate(writing: true);
        if (deadline.expired) return null;
        if (candidate != null) {
          candidates.add((
            timestamp: candidate.submittedAt,
            priority: VocabularyPracticeKind.values.length + 5,
            resolve: () => listening.resolve(candidate, deadline),
          ));
        }
      } catch (_) {
        if (!_lease.isCurrent || deadline.expired) return null;
      }
    }
    // Most recent need, not a comparison of different test percentages.
    candidates.sort((a, b) {
      final date = b.timestamp.compareTo(a.timestamp);
      return date != 0 ? date : a.priority.compareTo(b.priority);
    });
    for (final candidate in candidates) {
      try {
        final suggestion = await candidate.resolve();
        _lease.validate(writing: true);
        if (deadline.expired) return null;
        if (suggestion != null) return suggestion;
      } catch (_) {
        if (!_lease.isCurrent || deadline.expired) return null;
      }
    }
    return null;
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
      final prior = latest[row.deckId];
      if (prior == null) {
        latest[row.deckId] = row;
      } else if (prior.completedAt == row.completedAt &&
          (prior.correct != row.correct || prior.total != row.total)) {
        // Simultaneous conflicting evidence cannot choose a review target.
        tied.add(row.deckId);
      }
    }
    final eligible = latest.values.where((row) =>
        !tied.contains(row.deckId) &&
        !row.completedAt.isAfter(now) &&
        !row.completedAt.isBefore(now.subtract(recentWindow)) &&
        row.total - row.correct >= 2);
    // At most one candidate per kind. If its current catalog ID is absent,
    // try the other kind or the original rule, not an unbounded old score scan.
    return eligible.firstOrNull;
  }

  Future<EntryCheckRecommendation?> _resolve(VocabularyPracticeScore score,
      PracticeReviewDeadline deadline) async {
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
      final progress = _decks[score.deckId.toUpperCase()];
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
    final topic = await deadline.run(() => _readTopic(selectedSummary));
    _lease.validate(writing: true);
    if (topic['id'] != score.deckId ||
        topic['title'] is! String ||
        (topic['title'] as String).trim().isEmpty ||
        topic['words'] is! List ||
        (topic['words'] as List).isEmpty ||
        isVocabularyTopicPreview(topic) ||
        const ['pending', 'pending_review', 'rejected']
            .contains(topic['review_status'])) {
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
    final kindLabel = score.kind == VocabularyPracticeKind.cefr ? 'CEFR' : 'IELTS';
    return EntryCheckRecommendation(
      FirstLessonSuggestion(
        id: score.deckId,
        title: topic['title'] as String,
        route: '/ielts-topic',
        extra: selectedSummary,
      ),
      'Lần luyện từ vựng $kindLabel gần đây, bạn đúng '
      '${score.correct}/${score.total} câu trong bộ này. '
      'Ôn lại bộ từ để luyện thêm.',
    );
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
