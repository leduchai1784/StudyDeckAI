import 'dart:convert';

import '../core/storage/user_scope.dart';
import '../core/storage/user_scoped_storage.dart';
import '../features/skills/listening/models/dictation_model.dart';
import 'dictation_score_repository.dart';
import 'entry_check_recommendation.dart';
import 'first_lesson_service.dart';
import 'listening_service.dart';
import 'practice_review_deadline.dart';

/// A transient owner/source-bound recommendation. No arbitrary route map
/// or persisted score can materialize an exercise. Each navigation must
/// re-read the same latest receipt and exact current source before opening.
class CurrentDictationReviewLaunch {
  CurrentDictationReviewLaunch._(
      this.lease, this.exerciseId, this.attemptId, this.sourceFingerprint,
      this._load);

  final UserLease lease;
  final String exerciseId, attemptId, sourceFingerprint;
  final Future<DictationExercise?> Function() _load;
  DictationExercise? _prepared;
  int _generation = 0;

  bool get isCurrent => lease.owner != null && lease.isCurrent;

  bool belongsTo(UserLease owner) => isCurrent && owner.isCurrent &&
      identical(lease.scope, owner.scope) &&
      lease.owner == owner.owner && lease.generation == owner.generation;

  bool sameIdentity(CurrentDictationReviewLaunch other) =>
      belongsTo(other.lease) &&
      exerciseId == other.exerciseId &&
      attemptId == other.attemptId &&
      sourceFingerprint == other.sourceFingerprint;

  DictationExercise? get preparedExercise =>
      isCurrent ? _prepared : null;

  Future<bool> revalidate() async {
    final generation = ++_generation;
    _prepared = null;
    if (!isCurrent) return false;
    try {
      final exercise = await _load();
      if (generation != _generation || !isCurrent ||
          exercise == null || exercise.id != exerciseId) {
        return false;
      }
      _prepared = exercise;
      return true;
    } catch (_) {
      return false;
    }
  }
}

typedef _Paired = ({
  DictationPracticeScore score,
  DictationSystemTtsReceipt companion,
});

/// Most recent incorrect checked response from source-bound system read
/// practice only. No inference of IELTS score, wrong-row identity, mastery,
/// original recording or total learning coverage.
class CurrentDictationReviewRecommendation {
  CurrentDictationReviewRecommendation({
    UserScope? scope,
    DateTime Function()? now,
    DictationScoreRepository? repository,
    ListeningService? source,
  }) : _lease = (scope ?? UserScope.instance).capture(),
       _now = now ?? DateTime.now,
       _repository = repository ??
          DictationScoreRepository(storage: UserScopedStorage(scope: scope)),
       _source = source;

  final UserLease _lease;
  final DateTime Function() _now;
  final DictationScoreRepository _repository;
  final ListeningService? _source;
  ListeningService get _effective => _source ?? ListeningService.effective;
  static const recentWindow = Duration(days: 14);
  static const tapMaxWait = Duration(seconds: 8);

  bool get _current => _lease.owner != null && _lease.isCurrent;

  static bool _same(DictationPracticeScore a, DictationPracticeScore b) =>
      jsonEncode(a.toJson()) == jsonEncode(b.toJson());

  Future<_Paired?> _candidate(
      PracticeReviewDeadline deadline, DateTime now) async {
    if (!_current || deadline.expired) return null;
    final history = await deadline.run(
        () => _repository.readRecommendationHistory(_lease));
    if (!_current || deadline.expired) return null;
    final ordered = history.scores.toList()..sort((a,b) {
      final date = b.completedAt.compareTo(a.completedAt);
      return date != 0 ? date : a.attemptId.compareTo(b.attemptId);
    });
    final latest = <String, DictationPracticeScore>{};
    final tied = <String>{};
    for (final score in ordered) {
      final prior = latest[score.exerciseId];
      if (prior == null) {
        latest[score.exerciseId] = score;
      } else if (prior.completedAt == score.completedAt &&
          !_same(prior, score)) {
        tied.add(score.exerciseId);
      }
    }
    final companions = {
      for (final companion in history.companions) companion.attemptId: companion,
    };
    for (final score in latest.values) {
      if (!_current || deadline.expired) return null;
      final companion = companions[score.attemptId];
      if (score.exerciseId != score.exerciseId.trim() ||
          score.exerciseId.startsWith('studydeck-dictation-v1-') ||
          tied.contains(score.exerciseId) ||
          score.exactCount >= score.checkedCount ||
          score.completedAt.isAfter(now) ||
          score.completedAt.isBefore(now.subtract(recentWindow)) ||
          companion == null) {
        continue;
      }
      return (score: score, companion: companion);
    }
    return null;
  }

  Future<DictationPracticeScore?> readCandidate(
      PracticeReviewDeadline deadline, DateTime now) async {
    try {
      return (await _candidate(deadline, now.toUtc()))?.score;
    } catch (_) {
      return null;
    }
  }

  Future<_Paired?> _sameCandidate(DictationPracticeScore score,
      PracticeReviewDeadline deadline, {String? fingerprint}) async {
    final current = await _candidate(deadline, _now().toUtc());
    if (!_current || deadline.expired || current == null ||
        !_same(current.score, score) ||
        (fingerprint != null &&
            current.companion.sourceFingerprint != fingerprint)) {
      return null;
    }
    return current;
  }

  Future<EntryCheckRecommendation?> resolve(
      DictationPracticeScore candidate, PracticeReviewDeadline deadline) async {
    try {
      final paired = await _sameCandidate(candidate, deadline);
      if (paired == null) return null;
      final snapshot = await deadline.run(() => _effective
          .fetchCurrentDictationTextSnapshot(candidate.exerciseId, _lease));
      if (!_current || deadline.expired ||
          !paired.companion.matchesSource(snapshot)) {
        return null;
      }
      final fingerprint = snapshot.fingerprint;
      if (await _sameCandidate(candidate, deadline,
          fingerprint: fingerprint) == null) {
        return null;
      }
      final launch = CurrentDictationReviewLaunch._(
          _lease, candidate.exerciseId, candidate.attemptId, fingerprint,
          () async {
        final tapDeadline = PracticeReviewDeadline(tapMaxWait);
        final current = await _sameCandidate(candidate, tapDeadline,
            fingerprint: fingerprint);
        if (current == null) return null;
        final source = await tapDeadline.run(() => _effective
            .fetchCurrentDictationTextSnapshot(candidate.exerciseId, _lease));
        if (!_current || tapDeadline.expired ||
            !current.companion.matchesSource(source)) {
          return null;
        }
        final exercise = await tapDeadline.run(() => _effective
            .fetchCurrentDictationReviewExercise(source));
        if (!_current || tapDeadline.expired ||
            !source.matchesExercise(exercise) ||
            await _sameCandidate(candidate, tapDeadline,
                fingerprint: fingerprint) == null) {
          return null;
        }
        return exercise;
      });
      return EntryCheckRecommendation(
        FirstLessonSuggestion(
          id: candidate.exerciseId, title: 'Chép chính tả',
          route: '/dictation/practice', extra: launch),
        'Lượt chép chính tả bằng giọng đọc máy gần đây: '
        'bạn đúng ${candidate.exactCount}/${candidate.checkedCount} câu đã kiểm tra. '
        'Bạn có thể luyện lại bài này.',
      );
    } catch (_) {
      return null;
    }
  }
}
