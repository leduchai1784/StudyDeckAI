import 'dart:async';

import '../features/onboarding/domain/practice_priority.dart';
import '../features/placement_test/domain/entry_check.dart';
import 'entry_check_recommendation.dart';
import 'first_lesson_service.dart';
import 'ielts_starter_resolver.dart';
import 'practice_review_deadline.dart';
import 'vocabulary_practice_score_repository.dart';
import 'vocabulary_review_recommendation.dart';

/// Shared recommendation policy for Home and the learning roadmap.
/// This chooses a real lesson, not a proficiency level or a generated plan.
class RecommendationService {
  RecommendationService({
    EntryCheckRecommender? recommender,
    IeltsStarterResolver? ieltsStarter,
    Future<EntryCheckRecommendation?> Function(Set<VocabularyPracticeKind>)?
        vocabularyReview,
    Future<EntryCheckRecommendation?> Function(
            Set<VocabularyPracticeKind>, bool, bool)? practiceReview,
    Future<EntryCheckRecommendation?> Function(
            Set<VocabularyPracticeKind>, bool, bool, bool)? practiceReviewWithDictation,
    Future<EntryCheckRecommendation?> Function(
            Set<VocabularyPracticeKind>, bool, bool, bool, bool)? practiceReviewWithListening,
    Future<EntryCheckRecommendation?> Function(
            Set<VocabularyPracticeKind>, bool, bool, bool, bool, bool)? practiceReviewWithIpa,
    Future<EntryCheckRecommendation?> Function(PracticeReviewDeadline)?
        rankNewAction,
  })  : _recommender = recommender ?? EntryCheckRecommender(),
        _ieltsStarter = ieltsStarter ?? IeltsStarterResolver(),
        _vocabularyReview = vocabularyReview,
        _practiceReview = practiceReview,
        _practiceReviewWithDictation = practiceReviewWithDictation,
        _practiceReviewWithListening = practiceReviewWithListening,
        _practiceReviewWithIpa = practiceReviewWithIpa,
        _rankNewAction = rankNewAction;

  final EntryCheckRecommender _recommender;
  final IeltsStarterResolver _ieltsStarter;
  final Future<EntryCheckRecommendation?> Function(Set<VocabularyPracticeKind>)?
      _vocabularyReview;
  final Future<EntryCheckRecommendation?> Function(
      Set<VocabularyPracticeKind>, bool, bool)? _practiceReview;
  // Compatibility: callers of the older three-argument optional resolver
  // keep exactly their previous Grammar/Reading/vocabulary behavior.
  final Future<EntryCheckRecommendation?> Function(
      Set<VocabularyPracticeKind>, bool, bool, bool)? _practiceReviewWithDictation;
  // New opt-in callback keeps the older three/four-argument contracts intact.
  final Future<EntryCheckRecommendation?> Function(
      Set<VocabularyPracticeKind>, bool, bool, bool, bool)? _practiceReviewWithListening;

  final Future<EntryCheckRecommendation?> Function(
      Set<VocabularyPracticeKind>, bool, bool, bool, bool, bool)? _practiceReviewWithIpa;

  final Future<EntryCheckRecommendation?> Function(PracticeReviewDeadline)?
      _rankNewAction;

  Future<EntryCheckRecommendation?> suggest({
    EntryCheckState? entryCheck,
    PracticePriority? priority,
    String? goal,
    int? studyMinutes,
    // Measured daily goal remainder. 0 means goal already reached, not that
    // the learner should be blocked from opening another activity.
    int? remainingMinutes,
    Set<String>? roadmapSkills,
    bool hasContinuing = false,
    int dueCount = 0,
  }) async {
    // The caller keeps its existing resume/review action. Do not read the
    // catalog just to produce a suggestion the learner cannot see.
    if (hasContinuing || dueCount > 0) return null;
    final wantsIelts = roadmapSkills?.contains('ielts') == true;
    final ieltsLease = wantsIelts ? _ieltsStarter.captureLease() : null;
    // A current roadmap selection supersedes the onboarding priority. Only
    // modules with genuine lesson adapters can be selected automatically.
    // IELTS vocabulary and IPA are not interchangeable with CEFR or Listening.
    final selected = roadmapSkills == null || roadmapSkills.isEmpty
        ? null
        : {
            for (final skill in roadmapSkills)
              if (skill == 'cefr')
                PracticePriority.vocabulary
              else if (PracticePriority.fromCode(skill) case final parsed?)
                if (parsed != PracticePriority.noPreference) parsed,
          };
    // A recent exact practice receipt can provide a more direct review target
    // than a historic onboarding answer. Keep the saved filter and separate
    // Grammar, CEFR, IELTS and Reading results.
    final review = _vocabularyReview;
    final practice = _practiceReview;
    final practiceWithDictation = _practiceReviewWithDictation;
    final practiceWithListening = _practiceReviewWithListening;
    final practiceWithIpa = _practiceReviewWithIpa;
    if (review != null || practice != null || practiceWithDictation != null || practiceWithListening != null || practiceWithIpa != null) {
      final allowed = <VocabularyPracticeKind>{};
      var allowGrammar = false;
      var allowReading = false;
      var allowDictation = false;
      var allowListening = false;
      var allowIpa = false;
      if (roadmapSkills != null && roadmapSkills.isNotEmpty) {
        if (roadmapSkills.contains('cefr') ||
            roadmapSkills.contains('vocabulary')) {
          allowed.add(VocabularyPracticeKind.cefr);
        }
        if (roadmapSkills.contains('ielts')) {
          allowed.add(VocabularyPracticeKind.ielts);
        }
        allowGrammar = roadmapSkills.contains('grammar');
        allowReading = roadmapSkills.contains('reading');
        // Dictation is a separate support exercise, not IELTS Listening.
        allowDictation = roadmapSkills.contains('dictation');
        allowListening = roadmapSkills.contains('listening');
        allowIpa = roadmapSkills.contains('ipa');
      } else if (roadmapSkills != null ||
          priority == null ||
          priority == PracticePriority.noPreference) {
        allowed.addAll(VocabularyPracticeKind.values);
        allowGrammar = true;
        allowReading = true;
        allowDictation = true;
        allowListening = true;
        allowIpa = true;
      } else if (priority == PracticePriority.vocabulary) {
        allowed.add(VocabularyPracticeKind.cefr);
      } else if (priority == PracticePriority.grammar) {
        allowGrammar = true;
      } else if (priority == PracticePriority.reading) {
        allowReading = true;
      } else if (priority == PracticePriority.listening) {
        allowListening = true;
      }
      final hasPractice = practice != null || practiceWithDictation != null ||
          practiceWithListening != null || practiceWithIpa != null;
      if (allowed.isNotEmpty ||
          ((allowGrammar || allowReading) && hasPractice) ||
          (allowDictation && (practiceWithDictation != null || practiceWithListening != null || practiceWithIpa != null)) ||
          (allowListening && (practiceWithListening != null || practiceWithIpa != null)) ||
          (allowIpa && practiceWithIpa != null)) {
        try {
          final optional = practiceWithIpa != null
              ? practiceWithIpa(allowed, allowGrammar, allowReading, allowDictation, allowListening, allowIpa)
              : practiceWithListening != null
              ? practiceWithListening(allowed, allowGrammar, allowReading, allowDictation, allowListening)
              : practiceWithDictation != null
                  ? practiceWithDictation(allowed, allowGrammar, allowReading, allowDictation)
                  : practice != null
                      ? practice(allowed, allowGrammar, allowReading)
                      : review!(allowed);
          final suggestion = await optional
              .timeout(VocabularyReviewRecommendation.defaultMaxWait);
          if (suggestion != null && !isBundledPracticeRoute(suggestion.lesson.route)) {
            return suggestion;
          }
        } catch (_) {
          // Optional local evidence must never break the existing rule fallback.
        }
      }
    }
    // IELTS vocabulary is a distinct explicitly selected catalog, not CEFR.
    // It is a starter fallback only after optional receipt review and the
    // existing selected supported modules, with no implied level or duration.
    if (selected?.isEmpty == true && !wantsIelts) return null;
    final configuredHint = const {5, 10, 15, 30}.contains(studyMinutes)
        ? studyMinutes
        : null;
    // Actual remainder is a soft ordering hint for the existing deterministic
    // ranker. No lesson is removed merely because its estimate is longer or
    // shorter. Once today's goal is met, return to normal published order.
    final durationHint = remainingMinutes != null &&
            remainingMinutes >= 0 &&
            remainingMinutes <= 30
        ? (remainingMinutes == 0 ? null : remainingMinutes)
        : configuredHint;
    Future<EntryCheckRecommendation?> existing() => _recommender.suggest(
          entryCheck?.isComplete == true ? entryCheck : null,
          priority: roadmapSkills == null ? priority : null,
          restrictedPriorities: selected,
          goal: goal,
          studyMinutes: durationHint,
          allowOtherPriorities: true,
          rankNewAction: _rankNewAction,
        );
    if (!wantsIelts) return existing();

    // Preserve the original fallback time budget across supported modules
    // and the new IELTS adapter, instead of starting another 12-second pass.
    final deadline = PracticeReviewDeadline(_recommender.maxWait);
    try {
      if (selected?.isNotEmpty == true) {
        final current = await deadline.run(existing);
        if (deadline.expired) return null;
        if (current != null) return current;
      }
      final lesson = await _ieltsStarter.resolve(
          sharedDeadline: deadline, capturedLease: ieltsLease);
      if (lesson == null || deadline.expired) return null;
      return EntryCheckRecommendation(lesson,
          'Bạn chọn luyện từ vựng IELTS. Đây là bộ từ có thể học trong học liệu hiện có.');
    } on TimeoutException {
      return null;
    }
  }
}
