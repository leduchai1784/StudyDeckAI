import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/services/survey_service.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/models/learner_onboarding.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test(
      'legacy referral draft keeps first three answers and repairs only question four',
      () async {
    final now = DateTime.utc(2026, 12, 15).toIso8601String();
    final old = {
      'schemaVersion': 3,
      'draftId': 'old-four',
      'status': 'pendingAuthentication',
      'createdAt': now,
      'updatedAt': now,
      'answers': {
        'goal': {'title': 'Luyện thi chứng chỉ quốc tế', 'icon': ''},
        'level': {'title': 'Giao tiếp được câu đơn giản', 'icon': ''},
        'time': {'title': '15 phút/ngày', 'icon': ''},
        'referral': {'title': 'TikTok', 'icon': ''},
      }
    };
    SharedPreferences.setMockInitialValues({
      SurveyService.storageKey: jsonEncode({'guest': old})
    });
    final survey = SurveyService.isolated();
    await survey.loadSurveyData();
    expect(survey.draft!.id, 'old-four');
    expect(survey.resumePath, '/survey-priority');
    expect(survey.draft!.complete, false);
    expect(survey.draft!.answers.length, 3);
    expect(survey.draft!.legacyAnswers['referral'],
        (old['answers'] as Map)['referral']);
    await survey.answer(SurveyStep.priority, 'no_preference', '');
    await survey.prepareGoogle(fromSurvey: true);
    final restored = SurveyService.isolated();
    await restored.loadSurveyData();
    expect(restored.draft!.practicePriority, PracticePriority.noPreference);
    expect(restored.draft!.displayAnswer(SurveyStep.priority),
        'Chưa biết, gợi ý cho mình');
    expect(restored.draft!.responses.keys,
        ['goal', 'level', 'time', 'practice_priority']);
    await restored.claimGuestDraft('a');
    restored.selectAccount('a');
    expect(restored.draft!.practicePriority, PracticePriority.noPreference);
    restored.selectAccount('b');
    expect(restored.practicePriority, isNull);
    restored.selectAccount('a');
    expect(restored.practicePriority, PracticePriority.noPreference);
  });
  test(
      'stable code is separate from display label and server read-back verifies preferred_skills',
      () {
    for (final priority in PracticePriority.values) {
      final responses = {'practice_priority': priority.code};
      final data = {
        'user_id': 'a',
        'completed_draft_id': 'saved',
        'study_minutes': 15,
        'onboarding_completed_at': '2026-12-15',
        'responses': responses,
        'preferred_skills':
            priority == PracticePriority.noPreference ? [] : [priority.code]
      };
      final row = LearnerOnboarding(data, expectedUserId: 'a');
      expect(row.practicePriority, priority);
      expect(row.confirmsDraft('saved', responses, 15), true);
      expect(
          LearnerOnboarding({
            ...data,
            'preferred_skills': ['bad']
          }, expectedUserId: 'a')
              .confirmsDraft('saved', responses, 15),
          false);
      expect(PracticePriority.fromCode(priority.label), isNull);
    }
  });
  for (final priority in PracticePriority.values
      .where((p) => p != PracticePriority.noPreference)) {
    test('first lesson uses only selected ${priority.code} catalog', () async {
      final calls = <PracticePriority>[];
      final realFixture = FirstLessonSuggestion(
          id: 'fixture-${priority.code}',
          title: 'Existing fixture lesson',
          route: '/fixture');
      final service = FirstLessonService(load: (p) async {
        calls.add(p);
        return realFixture;
      });
      expect(await service.suggest(priority), same(realFixture));
      expect(calls, [priority]);
      expect(await service.suggest(priority, hasContinuing: true), isNull);
      expect(await service.suggest(priority, dueCount: 1), isNull);
      expect(calls, [priority]);
    });
  }
  test('unset, no preference, empty catalog and read error retain default',
      () async {
    var calls = 0;
    final empty = FirstLessonService(load: (_) async {
      calls++;
      return null;
    });
    expect(await empty.suggest(null), isNull);
    expect(await empty.suggest(PracticePriority.noPreference), isNull);
    expect(calls, 0);
    expect(await empty.suggest(PracticePriority.reading), isNull);
    expect(
        await FirstLessonService(load: (_) async => throw StateError('offline'))
            .suggest(PracticePriority.grammar),
        isNull);
  });
}
