import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/services/study_plan_service.dart';

void main() {
  final fixtures = (jsonDecode(File(
    'tool/learning-agent-isolated/plan_parity.synthetic.json',
  ).readAsStringSync()) as List).cast<Map<String, dynamic>>();
  for (final fixture in fixtures) {
    test('Dart validation parity: ${fixture['name']}', () {
      final catalog = (fixture['catalog'] as List).map((raw) {
        final row = raw as Map<String, dynamic>;
        return StudyPlanLesson(
          id: row['id'] as String,
          title: row['title'] as String,
          skill: row['skill'] as String,
          minutes: row['minutes'] as int,
          order: row['order'] as int,
        );
      }).toList();
      final preferred = (fixture['preferredSkills'] as List).cast<String>().toSet();
      final completed = (fixture['completedIds'] as List).cast<String>().toSet();
      const service = StudyPlanService();
      final rule = service.propose(
        budgetMinutes: fixture['budgetMinutes'] as int,
        dueCards: fixture['dueCards'] as int,
        preferredSkills: preferred,
        completedIds: completed,
        catalog: catalog,
      );
      expect(rule.lessons.map((lesson) => lesson.id), fixture['ruleIds']);
      final draft = service.validateDraft(
        proposedLessonIds: (fixture['modelIds'] as List).cast<String>(),
        budgetMinutes: fixture['budgetMinutes'] as int,
        dueCards: fixture['dueCards'] as int,
        preferredSkills: preferred,
        completedIds: completed,
        catalog: catalog,
      );
      expect(draft.reviewMinutes, fixture['reviewMinutes']);
      expect(draft.usedMinutes, fixture['modelUsedMinutes']);
      expect(draft.lessons.map((lesson) => lesson.id), fixture['modelIds']);
    });
  }
}
