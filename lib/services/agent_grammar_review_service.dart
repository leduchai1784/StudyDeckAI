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
  AgentGrammarReviewLaunch._(this._lease, this._receipt, this.title, this.reason);

  final UserLease _lease;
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
    return (await _resolve(_lease, expected: _receipt))?.target;
  }
}

/// Existing exact receipt policy (latest per section / >=2 missed / 14d) and
/// current source/RPC checks remain the single eligibility authority.
Future<AgentGrammarReviewLaunch?> suggestAgentGrammarReview(
    UserLease lease) async {
  final resolved = await _resolve(lease);
  if (resolved == null || !lease.isCurrent) return null;
  return AgentGrammarReviewLaunch._(
      lease, resolved.receipt, resolved.title, resolved.reason);
}

typedef _Resolved = ({
  GrammarPracticeScore receipt,
  String title,
  String reason,
  ({GrammarLessonModel lesson, int index}) target,
});

Future<_Resolved?> _resolve(UserLease lease, {
  GrammarPracticeScore? expected,
}) async {
  if (lease.owner == null || !lease.isCurrent || !CloudLearningCatalog.enabled) {
    return null;
  }
  try {
    final deadline = PracticeReviewDeadline(const Duration(seconds: 3));
    List<GrammarLessonModel>? checkedModels;
    final resolver = GrammarReviewRecommendation(
      scope: lease.scope,
      readCatalog: () => CloudLearningCatalog().load('grammar'),
      readModels: () async {
        final models = await GrammarLessonsRepository.instance.getAllLessons();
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

bool _sameReceipt(GrammarPracticeScore a, GrammarPracticeScore b) =>
    a.attemptId == b.attemptId && a.lessonId == b.lessonId &&
    a.subtopicId == b.subtopicId && a.contentFingerprint == b.contentFingerprint &&
    a.correct == b.correct && a.total == b.total && a.receivedAt == b.receivedAt;
