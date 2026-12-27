import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/services/study_plan_service.dart';

void main() {
  const service = StudyPlanService();
  const lessons = [
    StudyPlanLesson(
      id: 'g2',
      title: 'Bài 2',
      skill: 'grammar',
      minutes: 15,
      order: 2,
    ),
    StudyPlanLesson(
      id: 'g1',
      title: 'Bài 1',
      skill: 'grammar',
      minutes: 12,
      order: 1,
    ),
    StudyPlanLesson(
      id: 'v1',
      title: 'Bộ từ',
      skill: 'cefr',
      minutes: 5,
      order: 3,
    ),
    StudyPlanLesson(
      id: 'bad',
      title: 'Không có thời lượng',
      skill: 'grammar',
      minutes: 0,
    ),
  ];

  test('remaining measured allowance caps due review and keeps daily goal separate', () {
    final due = service.propose(
      budgetMinutes: 30,
      effectiveBudgetMinutes: 2,
      catalog: lessons,
      dueCards: 4,
    );
    expect(due.budgetMinutes, 2);
    expect(due.reviewMinutes, 2);
    expect(due.usedMinutes, 2);
    expect(due.lessons, isEmpty);

    const short = StudyPlanLesson(id: 'short', title: 'Bài ngắn',
      skill: 'grammar', minutes: 2, order: 4);
    final fresh = service.propose(
      budgetMinutes: 30,
      effectiveBudgetMinutes: 2,
      catalog: [...lessons, short],
      preferredSkills: {'grammar'},
      completedIds: {'g1'},
    );
    expect(fresh.lessons.map((item) => item.id), ['short']);
    expect(fresh.usedMinutes, 2);
    for (final invalid in [0, -1, 31]) {
      expect(() => service.propose(budgetMinutes: 30,
        effectiveBudgetMinutes: invalid, catalog: lessons), throwsArgumentError);
    }
    // An arbitrary remaining allowance cannot replace a supported daily goal.
    expect(() => service.propose(budgetMinutes: 2, catalog: lessons),
        throwsArgumentError);
    expect(() => service.validateDraft(proposedLessonIds: ['short'],
      budgetMinutes: 2, catalog: [short]), throwsArgumentError);
  });

  test('keeps review and real lessons within the selected budget', () {
    final plan = service.propose(
      budgetMinutes: 30,
      catalog: lessons,
      preferredSkills: {'grammar'},
      dueCards: 4,
    );
    expect(plan.reviewMinutes, 5);
    expect(plan.lessons.map((l) => l.id), ['g1']);
    expect(plan.usedMinutes, 17);
  });

  test('skips completed items and excludes other skills', () {
    final plan = service.propose(
      budgetMinutes: 30,
      catalog: lessons,
      preferredSkills: {'grammar'},
      completedIds: {'g1'},
    );
    expect(plan.reviewMinutes, 0);
    expect(plan.lessons.map((l) => l.id), ['g2']);
  });

  test('cold start keeps the published order, with no duplicated lessons', () {
    final plan = service.propose(
      budgetMinutes: 30,
      catalog: [...lessons.reversed, lessons[1]],
    );
    expect(plan.lessons.map((l) => l.id), ['g1', 'g2']);
    expect(plan.usedMinutes, 27);
  });

  test('minimum estimate excludes invalid, completed and unrelated content',
      () {
    final plan = service.propose(
      budgetMinutes: 10,
      catalog: lessons,
      preferredSkills: {'grammar'},
      completedIds: {'g1'},
      dueCards: 2,
    );
    expect(plan.lessons, isEmpty);
    expect(plan.remainingMinutes, 5);
    expect(plan.shortestEligibleLessonMinutes, 15);

    final noEligible = service.propose(
      budgetMinutes: 10,
      catalog: lessons,
      preferredSkills: {'reading'},
    );
    expect(noEligible.shortestEligibleLessonMinutes, isNull);
  });

  test('shows an empty plan rather than inventing a shorter lesson', () {
    final plan = service.propose(
      budgetMinutes: 5,
      catalog: lessons,
      preferredSkills: {'grammar'},
    );
    expect(plan.lessons, isEmpty);
    expect(plan.usedMinutes, 0);
    expect(plan.remainingMinutes, 5);
    expect(plan.shortestEligibleLessonMinutes, 12);
    expect(
      () => service.propose(budgetMinutes: 60, catalog: lessons),
      throwsArgumentError,
    );
  });

  const conflicting = StudyPlanLesson(
    id: 'g1',
    title: 'Bài 1',
    skill: 'grammar',
    minutes: 4,
    order: 1,
  );

  test('conflicting catalog identities cannot supply a guessed duration', () {
    // Previously the row ordering could determine which estimate was used.
    for (final catalog in [
      [...lessons, conflicting],
      [conflicting, ...lessons.reversed],
    ]) {
      final plan = service.propose(
        budgetMinutes: 15,
        catalog: catalog,
        preferredSkills: {'grammar'},
        dueCards: 1,
      );
      expect(plan.lessons, isEmpty);
      expect(plan.usedMinutes, 5);
      expect(plan.shortestEligibleLessonMinutes, 15);
    }
  });

  test('validated draft uses only trusted titles and estimates', () {
    final plan = service.validateDraft(
      proposedLessonIds: ['g1', 'v1'],
      budgetMinutes: 30,
      catalog: [...lessons.reversed, lessons[1]],
      dueCards: 3,
    );
    expect(plan.lessons.map((lesson) => lesson.id), ['g1', 'v1']);
    expect(plan.lessons.first, same(lessons[1]));
    expect(plan.lessons.first.title, 'Bài 1');
    expect(plan.lessons.map((lesson) => lesson.minutes), [12, 5]);
    expect(plan.usedMinutes, 22);
    expect(plan.remainingMinutes, 8);
    expect(() => plan.lessons.clear(), throwsUnsupportedError);
  });

  test('the rules and external draft use the same materialization', () {
    final rule = service.propose(
      budgetMinutes: 30,
      catalog: lessons,
      preferredSkills: {'grammar'},
      dueCards: 1,
    );
    final validated = service.validateDraft(
      proposedLessonIds: rule.lessons.map((lesson) => lesson.id).toList(),
      budgetMinutes: 30,
      catalog: lessons,
      preferredSkills: {'grammar'},
      dueCards: 1,
    );
    expect(validated.usedMinutes, rule.usedMinutes);
    expect(validated.reviewMinutes, rule.reviewMinutes);
    expect(validated.shortestEligibleLessonMinutes,
        rule.shortestEligibleLessonMinutes);
    expect(validated.lessons, rule.lessons);
  });

  Matcher failsWith(StudyPlanDraftError reason) => throwsA(
      isA<StudyPlanDraftException>().having((error) => error.reason, 'reason', reason));

  test('rejects forged, empty, invalid-duration and ambiguous IDs', () {
    for (final id in ['not-in-catalog', '', ' g1', 'bad', 'g1']) {
      expect(
        () => service.validateDraft(
          proposedLessonIds: [id],
          budgetMinutes: 30,
          catalog: [...lessons, conflicting],
        ),
        failsWith(StudyPlanDraftError.unavailableLesson),
      );
    }
  });

  test('rejects completed and unrelated activities rather than repairing output',
      () {
    expect(
      () => service.validateDraft(
        proposedLessonIds: ['g1'],
        budgetMinutes: 30,
        catalog: lessons,
        completedIds: {'g1'},
      ),
      failsWith(StudyPlanDraftError.unavailableLesson),
    );
    expect(
      () => service.validateDraft(
        proposedLessonIds: ['v1'],
        budgetMinutes: 30,
        catalog: lessons,
        preferredSkills: {'grammar'},
      ),
      failsWith(StudyPlanDraftError.unavailableLesson),
    );
  });

  test('rejects duplicate, out-of-order and oversized drafts', () {
    expect(
      () => service.validateDraft(
        proposedLessonIds: ['g1', 'g1'],
        budgetMinutes: 30,
        catalog: lessons,
      ),
      failsWith(StudyPlanDraftError.duplicateLesson),
    );
    expect(
      () => service.validateDraft(
        proposedLessonIds: ['v1', 'g1'],
        budgetMinutes: 30,
        catalog: lessons,
      ),
      failsWith(StudyPlanDraftError.outOfOrder),
    );
    expect(
      () => service.validateDraft(
        proposedLessonIds: List.filled(31, 'g1'),
        budgetMinutes: 30,
        catalog: lessons,
      ),
      failsWith(StudyPlanDraftError.tooManyLessons),
    );
  });

  test('revalidating against fresh evidence catches an exhausted budget', () {
    final proposed = service.validateDraft(
      proposedLessonIds: ['g1', 'g2'],
      budgetMinutes: 30,
      catalog: lessons,
    );
    expect(proposed.usedMinutes, 27);
    // The same draft no longer fits after due review becomes necessary.
    expect(
      () => service.validateDraft(
        proposedLessonIds: ['g1', 'g2'],
        budgetMinutes: 30,
        catalog: lessons,
        dueCards: 2,
      ),
      failsWith(StudyPlanDraftError.overBudget),
    );
    // Invalid external budgets are checked even for an empty draft.
    expect(
      () => service.validateDraft(
        proposedLessonIds: [],
        budgetMinutes: 60,
        catalog: lessons,
      ),
      throwsArgumentError,
    );
    final empty = service.validateDraft(
      proposedLessonIds: [],
      budgetMinutes: 5,
      catalog: lessons,
      dueCards: 2,
    );
    expect(empty.lessons, isEmpty);
    expect(empty.usedMinutes, 5);
  });
}
