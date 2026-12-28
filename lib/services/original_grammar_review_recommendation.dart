import '../core/storage/user_scope.dart';
import '../features/grammar/data/grammar_original_practice.dart';
import 'entry_check_recommendation.dart';
import 'first_lesson_service.dart';
import 'grammar_original_receipts.dart';
import 'practice_review_deadline.dart';

typedef OriginalGrammarHistoryReader = Future<List<GrammarOriginalReceipt>> Function();

/// Transient original practice identity. This does not authorize the separate
/// server-exact Grammar assessment or disclose a stored answer map.
class OriginalGrammarReviewLaunch {
  OriginalGrammarReviewLaunch._(this.lease, this.lessonId, this.sectionId,
      this.title, this._recheck);

  final UserLease lease;
  final String lessonId, sectionId, title;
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

/// Exact local original practice only. Find the latest receipt for each
/// independently authored section, then select the most recent section with
/// an actual incorrect answered item. No comparison of heterogeneous scores,
/// no inference of CEFR, no duration, no change to source grading.
class OriginalGrammarReviewRecommendation {
  OriginalGrammarReviewRecommendation({
    UserScope? scope,
    DateTime Function()? now,
    OriginalGrammarHistoryReader? readHistory,
  })  : _lease = (scope ?? UserScope.instance).capture(),
        _now = now ?? DateTime.now,
        _readHistory = readHistory ?? GrammarOriginalReceipts(scope: scope).read;

  final UserLease _lease;
  final DateTime Function() _now;
  final OriginalGrammarHistoryReader _readHistory;
  static const recentWindow = Duration(days: 14);
  static const tapMaxWait = Duration(seconds: 3);

  static bool same(GrammarOriginalReceipt? a, GrammarOriginalReceipt b) =>
      a != null &&
      a.attemptId == b.attemptId &&
      a.lessonId == b.lessonId &&
      a.sectionId == b.sectionId &&
      a.receivedAt == b.receivedAt &&
      a.contentFingerprint == b.contentFingerprint &&
      a.answers.length == b.answers.length &&
      a.answers.entries.every((entry) => b.answers[entry.key] == entry.value);

  Future<GrammarOriginalReceipt?> readCandidate(
      PracticeReviewDeadline deadline, DateTime now) async {
    if (_lease.owner == null || !_lease.isCurrent || deadline.expired) {
      return null;
    }
    final rows = await deadline.run(_readHistory);
    _lease.validate(writing: true);
    if (deadline.expired || rows.isEmpty) return null;
    final ordered = rows.toList()..sort((a, b) {
      final time = b.receivedAt.compareTo(a.receivedAt);
      return time == 0 ? a.attemptId.compareTo(b.attemptId) : time;
    });
    final ids = <String>{};
    final latest = <(String,String), GrammarOriginalReceipt>{};
    final tied = <(String,String)>{};
    for (final row in ordered) {
      if (!ids.add(row.attemptId) || deadline.expired) return null;
      final key = (row.lessonId, row.sectionId);
      final prior = latest[key];
      if (prior == null) {
        latest[key] = row;
      } else if (prior.receivedAt == row.receivedAt && !same(prior, row)) {
        // Two simultaneous distinct attempts are not a unique latest receipt.
        tied.add(key);
      }
    }
    GrammarOriginalReceipt? selected;
    for (final entry in latest.entries) {
      final receipt = entry.value;
      if (deadline.expired) return null;
      if (tied.contains(entry.key) ||
          receipt.receivedAt.isAfter(now) ||
          receipt.receivedAt.isBefore(now.subtract(recentWindow)) ||
          receipt.wrong < 1 ||
          !GrammarOriginalPractice.supports(receipt.lessonId, receipt.sectionId)) {
        continue;
      }
      try {
        final verified = GrammarOriginalReceipt.fromJson(receipt.toJson());
        if (same(verified, receipt) && !deadline.expired) {
          // Distinct eligible sections at the same latest timestamp do not
          // establish a unique next target. Never use random attempt IDs to
          // manufacture a recency ranking.
          if (selected != null && selected.receivedAt == verified.receivedAt) {
            return null;
          }
          selected ??= verified;
        }
      } catch (_) {
        // Unverifiable explicit source/answer identity is not a zero score.
      }
    }
    return deadline.expired ? null : selected;
  }

  Future<EntryCheckRecommendation?> resolve(GrammarOriginalReceipt receipt,
      PracticeReviewDeadline deadline) async {
    if (!_lease.isCurrent || _lease.owner == null) return null;
    final latest = await readCandidate(deadline, _now().toUtc());
    if (!same(latest, receipt) || deadline.expired || !_lease.isCurrent) return null;
    final name = GrammarOriginalPractice.labelFor(receipt.lessonId, receipt.sectionId);
    if (name == null) return null;
    final launch = OriginalGrammarReviewLaunch._(
        _lease, receipt.lessonId, receipt.sectionId, name, () async {
      final tapDeadline = PracticeReviewDeadline(tapMaxWait);
      final current = await readCandidate(tapDeadline, _now().toUtc());
      return !tapDeadline.expired && same(current, receipt);
    });
    return EntryCheckRecommendation(
      FirstLessonSuggestion(
        id: receipt.sectionId,
        title: 'Luyện ngữ pháp StudyDeck · $name',
        route: '/grammar/studydeck-practice',
        extra: launch,
      ),
      'Lượt tự luyện ngữ pháp StudyDeck gần đây, bạn đúng '
      '${receipt.correct}/${receipt.total} câu, '
      'đã trả lời ${receipt.answered}/${receipt.total} và sai ${receipt.wrong} câu. '
      'Bạn có thể luyện lại phần này.',
    );
  }
}
