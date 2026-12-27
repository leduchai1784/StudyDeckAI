import '../core/storage/user_scope.dart';
import '../features/skills/listening/data/listening_original_practice.dart';
import 'entry_check_recommendation.dart';
import 'first_lesson_service.dart';
import 'practice_review_deadline.dart';

typedef OriginalListeningLatestReader = Future<List<ListeningOriginalReceipt>> Function();

/// Transient owner-bound launch. It neither grants access to Cambridge exams
/// nor transports answers or a score into the next practice round.
class OriginalListeningReviewLaunch {
  OriginalListeningReviewLaunch._(this.lease, this.sourceId, this._recheck);

  final UserLease lease;
  final String sourceId;
  final Future<bool> Function() _recheck;

  bool get isCurrent => lease.owner != null && lease.isCurrent;

  Future<bool> revalidate() async {
    if (!isCurrent) return false;
    try {
      final ready = await _recheck();
      return isCurrent && ready;
    } catch (_) {
      return false;
    }
  }
}

/// Only a new explicitly submitted local StudyDeck Listening receipt can
/// justify replay. A legacy first-only receipt, blank-only round or clean
/// latest round never becomes a weakness. Both authored sets are separate.
class OriginalListeningReviewRecommendation {
  OriginalListeningReviewRecommendation({
    UserScope? scope,
    DateTime Function()? now,
    OriginalListeningLatestReader? readLatest,
  }) : _lease = (scope ?? UserScope.instance).capture(),
       _now = now ?? DateTime.now,
       _readLatest = readLatest ??
          (() => ListeningOriginalReceipt.loadLatestAll(scope ?? UserScope.instance));

  final UserLease _lease;
  final DateTime Function() _now;
  final OriginalListeningLatestReader _readLatest;
  static const recentWindow = Duration(days: 14);
  static const tapMaxWait = Duration(seconds: 3);

  bool owns(UserLease lease) =>
      _lease.owner != null && _lease.isCurrent && lease.isCurrent &&
      identical(_lease.scope, lease.scope) &&
      _lease.owner == lease.owner && _lease.generation == lease.generation;

  Future<ListeningOriginalReceipt?> readCandidate(
      PracticeReviewDeadline deadline, DateTime now) async {
    if (_lease.owner == null || !_lease.isCurrent || deadline.expired) {
      return null;
    }
    final rows = await deadline.run(_readLatest);
    _lease.validate(writing: true);
    if (deadline.expired || rows.length > ListeningOriginalPractice.sourceTotals.length) {
      return null;
    }
    final seen = <String>{};
    final candidates = <ListeningOriginalReceipt>[];
    for (final row in rows) {
      final total = ListeningOriginalPractice.sourceTotals[row.sourceId];
      if (deadline.expired || total == null || !seen.add(row.sourceId) ||
          !row.submittedAt.isUtc || row.total != total ||
          row.correct < 0 || row.wrong < 0 || row.blank < 0 ||
          row.correct + row.wrong + row.blank != total) {
        return null;
      }
      // Each row is already the latest receipt for exactly that set. Do not
      // scan first receipts or mistake unanswered questions for wrong answers.
      if (row.wrong > 0 && !row.submittedAt.isAfter(now) &&
          !row.submittedAt.isBefore(now.subtract(recentWindow))) {
        candidates.add(row);
      }
    }
    if (candidates.isEmpty || deadline.expired) return null;
    candidates.sort((a, b) => b.submittedAt.compareTo(a.submittedAt));
    // Equal-time wrong receipts across sets cannot choose a recent target.
    if (candidates.length > 1 &&
        candidates[0].submittedAt == candidates[1].submittedAt) {
      return null;
    }
    return candidates.first;
  }

  Future<EntryCheckRecommendation?> resolve(ListeningOriginalReceipt receipt,
      PracticeReviewDeadline deadline) async {
    if (_lease.owner == null || !_lease.isCurrent || deadline.expired) return null;
    final latest = await readCandidate(deadline, _now().toUtc());
    if (!_lease.isCurrent || deadline.expired ||
        !ListeningOriginalReceipt.same(latest, receipt)) {
      return null;
    }
    final title = ListeningOriginalPractice.sourceTitles[receipt.sourceId];
    if (title == null) return null;
    final launch = OriginalListeningReviewLaunch._(
      _lease, receipt.sourceId, () async {
        final tapDeadline = PracticeReviewDeadline(tapMaxWait);
        final current = await readCandidate(tapDeadline, _now().toUtc());
        return !tapDeadline.expired && ListeningOriginalReceipt.same(current, receipt);
      });
    final answered = receipt.correct + receipt.wrong;
    return EntryCheckRecommendation(
      FirstLessonSuggestion(id: receipt.sourceId, title: title,
        route: '/listening/studydeck-practice', extra: launch),
      'Lượt luyện nghe StudyDeck gần nhất, bạn đúng '
      '${receipt.correct}/$answered câu đã trả lời, ${receipt.wrong} câu sai '
      '(${receipt.blank} câu bỏ trống). Bạn có thể luyện lại bộ này.',
    );
  }
}
