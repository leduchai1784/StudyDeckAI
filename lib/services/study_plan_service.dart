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

/// Safe, typed failure without untrusted IDs, content or model text.
enum StudyPlanDraftError {
  tooManyLessons,
  duplicateLesson,
  unavailableLesson,
  outOfOrder,
  overBudget,
}

class StudyPlanDraftException implements Exception {
  const StudyPlanDraftException(this.reason);

  final StudyPlanDraftError reason;
}

class StudyPlanService {
  const StudyPlanService();

  static const supportedMinutes = {5, 10, 15, 30};
  // Each eligible activity takes at least one minute; no draft can contain
  // more than 30 new lessons within the maximum supported time budget.
  static const maxDraftLessons = 30;

  StudyPlan propose({
    required int budgetMinutes,
    required Iterable<StudyPlanLesson> catalog,
    Set<String> preferredSkills = const {},
    Set<String> completedIds = const {},
    int dueCards = 0,
    int? effectiveBudgetMinutes,
  }) {
    // A daily target is a saved preference; a measured remaining allowance
    // may be a smaller positive number. Keep external draft validation and
    // ordinary full-budget callers on the original supported targets.
    final fullReview = _reviewMinutes(budgetMinutes, dueCards);
    final budget = effectiveBudgetMinutes ?? budgetMinutes;
    if (budget <= 0 || budget > budgetMinutes) {
      throw ArgumentError.value(effectiveBudgetMinutes, 'effectiveBudgetMinutes');
    }
    final reviewMinutes = fullReview > budget ? budget : fullReview;
    final candidates = _eligible(catalog, preferredSkills, completedIds);
    var remaining = budget - reviewMinutes;
    final selectedIds = <String>[];
    for (final lesson in candidates) {
      if (remaining < lesson.minutes) continue;
      selectedIds.add(lesson.id);
      remaining -= lesson.minutes;
    }
    // The existing rules and a future external planner use the same boundary.
    return _validateIds(budget, reviewMinutes, candidates, selectedIds);
  }

  /// Validate a draft proposed by an external planner, not a saved plan or
  /// permission to execute. The proposal supplies only ordered lesson IDs:
  /// titles, skills, duration, eligibility and due reviews come exclusively
  /// from the caller's current trusted catalog and scoped learner evidence.
  ///
  /// This is a read-only prerequisite, not an Agent runtime. Revalidate
  /// against fresh evidence before use; a future durable write still requires
  /// verified ownership and separate, proposal-bound confirmation.
  StudyPlan validateDraft({
    required List<String> proposedLessonIds,
    required int budgetMinutes,
    required Iterable<StudyPlanLesson> catalog,
    Set<String> preferredSkills = const {},
    Set<String> completedIds = const {},
    int dueCards = 0,
  }) {
    final reviewMinutes = _reviewMinutes(budgetMinutes, dueCards);
    // Reject oversized external proposals before iterating catalog evidence.
    if (proposedLessonIds.length > maxDraftLessons) {
      throw const StudyPlanDraftException(StudyPlanDraftError.tooManyLessons);
    }
    final candidates = _eligible(catalog, preferredSkills, completedIds);
    return _validateIds(
        budgetMinutes, reviewMinutes, candidates, proposedLessonIds);
  }

  int _reviewMinutes(int budgetMinutes, int dueCards) {
    if (!supportedMinutes.contains(budgetMinutes)) {
      throw ArgumentError.value(budgetMinutes, 'budgetMinutes');
    }
    // This is a suggested timebox, not an estimate to complete all due cards.
    return dueCards > 0 ? 5 : 0;
  }

  List<StudyPlanLesson> _eligible(
    Iterable<StudyPlanLesson> catalog,
    Set<String> preferredSkills,
    Set<String> completedIds,
  ) {
    final unique = <String, StudyPlanLesson>{};
    final conflicts = <String>{};
    for (final lesson in catalog) {
      // Exact duplicates are harmless; contradictory records are not.
      // Detect conflicts BEFORE filtering by skill, duration or completion.
      final prior = unique[lesson.id];
      if (prior == null) {
        unique[lesson.id] = lesson;
      } else if (prior.title != lesson.title ||
          prior.skill != lesson.skill ||
          prior.minutes != lesson.minutes ||
          prior.order != lesson.order) {
        conflicts.add(lesson.id);
      }
    }
    return unique.values
        .where(
          (lesson) =>
              !conflicts.contains(lesson.id) &&
              lesson.id.trim().isNotEmpty &&
              lesson.id == lesson.id.trim() &&
              lesson.title.trim().isNotEmpty &&
              lesson.skill.trim().isNotEmpty &&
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
  }

  StudyPlan _validateIds(
    int budgetMinutes,
    int reviewMinutes,
    List<StudyPlanLesson> candidates,
    List<String> proposedLessonIds,
  ) {
    if (proposedLessonIds.length > maxDraftLessons) {
      throw const StudyPlanDraftException(StudyPlanDraftError.tooManyLessons);
    }
    final byId = {
      for (final (index, lesson) in candidates.indexed)
        lesson.id: (index: index, lesson: lesson),
    };
    final selected = <StudyPlanLesson>[];
    final seen = <String>{};
    var lastIndex = -1;
    var remaining = budgetMinutes - reviewMinutes;
    for (final id in proposedLessonIds) {
      if (!seen.add(id)) {
        throw const StudyPlanDraftException(StudyPlanDraftError.duplicateLesson);
      }
      final candidate = byId[id];
      if (candidate == null) {
        throw const StudyPlanDraftException(
            StudyPlanDraftError.unavailableLesson);
      }
      // Until a trusted prerequisite graph is available, preserve published
      // order. A model must not guess relationships or reorder prerequisites.
      if (candidate.index <= lastIndex) {
        throw const StudyPlanDraftException(StudyPlanDraftError.outOfOrder);
      }
      if (candidate.lesson.minutes > remaining) {
        throw const StudyPlanDraftException(StudyPlanDraftError.overBudget);
      }
      selected.add(candidate.lesson);
      lastIndex = candidate.index;
      remaining -= candidate.lesson.minutes;
    }

    int? shortestEligibleLessonMinutes;
    for (final lesson in candidates) {
      if (shortestEligibleLessonMinutes == null ||
          lesson.minutes < shortestEligibleLessonMinutes) {
        shortestEligibleLessonMinutes = lesson.minutes;
      }
    }

    return StudyPlan._(
      budgetMinutes,
      reviewMinutes,
      List.unmodifiable(selected),
      shortestEligibleLessonMinutes,
    );
  }
}
