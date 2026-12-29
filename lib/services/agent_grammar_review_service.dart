import 'package:flutter/foundation.dart' show kReleaseMode, visibleForTesting;

import '../core/storage/user_scope.dart';
import '../features/grammar/data/grammar_lessons_repository.dart';
import '../features/grammar/models/grammar_lesson_model.dart';
import 'cloud_learning_catalog.dart';
import 'grammar_review_recommendation.dart';
import 'grammar_score_repository.dart';
import 'practice_review_deadline.dart';

/// An exact retained missed-section recommendation for Agent, not a score,
/// authorization token, attempt start or completion-duration estimate.
class AgentGrammarReviewLaunch {
  AgentGrammarReviewLaunch._(this._service, this._receipt, this.title, this.reason);

  final AgentGrammarReviewService _service;
  UserLease get _lease => _service.lease;
  final GrammarPracticeScore _receipt;
  final String title, reason;

  String get lessonId => _receipt.lessonId!;
  String get subtopicId => _receipt.subtopicId!;
  bool get isCurrent => _lease.owner != null && _lease.isCurrent;

  bool matchesLease(UserLease lease) =>
      isCurrent && lease.isCurrent &&
      identical(_lease.scope, lease.scope) &&
      _lease.owner == lease.owner && _lease.generation == lease.generation;

  /// Used both before navigation and at the destination. The exact model
  /// returned here is the very model checked by the existing resolver, not an
  /// index from a stale route payload. No draft or attempts are written.
  Future<({GrammarLessonModel lesson, int index})?> revalidate() async {
    if (!isCurrent) return null;
    return (await _service._resolve(expected: _receipt, fresh: true))?.target;
  }
}

/// Existing exact receipt policy (latest per section / >=2 missed / 14d) and
/// current source/RPC checks remain the single eligibility authority.
Future<AgentGrammarReviewLaunch?> suggestAgentGrammarReview(UserLease lease) =>
    AgentGrammarReviewService(lease).suggest();

typedef _Resolved = ({
  GrammarPracticeScore receipt,
  String title,
  String reason,
  ({GrammarLessonModel lesson, int index}) target,
});

/// Reuse Recommendation's cached public projection for the proposal only.
/// The exact read-only RPC still checks the current server release, source
/// pin, audience and ordered questions before any suggestion is published.
/// Navigation revalidates a fresh public catalog at click and destination.
/// Full catalog paging on real connections may take >3 seconds, so explicit
/// navigation gets a separate bounded monotonic deadline (not per-read).
class AgentGrammarReviewService {
  AgentGrammarReviewService(UserLease lease) : this._(
      lease,
      readCachedCatalog: () => CloudLearningCatalog.instance.load('grammar'),
      readFreshCatalog: () => CloudLearningCatalog().load('grammar'),
      readModels: GrammarLessonsRepository.instance.getAllLessons,
    );

  @visibleForTesting
  factory AgentGrammarReviewService.forTesting(UserLease lease, {
    required GrammarReviewCatalogReader readCachedCatalog,
    required GrammarReviewCatalogReader readFreshCatalog,
    required GrammarReviewModelsReader readModels,
    required GrammarReviewSectionCheck checkSection,
    Duration Function()? monotonicNow,
  }) {
    if (kReleaseMode) throw StateError('Test readers are unavailable in release');
    return AgentGrammarReviewService._(lease,
        readCachedCatalog: readCachedCatalog,
        readFreshCatalog: readFreshCatalog,
        readModels: readModels,
        checkSection: checkSection,
        monotonicNow: monotonicNow);
  }

  AgentGrammarReviewService._(this.lease, {
    required GrammarReviewCatalogReader readCachedCatalog,
    required GrammarReviewCatalogReader readFreshCatalog,
    required GrammarReviewModelsReader readModels,
    GrammarReviewSectionCheck? checkSection,
    Duration Function()? monotonicNow,
  }) : _readCachedCatalog = readCachedCatalog,
       _readFreshCatalog = readFreshCatalog,
       _readModels = readModels,
       _checkSection = checkSection,
       _monotonicNow = monotonicNow;

  final UserLease lease;
  final GrammarReviewCatalogReader _readCachedCatalog, _readFreshCatalog;
  final GrammarReviewModelsReader _readModels;
  final GrammarReviewSectionCheck? _checkSection;
  final Duration Function()? _monotonicNow;
  static const proposalWait = Duration(seconds: 3);
  static const launchWait = Duration(seconds: 10);

  Future<AgentGrammarReviewLaunch?> suggest() async {
    final resolved = await _resolve(fresh: false);
    if (resolved == null || !lease.isCurrent) return null;
    return AgentGrammarReviewLaunch._(
        this, resolved.receipt, resolved.title, resolved.reason);
  }

  Future<_Resolved?> _resolve({
    required bool fresh,
    GrammarPracticeScore? expected,
  }) async {
    if (lease.owner == null || !lease.isCurrent || !CloudLearningCatalog.enabled) {
      return null;
    }
    try {
      final deadline = PracticeReviewDeadline(
          fresh ? launchWait : proposalWait, monotonicNow: _monotonicNow);
      List<GrammarLessonModel>? checkedModels;
      final resolver = GrammarReviewRecommendation(
        scope: lease.scope,
        readCatalog: fresh ? _readFreshCatalog : _readCachedCatalog,
        checkSection: _checkSection,
        readModels: () async {
          final models = await _readModels();
          checkedModels = models;
          return models;
        },
      );
      final receipt = await resolver.readCandidate(
          deadline, DateTime.now().toUtc());
      if (receipt == null || deadline.expired || !lease.isCurrent ||
          (expected != null && !_sameReceipt(expected, receipt))) {
        return null;
      }
      final recommendation = await resolver.resolve(receipt, deadline);
      if (recommendation == null || deadline.expired || !lease.isCurrent ||
          recommendation.lesson.route != '/grammar/lesson' ||
          recommendation.lesson.id != receipt.lessonId) {
        return null;
      }
      final models = checkedModels;
      if (models == null) return null;
      final matching = models.where((model) => model.id == receipt.lessonId ||
          model.slug == receipt.lessonId).toList();
      if (matching.length != 1 || matching.single.id != receipt.lessonId) {
        return null;
      }
      final model = matching.single;
      final indexes = [
        for (final (index, section) in model.subtopics.indexed)
          if (section.id == receipt.subtopicId) index,
      ];
      if (indexes.length != 1 ||
          grammarSectionFingerprint(model.subtopics[indexes.single]) !=
              receipt.contentFingerprint) {
        return null;
      }
      return (receipt: receipt, title: recommendation.lesson.title,
          reason: recommendation.reason, target: (lesson: model, index: indexes.single));
    } catch (_) {
      // Missing/corrupt receipt, expired access or changed source is not a
      // practice recommendation. Ordinary rule suggestions remain available.
      return null;
    }
  }
}

bool _sameReceipt(GrammarPracticeScore a, GrammarPracticeScore b) =>
    a.attemptId == b.attemptId && a.lessonId == b.lessonId &&
    a.subtopicId == b.subtopicId && a.contentFingerprint == b.contentFingerprint &&
    a.correct == b.correct && a.total == b.total && a.receivedAt == b.receivedAt;
