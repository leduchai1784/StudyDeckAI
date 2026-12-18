import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/features/onboarding/domain/onboarding_questions.dart';
import 'package:studydeck_ai/services/survey_service.dart';

Future<void> completeSurvey(SurveyService survey) async {
  for (final step in SurveyStep.values) {
    await survey.answer(
        step, OnboardingQuestion.forStep(step).options.first, '');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('survey answers and OAuth intent never write preferences', () async {
    final survey = SurveyService.isolated();
    await completeSurvey(survey);
    await survey.prepareGoogle(fromSurvey: true);
    expect(survey.draft!.complete, isTrue);
    expect(survey.draft!.status, DraftStatus.pendingAuthentication);
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
  });

  test('restarting starts a new survey rather than the old summary', () async {
    final previous = SurveyService.isolated();
    await completeSurvey(previous);
    final restarted = SurveyService.isolated();
    await restarted.loadSurveyData();
    expect(restarted.draft, isNull);
    expect(restarted.resumePath, SurveyStep.goal.path);
  });

  test('sign-out clears a deferred guest result and account answers', () async {
    final survey = SurveyService.isolated();
    await completeSurvey(survey);
    survey.selectAccount('a');
    await survey.deferGuestDraft('a');
    await survey.answer(SurveyStep.goal, 'Luyện thi chứng chỉ quốc tế', '');
    survey.selectAccount(null);
    expect(survey.guestDraft, isNull);
    expect(survey.resumePath, SurveyStep.goal.path);
    survey.selectAccount('a');
    expect(survey.draft, isNull);
  });

  test('an answer queued before sign-out cannot recreate the old draft',
      () async {
    final survey = SurveyService.isolated();
    survey.selectAccount('a');
    final pending =
        survey.answer(SurveyStep.goal, 'Luyện thi chứng chỉ quốc tế', '');
    survey.selectAccount(null);
    await pending;
    survey.selectAccount('a');
    expect(survey.draft, isNull);
    expect(survey.guestDraft, isNull);
  });

  test('old survey storage is removed without touching session or settings',
      () async {
    final previous = SurveyService.isolated();
    await completeSurvey(previous);
    SharedPreferences.setMockInitialValues({
      SurveyService.storageKey: jsonEncode({'guest': previous.draft!.toJson()}),
      'studydeck_survey_goal_title_v1': 'Old goal',
      'studydeck_survey_goal_icon_v1': '',
      'sb-test-auth-token': 'test-fixture-only',
      'theme_mode': 'dark',
    });
    final survey = SurveyService.isolated();
    await survey.loadSurveyData();
    expect(survey.draft, isNull);
    expect(survey.resumePath, SurveyStep.goal.path);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), {'sb-test-auth-token', 'theme_mode'});
  });

  test('server answers still restore for the active account only', () async {
    final survey = SurveyService.isolated();
    survey.selectAccount('a');
    await survey.restoreServerAnswers(
        'a',
        {
          for (final step in SurveyStep.values)
            (step == SurveyStep.priority ? 'practice_priority' : step.name):
                OnboardingQuestion.forStep(step).options.first,
        },
        5);
    expect(survey.draft!.complete, isTrue);
    survey.selectAccount('b');
    expect(survey.draft, isNull);
    survey.selectAccount('a');
    expect(survey.draft, isNull);
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
  });
}
