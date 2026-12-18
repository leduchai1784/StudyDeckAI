import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/services/survey_service.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/models/learner_onboarding.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('legacy parser validates referral and priority stays within one session',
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
    final parsed = OnboardingDraft.parse(old)!;
    expect(parsed.id, 'old-four');
    expect(parsed.resumePath, '/survey-priority');
    expect(parsed.complete, false);
    expect(parsed.answers.length, 3);
    expect(
        parsed.legacyAnswers['referral'], (old['answers'] as Map)['referral']);
    final survey = SurveyService.isolated();
    for (final entry in parsed.answers.entries) {
      await survey.answer(entry.key, entry.value.title, entry.value.icon);
    }
    await survey.answer(SurveyStep.priority, 'no_preference', '');
    await survey.prepareGoogle(fromSurvey: true);
    final restored = survey;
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
    expect(restored.practicePriority, isNull);
  });
  test(
      'stable code is separate from display label and server read-back verifies preferred_skills',
      () {
    for (final priority in PracticePriority.values) {
      final responses = {'practice_priority': priority.code};
      final data = {
        'user_id': 'a',
        'completed_draft_id': 'saved',
        'study_minutes': null,
        'onboarding_completed_at': '2026-12-15',
        'responses': responses,
        'preferred_skills':
            priority == PracticePriority.noPreference ? [] : [priority.code]
      };
      final row = LearnerOnboarding(data, expectedUserId: 'a');
      expect(row.practicePriority, priority);
      expect(row.confirmsDraft('saved', responses, null), true);
      expect(
          LearnerOnboarding({
            ...data,
            'preferred_skills': ['bad']
          }, expectedUserId: 'a')
              .confirmsDraft('saved', responses, null),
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
    expect(calls, 12);
    expect(await empty.suggest(PracticePriority.reading), isNull);
    expect(
        await FirstLessonService(load: (_) async => throw StateError('offline'))
            .suggest(PracticePriority.grammar),
        isNull);
  });
}
