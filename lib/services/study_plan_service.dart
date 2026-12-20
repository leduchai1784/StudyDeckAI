/// An unsaved, rule-based study plan. This does not infer learner proficiency,
/// call a model, or write a calendar entry. Catalog adapters admit only lessons
/// that can actually be opened and have a published estimate.
class StudyPlanLesson {
  const StudyPlanLesson({
    required this.id,
    required this.title,
    required this.skill,
    required this.minutes,
    this.order = 0,
  });

  final String id;
  final String title;
  final String skill;
  final int minutes;
  final int order;
}

class StudyPlan {
  const StudyPlan._(
    this.budgetMinutes,
    this.reviewMinutes,
    this.lessons,
    this.shortestEligibleLessonMinutes,
  );

  final int budgetMinutes;
  final int reviewMinutes;
  final List<StudyPlanLesson> lessons;

  /// Smallest published estimate after skill and completion filters.
  /// This is not the amount of time the learner must study or have left.
  final int? shortestEligibleLessonMinutes;

  int get remainingMinutes => budgetMinutes - usedMinutes;

  int get usedMinutes =>
      lessons.fold(reviewMinutes, (total, lesson) => total + lesson.minutes);
}

class StudyPlanService {
  const StudyPlanService();

  static const supportedMinutes = {5, 10, 15, 30};

  StudyPlan propose({
    required int budgetMinutes,
    required Iterable<StudyPlanLesson> catalog,
    Set<String> preferredSkills = const {},
    Set<String> completedIds = const {},
    int dueCards = 0,
  }) {
    if (!supportedMinutes.contains(budgetMinutes)) {
      throw ArgumentError.value(budgetMinutes, 'budgetMinutes');
    }

    // This is a suggested timebox, not an estimate to complete all due cards.
    final reviewMinutes = dueCards > 0 ? 5 : 0;
    var remaining = budgetMinutes - reviewMinutes;
    final candidates = catalog
        .where(
          (lesson) =>
              lesson.id.trim().isNotEmpty &&
              lesson.title.trim().isNotEmpty &&
              lesson.minutes > 0 &&
              !completedIds.contains(lesson.id) &&
              (preferredSkills.isEmpty ||
                  preferredSkills.contains(lesson.skill)),
        )
        .toList()
      ..sort((a, b) {
        final order = a.order.compareTo(b.order);
        return order != 0 ? order : a.id.compareTo(b.id);
      });

    final selected = <StudyPlanLesson>[];
    final used = <String>{};
    int? shortestEligibleLessonMinutes;
    for (final lesson in candidates) {
      if (shortestEligibleLessonMinutes == null ||
          lesson.minutes < shortestEligibleLessonMinutes) {
        shortestEligibleLessonMinutes = lesson.minutes;
      }
      if (remaining < lesson.minutes || !used.add(lesson.id)) continue;
      selected.add(lesson);
      remaining -= lesson.minutes;
    }
    return StudyPlan._(
      budgetMinutes,
      reviewMinutes,
      List.unmodifiable(selected),
      shortestEligibleLessonMinutes,
    );
  }
}
