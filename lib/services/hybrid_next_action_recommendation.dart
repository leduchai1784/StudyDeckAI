import '../core/storage/user_scope.dart';
import '../features/skills/speaking/data/speaking_forecast_repository.dart';
import '../features/skills/speaking/models/speaking_model.dart';
import '../features/skills/speaking/services/speaking_completion_store.dart';
import '../features/skills/writing/data/writing_task2_completion.dart';
import 'entry_check_recommendation.dart';
import 'first_lesson_service.dart';
import 'hybrid_next_action_ranker.dart';
import 'hybrid_review_ranker.dart';
import 'practice_review_deadline.dart';
import 'reference_practice_timebox_service.dart';

typedef NextActionEvidence = ({
  ReferencePracticeTimeboxTarget target,
  int completed,
  int total,
});

/// Bounded current-source starter rank. No writes, score or new permission.
class HybridNextActionRecommendation {
  HybridNextActionRecommendation(this.lease, {
    ReferencePracticeTimeboxService? source,
    Future<Map<String, SpeakingTopicCompletion>?> Function()? readSpeaking,
    Future<List<WritingTask2CompletionReceipt>> Function()? readWriting,
    List<SpeakingTopic> Function()? currentSpeaking,
    required this.validateContext,
  }) : _source = source ?? ReferencePracticeTimeboxService(lease),
       _readSpeaking = readSpeaking ?? (() =>
           SpeakingCompletionStore(expectedLease: lease)
               .readVerifiedForecastTopicCoverage(notAfterUtc: DateTime.now().toUtc())),
       _readWriting = readWriting ?? WritingTask2CompletionRepository(lease: lease).read,
       _currentSpeaking = currentSpeaking ?? SpeakingForecastRepository.getAllTopics;

  final UserLease lease;
  final Future<bool> Function() validateContext;
  final ReferencePracticeTimeboxService _source;
  final Future<Map<String, SpeakingTopicCompletion>?> Function() _readSpeaking;
  final Future<List<WritingTask2CompletionReceipt>> Function() _readWriting;
  final List<SpeakingTopic> Function() _currentSpeaking;
  static const maxWait = Duration(seconds: 6);

  bool get _current => lease.owner != null && lease.isCurrent;

  Future<List<NextActionEvidence>> _sourceEvidence(Set<String> selected,
      PracticeReviewDeadline deadline) async {
    final targets = await _source.collectCurrent(selected, deadline);
    if (!_current || deadline.expired) return const [];
    Map<String, SpeakingTopicCompletion>? speaking;
    List<WritingTask2CompletionReceipt>? writing;
    if (selected.contains('speaking') && targets.any((row) =>
        row.kind == ReferencePracticeKind.speaking)) {
      try {
        speaking = await deadline.run(_readSpeaking);
      } catch (_) {
        // Unknown current release coverage is not zero.
      }
    }
    if (selected.contains('writing') && targets.any((row) =>
        row.kind == ReferencePracticeKind.writing)) {
      try {
        final receipts = await deadline.run(_readWriting);
        final now = DateTime.now().toUtc();
        if (!receipts.any((row) => row.confirmedAt.isAfter(now))) {
          writing = receipts;
        }
      } catch (_) {
        // A failed or malformed receipt read is not empty history.
      }
    }
    if (!_current || deadline.expired) return const [];
    final currentSpeaking = _currentSpeaking();
    final result = <NextActionEvidence>[];
    for (final target in targets) {
      if (target.kind == ReferencePracticeKind.speaking) {
        final coverage = speaking?[target.id];
        if (coverage == null ||
            !ReferencePracticeTimeboxService.sameSpeakingSnapshot(
                target, currentSpeaking) ||
            coverage.total != target.topic?.questions.length ||
            coverage.completed < 0 || coverage.completed > coverage.total) {
          continue;
        }
        result.add((target: target, completed: coverage.completed,
            total: coverage.total));
      } else if (writing != null) {
        final confirmed = writing.any((row) => row.promptId == target.id &&
            row.contentFingerprint == target.fingerprint);
        result.add((target: target, completed: confirmed ? 1 : 0, total: 1));
      }
    }
    return result;
  }

  String _key(NextActionEvidence row) =>
      '${row.target.kind.name}:${row.target.id}';

  Future<({NextActionEvidence row, bool ranked})?> _winner(
      HybridReviewPreferences preferences, PracticeReviewDeadline deadline) async {
    if (!_current || deadline.expired) return null;
    final selected = preferences.skills.intersection({'speaking', 'writing'});
    if (selected.isEmpty) return null;
    final evidence = await deadline.run(() => _sourceEvidence(selected, deadline));
    if (!_current || deadline.expired) return null;
    final eligible = <NextActionEvidence>[];
    final ids = <String>{};
    for (final row in evidence) {
      final target = row.target;
      if (!target.lease.isCurrent ||
          !identical(target.lease.scope, lease.scope) ||
          target.lease.owner != lease.owner ||
          target.lease.generation != lease.generation ||
          !selected.contains(target.kind.name) ||
          target.id.isEmpty || target.fingerprint.isEmpty ||
          !ids.add(_key(row)) ||
          row.total <= 0 || row.completed < 0 || row.completed > row.total) {
        return null;
      }
      if (row.completed < row.total) eligible.add(row);
    }
    if (eligible.isEmpty) return null;
    final ranked = eligible.length >= 2;
    final id = ranked ? HybridNextActionRanker.choose([
      for (final (order, row) in eligible.indexed)
        HybridNextActionInput(id: _key(row), skill: row.target.kind.name,
            completed: row.completed, total: row.total, order: order),
    ], preferences) : _key(eligible.single);
    if (id == null) return null;
    if (!await deadline.run(validateContext) || !_current || deadline.expired) {
      return null;
    }
    return (row: eligible.singleWhere((row) => _key(row) == id), ranked: ranked);
  }

  Future<EntryCheckRecommendation?> suggest(HybridReviewPreferences preferences,
      PracticeReviewDeadline sharedDeadline) async {
    if (!_current || sharedDeadline.expired) return null;
    try {
      final choice = await sharedDeadline.run(() =>
          _winner(preferences, PracticeReviewDeadline(maxWait)));
      if (choice == null || !_current || sharedDeadline.expired) return null;
      final target = choice.row.target;
      final label = target.kind == ReferencePracticeKind.speaking
          ? 'câu hỏi Nói' : 'bài Viết';
      return EntryCheckRecommendation(
        FirstLessonSuggestion(id: target.id, title: target.title,
            route: target.route,
            extra: {if (target.topic != null) 'topic': target.topic!,
              if (target.prompt != null) 'prompt': target.prompt!}),
        '${choice.ranked ? "Hybrid theo tiến độ xác nhận." : "Bài luyện theo tiến độ xác nhận."} '
        'Trong học liệu hiện tại, đã xác nhận '
        '${choice.row.completed}/${choice.row.total} $label trên thiết bị này. '
        'Luyện thêm theo ưu tiên đã chọn; đây không phải điểm IELTS.',
        revalidateHybrid: () async {
          if (!_current) return false;
          try {
            final current = await _winner(
                preferences, PracticeReviewDeadline(maxWait));
            return _current && current != null &&
                current.ranked == choice.ranked &&
                _key(current.row) == _key(choice.row) &&
                current.row.target.fingerprint == target.fingerprint &&
                current.row.completed == choice.row.completed &&
                current.row.total == choice.row.total;
          } catch (_) {
            return false;
          }
        },
      );
    } catch (_) {
      return null;
    }
  }
}
