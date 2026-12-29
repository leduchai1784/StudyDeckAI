import '../core/storage/user_scope.dart';
import '../features/skills/speaking/data/speaking_forecast_repository.dart';
import '../features/skills/speaking/models/speaking_model.dart';
import '../features/skills/speaking/services/speaking_completion_store.dart';
import '../features/skills/writing/data/writing_task2_completion.dart';
import 'entry_check_recommendation.dart';
import 'first_lesson_service.dart';
import 'hybrid_next_action_ranker.dart';
import 'hybrid_review_ranker.dart';
import 'learning_choice_service.dart';
import 'ielts_starter_resolver.dart';
import 'practice_review_deadline.dart';
import 'reference_practice_timebox_service.dart';

typedef NextActionEvidence = ({
  FirstLessonSuggestion lesson,
  UserLease lease,
  String skill,
  String fingerprint,
  int? completed,
  int? total,
  ReferencePracticeTimeboxTarget? reference,
});

/// Source-ready starter rank, including cold start when exact progress is
/// unavailable. No writes, proficiency, new permission or duration estimate.
class HybridNextActionRecommendation {
  HybridNextActionRecommendation(this.lease, {
    ReferencePracticeTimeboxService? source,
    CefrStarterResolver? cefr,
    IeltsStarterResolver? ielts,
    Future<Map<String, SpeakingTopicCompletion>?> Function()? readSpeaking,
    Future<List<WritingTask2CompletionReceipt>> Function()? readWriting,
    List<SpeakingTopic> Function()? currentSpeaking,
    required this.validateContext,
  }) : _source = source ?? ReferencePracticeTimeboxService(lease),
       _cefr = cefr ?? CefrStarterResolver(scope: lease.scope),
       _ielts = ielts ?? IeltsStarterResolver(scope: lease.scope),
       _readSpeaking = readSpeaking ?? (() =>
           SpeakingCompletionStore(expectedLease: lease)
               .readVerifiedForecastTopicCoverage(notAfterUtc: DateTime.now().toUtc())),
       _readWriting = readWriting ?? WritingTask2CompletionRepository(lease: lease).read,
       _currentSpeaking = currentSpeaking ?? SpeakingForecastRepository.getAllTopics;

  final UserLease lease;
  final Future<bool> Function() validateContext;
  final ReferencePracticeTimeboxService _source;
  final CefrStarterResolver _cefr;
  final IeltsStarterResolver _ielts;
  final Future<Map<String, SpeakingTopicCompletion>?> Function() _readSpeaking;
  final Future<List<WritingTask2CompletionReceipt>> Function() _readWriting;
  final List<SpeakingTopic> Function() _currentSpeaking;
  static const maxWait = Duration(seconds: 6);

  bool get _current => lease.owner != null && lease.isCurrent;

  Future<List<NextActionEvidence>> _vocabularyEvidence(String skill,
      PracticeReviewDeadline deadline) async {
    try {
      String? fingerprint;
      void capture(String source) => fingerprint = source;
      final lesson = await deadline.run(() => skill == 'cefr'
          ? _cefr.resolve(onVerifiedSource: capture)
          : _ielts.resolve(sharedDeadline: deadline, capturedLease: lease,
              onVerifiedSource: capture));
      if (!_current || deadline.expired || lesson == null ||
          fingerprint?.isNotEmpty != true) {
        return const [];
      }
      // The previous sampled quiz and mutable deck checkpoint cannot prove
      // full current source completion. Keep membership evidence at null.
      return [(lesson: lesson, lease: lease, skill: skill,
          fingerprint: fingerprint!, completed: null, total: null, reference: null)];
    } catch (_) {
      return const [];
    }
  }

  Future<List<NextActionEvidence>> _referenceEvidence(Set<String> selected,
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
        // Source can remain playable, but unknown coverage is not zero.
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
    final speakingFingerprints = selected.contains('speaking')
        ? ReferencePracticeTimeboxService.currentSpeakingFingerprints(_currentSpeaking())
        : const <String, String>{};
    final result = <NextActionEvidence>[];
    for (final target in targets) {
      int? completed, total;
      if (target.kind == ReferencePracticeKind.speaking) {
        if (speakingFingerprints[target.id] != target.fingerprint) continue;
        final coverage = speaking?[target.id];
        if (coverage != null &&
            coverage.total == target.topic?.questions.length &&
            coverage.completed >= 0 && coverage.completed <= coverage.total) {
          completed = coverage.completed;
          total = coverage.total;
        }
      } else if (writing != null) {
        completed = writing.any((row) => row.promptId == target.id &&
            row.contentFingerprint == target.fingerprint) ? 1 : 0;
        total = 1;
      }
      result.add((lesson: FirstLessonSuggestion(
          id: target.id, title: target.title, route: target.route,
          extra: {if (target.topic != null) 'topic': target.topic!,
            if (target.prompt != null) 'prompt': target.prompt!}),
          lease: target.lease, skill: target.kind.name,
          fingerprint: target.fingerprint, completed: completed, total: total, reference: target));
    }
    return result;
  }

  Future<List<NextActionEvidence>> _sourceEvidence(Set<String> selected,
      PracticeReviewDeadline deadline) async {
    // Independent current catalogue reads do not wait in enum order. Each
    // source retains its existing boundary, and the shared budget is final.
    Future<List<NextActionEvidence>> bounded(
        Future<List<NextActionEvidence>> Function(PracticeReviewDeadline) read) async {
      // A slow/unavailable source must not erase already verified siblings.
      // Keep a smaller per-source budget within the shared action deadline.
      final local = PracticeReviewDeadline(const Duration(seconds: 4));
      try {
        return await local.run(() => read(local));
      } catch (_) {
        return const [];
      }
    }
    final futures = <Future<List<NextActionEvidence>>>[
      for (final skill in ['cefr', 'ielts'])
        if (selected.contains(skill))
          bounded((local) => _vocabularyEvidence(skill, local)),
      for (final skill in ['speaking', 'writing'])
        if (selected.contains(skill))
          bounded((local) => _referenceEvidence({skill}, local)),
    ];
    final pools = await deadline.run(() => Future.wait(futures));
    return [for (final pool in pools) ...pool];
  }

  String _key(NextActionEvidence row) => '${row.skill}:${row.lesson.id}';

  Future<({NextActionEvidence row, bool ranked, bool adapted, bool goalUsed, bool modelSelected})?> _winner(
      HybridReviewPreferences preferences, PracticeReviewDeadline deadline, {
    LearningChoiceService? selector, bool modelConsent = false,
    String? pinnedModelChoice,
    LearningChoicePurpose purpose = LearningChoicePurpose.recommendation,
    int? remainingMinutes,
  }) async {
    if (!_current || deadline.expired) return null;
    final selected = HybridNextActionRanker.eligibleSkills(preferences);
    if (selected.isEmpty) return null;
    final evidence = await _sourceEvidence(selected, deadline);
    if (!_current || deadline.expired) return null;
    final eligible = <NextActionEvidence>[];
    final ids = <String>{};
    var adapted = false;
    for (final row in evidence) {
      if (!row.lease.isCurrent ||
          !identical(row.lease.scope, lease.scope) ||
          row.lease.owner != lease.owner ||
          row.lease.generation != lease.generation ||
          !selected.contains(row.skill) ||
          row.lesson.id.isEmpty || row.fingerprint.isEmpty ||
          !ids.add(_key(row)) ||
          (row.completed == null) != (row.total == null)) {
        return null;
      }
      final completed = row.completed, total = row.total;
      if (completed != null &&
          (total == null || total <= 0 || completed < 0 || completed > total)) {
        return null;
      }
      if (completed != null && completed > 0) adapted = true;
      if (completed == null || completed < total!) eligible.add(row);
    }
    if (eligible.isEmpty) return null;
    final ranked = eligible.length >= 2;
    final inputs = [
      for (final (order, row) in eligible.indexed)
        HybridNextActionInput(id: _key(row), skill: row.skill,
            completed: row.completed, total: row.total, order: order),
    ];
    final ruleId = ranked ? HybridNextActionRanker.choose(inputs, preferences)
        : _key(eligible.single);
    if (ruleId == null) return null;
    if (!await deadline.run(validateContext) || !_current || deadline.expired) {
      return null;
    }
    var id = ruleId;
    var modelSelected = false;
    // Model arbitration never weakens the Hybrid score, preferences or
    // existing priority policy. It chooses only among equal best candidates.
    if (ranked && (selector != null || pinnedModelChoice != null)) {
      final top = HybridNextActionRanker.score(
          inputs.singleWhere((row) => row.id == ruleId), preferences);
      final pool = eligible.where((row) => top != null &&
          HybridNextActionRanker.score(
              inputs.singleWhere((input) => input.id == _key(row)),
              preferences) == top).take(LearningChoiceService.maxCandidates).toList();
      if (pinnedModelChoice != null) {
        // A click checks the previously displayed exact eligible alternative;
        // no provider call, and no new choice if its rank has changed.
        if (pool.length < 2 || !pool.any((row) => _key(row) == pinnedModelChoice)) {
          return null;
        }
        id = pinnedModelChoice;
        modelSelected = true;
      } else if (selector != null && modelConsent && pool.length >= 2 &&
          identical(selector.lease.scope, lease.scope) &&
          selector.lease.owner == lease.owner &&
          selector.lease.generation == lease.generation) {
        // Reserve time for the second local context check and fall back
        // without exhausting the existing optional lookup deadline.
        final modelBudget = deadline.remaining - const Duration(seconds: 2);
        if (modelBudget > Duration.zero) {
          final selected = await selector.select(
              purpose: purpose, remainingMinutes: remainingMinutes,
              consent: modelConsent, budget: modelBudget,
              candidates: [
                for (final row in pool)
                  LearningChoiceCandidate(
                    skill: row.skill,
                    progress: row.completed == null
                        ? LearningChoiceProgress.unknown
                        : row.completed == 0 ? LearningChoiceProgress.notStarted
                        : LearningChoiceProgress.partial,
                    goalMatch: switch (HybridNextActionRanker.goalAffinity(
                        row.skill, preferences.goal)) {
                      1 => true, 0 => false, _ => null,
                    },
                  ),
              ]);
          if (!_current || deadline.expired) return null;
          if (!await deadline.run(validateContext) ||
              !_current || deadline.expired) {
            return null;
          }
          if (selected != null) {
            final shown = pool[selected];
            // Re-read source, completion and complete equal-best pool. A
            // post-call context check alone cannot prove the source/receipt
            // stayed current during provider transport. Never call AI twice.
            try {
              final fresh = await _winner(preferences, deadline,
                  pinnedModelChoice: _key(shown));
              if (fresh != null && _current && !deadline.expired &&
                  fresh.row.fingerprint == shown.fingerprint &&
                  fresh.row.completed == shown.completed &&
                  fresh.row.total == shown.total) {
                return fresh;
              }
              if (!_current || deadline.expired) return null;
              return await _winner(preferences, deadline);
            } catch (_) {
              return null; // ordinary caller fallback; never publish stale AI
            }
          }
        }
      }
    } else if (pinnedModelChoice != null) {
      return null;
    }
    return (row: eligible.singleWhere((row) => _key(row) == id),
        ranked: ranked, adapted: adapted && preferences.skills.isNotEmpty,
        modelSelected: modelSelected,
        goalUsed: eligible.any((row) =>
            HybridNextActionRanker.goalAffinity(row.skill, preferences.goal) != null));
  }

  String _reason(NextActionEvidence row, HybridReviewPreferences preferences,
      bool ranked, bool adapted, bool goalUsed) {
    final heading = !ranked ? 'Bài luyện theo dữ liệu hiện có.'
        : adapted ? 'Hybrid theo tiến độ xác nhận.'
        : preferences.skills.isEmpty ? 'Hybrid theo mục tiêu (khởi đầu).'
        : goalUsed ? 'Hybrid theo mục tiêu và ưu tiên (khởi đầu).'
        : 'Hybrid theo ưu tiên (khởi đầu).';
    final skill = switch (row.skill) {
      'cefr' => 'Từ vựng CEFR',
      'ielts' => 'Từ vựng IELTS',
      'speaking' => 'Nói',
      _ => 'Viết',
    };
    final goalMatch =
        HybridNextActionRanker.goalAffinity(row.skill, preferences.goal) == 1;
    final rationale = [if (preferences.skills.isNotEmpty) 'Theo ưu tiên $skill.',
      if (goalMatch) 'Phù hợp mục tiêu đã chọn.',
      if (preferences.skills.isEmpty && !goalMatch) 'Học liệu $skill đang khả dụng.',
    ].join(' ');
    final evidence = row.completed == null
        ? 'Tiến độ theo nguồn hiện tại chưa xác định.'
        : 'Đã xác nhận ${row.completed}/${row.total} mục hiện tại trên thiết bị này.';
    return '$heading $rationale $evidence';
  }

  Future<EntryCheckRecommendation?> suggest(HybridReviewPreferences preferences,
      PracticeReviewDeadline sharedDeadline, {
    LearningChoiceService? selector, bool modelConsent = false,
    String? pinnedModelChoice,
  }) async {
    if (!_current || sharedDeadline.expired) return null;
    try {
      final budget = sharedDeadline.remaining < maxWait
          ? sharedDeadline.remaining : maxWait;
      final choice = await sharedDeadline.run(() =>
          _winner(preferences, PracticeReviewDeadline(budget),
              selector: selector, modelConsent: modelConsent,
              pinnedModelChoice: pinnedModelChoice));
      if (choice == null || !_current || sharedDeadline.expired) return null;
      final target = choice.row;
      return EntryCheckRecommendation(
        target.lesson,
        (choice.modelSelected ? 'AI chọn trong các gợi ý cùng mức ưu tiên. ' : '') +
            _reason(target, preferences, choice.ranked, choice.adapted, choice.goalUsed),
        modelChoiceKey: choice.modelSelected ? _key(target) : null,
        revalidateHybrid: () async {
          if (!_current) return false;
          try {
            final current = await _winner(
                preferences, PracticeReviewDeadline(maxWait),
                pinnedModelChoice: choice.modelSelected ? _key(target) : null);
            return _current && current != null &&
                current.ranked == choice.ranked &&
                current.adapted == choice.adapted &&
                current.goalUsed == choice.goalUsed &&
                _key(current.row) == _key(target) &&
                current.row.fingerprint == target.fingerprint &&
                current.row.completed == target.completed &&
                current.row.total == target.total;
          } catch (_) {
            return false;
          }
        },
      );
    } catch (_) {
      return null;
    }
  }

  /// Online arbitration only for an otherwise-unused Agent reference
  /// timebox. The caller already reserves all mandatory actions and retains
  /// the existing rule target when this optional call cannot choose.
  Future<({ReferencePracticeTimeboxTarget target,
      Future<bool> Function() revalidate})?> suggestAgentReference({
    required Set<String> explicitSkills,
    required String? goal,
    required int remainingMinutes,
    required LearningChoiceService selector,
    required bool modelConsent,
  }) async {
    if (!_current || !selector.enabled || !modelConsent ||
        remainingMinutes <= 0 || remainingMinutes > 30) {
      return null;
    }
    final selected = explicitSkills.intersection({'speaking', 'writing'});
    if (selected.isEmpty) return null;
    final preferences = HybridReviewPreferences(goal: goal, skills: selected);
    try {
      final choice = await _winner(preferences,
          PracticeReviewDeadline(LearningChoiceService.maxWait),
          selector: selector, modelConsent: modelConsent,
          purpose: LearningChoicePurpose.agent,
          remainingMinutes: remainingMinutes);
      final target = choice?.row.reference;
      if (!_current || choice == null || !choice.modelSelected ||
          target == null) {
        return null;
      }
      return (target: target, revalidate: () async {
        try {
          final fresh = await _winner(preferences,
              PracticeReviewDeadline(maxWait),
              pinnedModelChoice: _key(choice.row));
          return _current && fresh != null &&
              fresh.row.fingerprint == choice.row.fingerprint &&
              fresh.row.completed == choice.row.completed &&
              fresh.row.total == choice.row.total;
        } catch (_) {
          return false;
        }
      });
    } catch (_) {
      return null;
    }
  }

}
