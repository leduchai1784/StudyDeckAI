import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/features/onboarding/domain/onboarding_questions.dart';
import 'package:studydeck_ai/models/learner_onboarding.dart';
import 'package:studydeck_ai/services/survey_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (var mask = 0; mask < 16; mask++) {
    test(
        'optional survey resolves answer/skip combination $mask without fillers',
        () async {
      final survey = SurveyService.isolated()..selectAccount('a');
      for (final step in SurveyStep.values) {
        expect(survey.resumePath, step.path);
        if ((mask & (1 << step.index)) != 0) {
          await survey.answer(
              step, OnboardingQuestion.forStep(step).options.first, '');
        } else {
          await survey.skipQuestion(step);
        }
      }
      expect(survey.draft!.complete, isTrue);
      expect(survey.draft!.hasAnswers, mask != 0);
      expect(survey.draft!.responses.length + survey.draft!.skippedSteps.length,
          4);
      expect(survey.draft!.responses.containsKey('time'), (mask & 4) != 0);
      expect(survey.draft!.studyMinutes, (mask & 4) != 0 ? 5 : null);
      expect(
          survey.studyMinutes, isNull); // Draft answers are not saved settings.
      expect(survey.practicePriority, isNull);
      final restarted = SurveyService.isolated()..selectAccount('a');
      await restarted.restoreServerAnswers('a', survey.draft!.responses, null,
          skippedSteps: survey.draft!.skippedSteps, draftId: survey.draft!.id);
      expect(restarted.draft!.complete, isTrue);
      expect(restarted.draft!.skippedSteps, survey.draft!.skippedSteps);
      expect(restarted.draft!.responses, survey.draft!.responses);
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    });
  }

  test('a skipped question is resolved; editing it restores an answer',
      () async {
    final survey = SurveyService.isolated()..selectAccount('a');
    await survey.skipQuestion(SurveyStep.goal);
    await survey.skipQuestion(SurveyStep.level);
    expect(survey.resumePath, SurveyStep.time.path);
    await survey.answer(SurveyStep.goal,
        OnboardingQuestion.forStep(SurveyStep.goal).options.first, '');
    expect(survey.draft!.skippedSteps, {SurveyStep.level});
    expect(survey.draft!.validAnswer(SurveyStep.goal), isTrue);
    expect(survey.resumePath, SurveyStep.time.path);
  });

  for (final step in SurveyStep.values) {
    test('skip whole survey from ${step.name} resolves to no answers',
        () async {
      final survey = SurveyService.isolated()..selectAccount('a');
      for (final previous in SurveyStep.values.take(step.index)) {
        await survey.answer(
            previous, OnboardingQuestion.forStep(previous).options.first, '');
      }
      await survey.skipAllQuestions();
      expect(survey.draft!.complete, isTrue);
      expect(survey.draft!.hasAnswers, isFalse);
      expect(survey.draft!.responses, isEmpty);
      expect(survey.draft!.studyMinutes, isNull);
    });
  }

  test('legacy 60 stays raw until repaired or explicitly skipped', () async {
    final survey = SurveyService.isolated()..selectAccount('a');
    await survey.restoreServerAnswers('a', {'time': '60 phút/ngày'}, 60,
        skippedSteps: {SurveyStep.goal, SurveyStep.level, SurveyStep.priority});
    expect(survey.draft!.answers[SurveyStep.time]!.title, '60 phút/ngày');
    expect(survey.resumePath, SurveyStep.time.path);
    expect(survey.draft!.validResponses, isEmpty);
    await survey.skipQuestion(SurveyStep.time);
    expect(survey.draft!.complete, isTrue);
    expect(survey.draft!.responses, isEmpty);
  });

  test('no default daily minutes, target, or saved priority', () {
    final survey = SurveyService.isolated();
    expect(survey.studyMinutes, isNull);
    expect(survey.dailyLessonTarget, isNull);
    expect(survey.practicePriority, isNull);
    final row = LearnerOnboarding(
        {'user_id': 'a', 'study_minutes': 15, 'responses': {}},
        expectedUserId: 'a');
    expect(row.studyMinutes, isNull);
    expect(row.complete, isFalse);
    expect(
        LearnerOnboarding({'user_id': 'a', 'onboarding_status': 'completed'},
                expectedUserId: 'a')
            .complete,
        isFalse);
    expect(
        LearnerOnboarding({'user_id': 'a', 'verified_learning_progress': true},
                expectedUserId: 'a')
            .complete,
        isTrue);
  });

  test('an unconfirmed selection cannot make resume skip a question', () async {
    final survey = SurveyService.isolated()..selectAccount('a');
    await survey.answer(SurveyStep.goal,
        OnboardingQuestion.forStep(SurveyStep.goal).options.first, '');
    await survey.setAnswer(SurveyStep.level,
        OnboardingQuestion.forStep(SurveyStep.level).options.first, '',
        confirmed: false);
    expect(survey.draft!.validAnswer(SurveyStep.level), isTrue);
    expect(survey.resumePath, SurveyStep.level.path);
    expect(survey.draft!.validResponses.keys, ['goal']);
    await survey.confirmQuestion(SurveyStep.level);
    final id = survey.draft!.id;
    await survey.confirmQuestion(SurveyStep.level);
    expect(survey.draft!.id, id);
    expect(survey.resumePath, SurveyStep.time.path);
  });
}
