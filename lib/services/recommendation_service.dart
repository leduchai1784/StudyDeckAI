import '../features/onboarding/domain/practice_priority.dart';
import '../features/placement_test/domain/entry_check.dart';
import 'entry_check_recommendation.dart';
import 'vocabulary_practice_score_repository.dart';
import 'vocabulary_review_recommendation.dart';

/// Shared recommendation policy for Home and the learning roadmap.
/// This chooses a real lesson, not a proficiency level or a generated plan.
class RecommendationService {
  RecommendationService({
    EntryCheckRecommender? recommender,
    Future<EntryCheckRecommendation?> Function(Set<VocabularyPracticeKind>)?
        vocabularyReview,
    Future<EntryCheckRecommendation?> Function(
            Set<VocabularyPracticeKind>, bool, bool)? practiceReview,
  })  : _recommender = recommender ?? EntryCheckRecommender(),
        _vocabularyReview = vocabularyReview,
        _practiceReview = practiceReview;

  final EntryCheckRecommender _recommender;
  final Future<EntryCheckRecommendation?> Function(Set<VocabularyPracticeKind>)?
      _vocabularyReview;
  final Future<EntryCheckRecommendation?> Function(
      Set<VocabularyPracticeKind>, bool, bool)? _practiceReview;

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
    if (review != null || practice != null) {
      final allowed = <VocabularyPracticeKind>{};
      var allowGrammar = false;
      var allowReading = false;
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
      } else if (roadmapSkills != null ||
          priority == null ||
          priority == PracticePriority.noPreference) {
        allowed.addAll(VocabularyPracticeKind.values);
        allowGrammar = true;
        allowReading = true;
      } else if (priority == PracticePriority.vocabulary) {
        allowed.add(VocabularyPracticeKind.cefr);
      } else if (priority == PracticePriority.grammar) {
        allowGrammar = true;
      } else if (priority == PracticePriority.reading) {
        allowReading = true;
      }
      if (allowed.isNotEmpty ||
          ((allowGrammar || allowReading) && practice != null)) {
        try {
          final optional = practice != null
              ? practice(allowed, allowGrammar, allowReading)
              : review!(allowed);
          final suggestion = await optional
              .timeout(VocabularyReviewRecommendation.defaultMaxWait);
          if (suggestion != null) return suggestion;
        } catch (_) {
          // Optional local evidence must never break the existing rule fallback.
        }
      }
    }
    if (selected?.isEmpty == true) return null;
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
    return _recommender.suggest(
      entryCheck?.isComplete == true ? entryCheck : null,
      priority: roadmapSkills == null ? priority : null,
      restrictedPriorities: selected,
      goal: goal,
      studyMinutes: durationHint,
      allowOtherPriorities: true,
    );
  }
}
