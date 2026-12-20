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
}
