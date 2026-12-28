import '../core/storage/user_scope.dart';
import '../features/skills/reading/data/reading_typed_original_practice.dart';
import 'entry_check_recommendation.dart';
import 'first_lesson_service.dart';
import 'practice_review_deadline.dart';
import 'reading_typed_original_receipts.dart';

typedef OriginalReadingTypedHistoryReader = Future<List<ReadingTypedOriginalReceipt>> Function();

/// Transient launch only; never a Cloud release token or a learner-level claim.
/// The destination must check the same owner and receipt at route opening.
class OriginalReadingTypedReviewLaunch {
  OriginalReadingTypedReviewLaunch._(this.lease, this._recheck);

  static const resourceId = ReadingTypedOriginalReceipt.testId;
  final UserLease lease;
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

/// The original fifteen-question typed practice has a local, immutable receipt with
/// exact question fingerprint. Unlike a Cambridge score, it never needs or
/// grants access to a Cloud exam. Only actual incorrect answers justify review:
/// incomplete/blank-only attempts are not evidence of weakness.
class OriginalReadingTypedReviewRecommendation {
  OriginalReadingTypedReviewRecommendation({
    UserScope? scope,
    DateTime Function()? now,
    OriginalReadingTypedHistoryReader? readHistory,
  })  : _lease = (scope ?? UserScope.instance).capture(),
        _now = now ?? DateTime.now,
        _readHistory = readHistory ??
            ReadingTypedOriginalReceipts(scope: scope).read;

  final UserLease _lease;
  final DateTime Function() _now;
  final OriginalReadingTypedHistoryReader _readHistory;
  static const recentWindow = Duration(days: 14);
  static const tapMaxWait = Duration(seconds: 3);

  static bool same(ReadingTypedOriginalReceipt? a, ReadingTypedOriginalReceipt b) =>
      a != null &&
      a.attemptId == b.attemptId &&
      a.receivedAt == b.receivedAt &&
      a.contentFingerprint == b.contentFingerprint &&
      a.answers.length == b.answers.length &&
      a.answers.entries.every((entry) => b.answers[entry.key] == entry.value);

  Future<ReadingTypedOriginalReceipt?> readCandidate(
      PracticeReviewDeadline deadline, DateTime now) async {
    if (_lease.owner == null || !_lease.isCurrent || deadline.expired) {
      return null;
    }
    final rows = await deadline.run(_readHistory);
    _lease.validate(writing: true);
    if (deadline.expired || rows.isEmpty ||
        rows.length > ReadingTypedOriginalReceipts.historyLimit) {
      return null;
    }
    final ids = <String>{};
    for (final row in rows) {
      if (!ids.add(row.attemptId) || deadline.expired) return null;
    }
    final ordered = rows.toList()..sort((a, b) {
      final date = b.receivedAt.compareTo(a.receivedAt);
      return date == 0 ? a.attemptId.compareTo(b.attemptId) : date;
    });
    final latest = ordered.first;
    // Production history already validates every record. Revalidate the exact
    // latest candidate as well (including injected fixtures), never trust an
    // aggregate score independently of the current immutable question set.
    try {
      final validated = ReadingTypedOriginalReceipt.fromJson(latest.toJson());
      if (!same(validated, latest) || deadline.expired) return null;
    } catch (_) {
      return null;
    }
    if (latest.receivedAt.isAfter(now) ||
        latest.receivedAt.isBefore(now.subtract(recentWindow)) ||
        latest.wrong < 2 ||
        // Conflicting simultaneous submissions cannot choose convenient
        // evidence. A newer clean attempt suppresses an old weak one.
        ordered.any((row) => row.attemptId != latest.attemptId &&
            row.receivedAt == latest.receivedAt &&
            !same(row, latest))) {
      return null;
    }
    return latest;
  }

  Future<EntryCheckRecommendation?> resolve(ReadingTypedOriginalReceipt receipt,
      PracticeReviewDeadline deadline) async {
    if (!_lease.isCurrent || _lease.owner == null) return null;
    final latest = await readCandidate(deadline, _now().toUtc());
    if (!same(latest, receipt) || deadline.expired || !_lease.isCurrent) return null;
    final launch = OriginalReadingTypedReviewLaunch._(_lease, () async {
      final tapDeadline = PracticeReviewDeadline(tapMaxWait);
      final current = await readCandidate(tapDeadline, _now().toUtc());
      return !tapDeadline.expired && same(current, receipt);
    });
    return EntryCheckRecommendation(
      FirstLessonSuggestion(
        id: ReadingTypedOriginalReceipt.testId,
        title: ReadingTypedOriginalPractice.title,
        route: '/reading/studydeck-typed-practice',
        extra: launch,
      ),
      'Lượt tự luyện Reading StudyDeck 15 câu gần đây, bạn đúng '
      '${receipt.correct}/${receipt.total} câu, '
      'đã trả lời ${receipt.answered}/${receipt.total} và sai ${receipt.wrong} câu. '
      'Bạn có thể luyện lại bài này.',
    );
  }
}
