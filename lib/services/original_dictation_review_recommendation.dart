import '../core/storage/user_scope.dart';
import '../core/storage/user_scoped_storage.dart';
import '../features/skills/listening/data/dictation_original_practice.dart';
import 'dictation_score_repository.dart';
import 'entry_check_recommendation.dart';
import 'first_lesson_service.dart';
import 'practice_review_deadline.dart';

typedef OriginalDictationHistoryReader = Future<List<DictationPracticeScore>> Function();

/// Owner-bound transient launch, not a Cloud entitlement or a retained answer
/// map. Only the exact current authored source may be opened.
class OriginalDictationReviewLaunch {
  OriginalDictationReviewLaunch._(
      this.lease, this.exerciseId, this._recheck);

  final UserLease lease;
  final String exerciseId;
  final Future<bool> Function() _recheck;

  bool get isCurrent => lease.owner != null && lease.isCurrent;

  Future<bool> revalidate() async {
    if (!isCurrent) return false;
    try {
      final result = await _recheck();
      return isCurrent && result;
    } catch (_) {
      return false;
    }
  }
}

/// Latest retained first-check receipt from an independently authored
/// Dictation theme. Actual incorrect checked sentences justify replay of
/// that exact theme, not a guess about which words were wrong. No proficiency,
/// IELTS listening score, official band or study-duration inference.
class OriginalDictationReviewRecommendation {
  OriginalDictationReviewRecommendation({
    UserScope? scope,
    DateTime Function()? now,
    OriginalDictationHistoryReader? readHistory,
  }) : _lease = (scope ?? UserScope.instance).capture(),
       _now = now ?? DateTime.now,
       _readHistory = readHistory ??
          DictationScoreRepository(storage: UserScopedStorage(scope: scope)).readHistory;

  final UserLease _lease;
  final DateTime Function() _now;
  final OriginalDictationHistoryReader _readHistory;
  static const recentWindow = Duration(days: 14);
  static const tapMaxWait = Duration(seconds: 3);

  bool owns(UserLease lease) =>
      _lease.owner != null && _lease.isCurrent && lease.isCurrent &&
      identical(_lease.scope, lease.scope) &&
      _lease.owner == lease.owner && _lease.generation == lease.generation;

  static bool same(DictationPracticeScore? a, DictationPracticeScore b) =>
      a != null &&
      a.attemptId == b.attemptId &&
      a.exerciseId == b.exerciseId &&
      a.completedAt == b.completedAt &&
      a.exactCount == b.exactCount &&
      a.checkedCount == b.checkedCount &&
      a.totalCount == b.totalCount &&
      a.wordMatchRatio == b.wordMatchRatio &&
      a.contentFingerprint == b.contentFingerprint;

  Future<DictationPracticeScore?> readCandidate(
      PracticeReviewDeadline deadline, DateTime now) async {
    if (_lease.owner == null || !_lease.isCurrent || deadline.expired) {
      return null;
    }
    final rows = await deadline.run(_readHistory);
    _lease.validate(writing: true);
    if (deadline.expired || rows.isEmpty ||
        rows.length > DictationScoreRepository.historyLimit) {
      return null;
    }
    final ordered = rows.toList()..sort((a, b) {
      final date = b.completedAt.compareTo(a.completedAt);
      return date == 0 ? a.attemptId.compareTo(b.attemptId) : date;
    });
    final ids = <String>{};
    final latest = <String, DictationPracticeScore>{};
    final tied = <String>{};
    for (final row in ordered) {
      if (!ids.add(row.attemptId) || deadline.expired) return null;
      // Select latest row before checking fingerprint or score. A later
      // incompatible or clean result must not expose old incorrect evidence.
      if (DictationOriginalPractice.exerciseById(row.exerciseId) == null) {
        continue;
      }
      final prior = latest[row.exerciseId];
      if (prior == null) {
        latest[row.exerciseId] = row;
      } else if (prior.completedAt == row.completedAt && !same(prior, row)) {
        tied.add(row.exerciseId);
      }
    }
    for (final entry in latest.entries) {
      if (deadline.expired) return null;
      final receipt = entry.value;
      final exercise = DictationOriginalPractice.exerciseById(entry.key)!;
      final fingerprint = dictationExerciseFingerprint(exercise);
      if (tied.contains(entry.key) ||
          fingerprint == null || receipt.contentFingerprint != fingerprint ||
          receipt.totalCount != exercise.sentences.length ||
          receipt.checkedCount - receipt.exactCount < 1 ||
          receipt.completedAt.isAfter(now) ||
          receipt.completedAt.isBefore(now.subtract(recentWindow))) {
        continue;
      }
      try {
        final verified = DictationPracticeScore.fromJson(receipt.toJson());
        if (same(verified, receipt) && !deadline.expired) return verified;
      } catch (_) {
        // Invalid exact source or receipt is not an invented score.
      }
    }
    return null;
  }

  Future<EntryCheckRecommendation?> resolve(DictationPracticeScore receipt,
      PracticeReviewDeadline deadline) async {
    if (!_lease.isCurrent || _lease.owner == null) return null;
    final latest = await readCandidate(deadline, _now().toUtc());
    if (deadline.expired || !_lease.isCurrent || !same(latest, receipt)) {
      return null;
    }
    final exercise = DictationOriginalPractice.exerciseById(receipt.exerciseId);
    if (exercise == null) return null;
    final launch = OriginalDictationReviewLaunch._(_lease, receipt.exerciseId, () async {
      final tapDeadline = PracticeReviewDeadline(tapMaxWait);
      final current = await readCandidate(tapDeadline, _now().toUtc());
      return !tapDeadline.expired && same(current, receipt);
    });
    final wrong = receipt.checkedCount - receipt.exactCount;
    return EntryCheckRecommendation(
      FirstLessonSuggestion(id: exercise.id, title: 'Chép chính tả · ${exercise.title}',
        route: '/dictation/studydeck-practice', extra: launch),
      'Lượt chép chính tả StudyDeck gần đây, bạn đúng '
      '${receipt.exactCount}/${receipt.checkedCount} câu đã kiểm tra '
      '(${receipt.checkedCount}/${receipt.totalCount} câu của bài), '
      '$wrong câu chưa đúng. Bạn có thể luyện lại chủ đề này.',
    );
  }
}
