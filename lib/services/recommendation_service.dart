import '../features/onboarding/domain/practice_priority.dart';
import '../features/placement_test/domain/entry_check.dart';
import 'entry_check_recommendation.dart';

/// Shared recommendation policy for Home and the learning roadmap.
/// This chooses a real lesson, not a proficiency level or a generated plan.
class RecommendationService {
  RecommendationService({EntryCheckRecommender? recommender})
      : _recommender = recommender ?? EntryCheckRecommender();

  final EntryCheckRecommender _recommender;

  Future<EntryCheckRecommendation?> suggest({
    EntryCheckState? entryCheck,
    PracticePriority? priority,
    String? goal,
    int? studyMinutes,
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
    if (selected?.isEmpty == true) return null;
    return _recommender.suggest(
      entryCheck?.isComplete == true ? entryCheck : null,
      priority: roadmapSkills == null ? priority : null,
      restrictedPriorities: selected,
      goal: goal,
      studyMinutes:
          const {5, 10, 15, 30}.contains(studyMinutes) ? studyMinutes : null,
      allowOtherPriorities: true,
    );
  }
}
