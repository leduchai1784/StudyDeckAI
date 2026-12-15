import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/services/survey_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
      'Invalid survey input cannot replace a stored draft or fake study duration',
      () async {
    SharedPreferences.setMockInitialValues({});
    final survey = SurveyService.isolated();
    await survey.answer(SurveyStep.goal, 'Existing goal', 'x');
    final id = survey.draft!.id;
    await expectLater(
        survey.answer(SurveyStep.goal, ' ', 'x'), throwsArgumentError);
    expect(survey.draft!.id, id);
    await survey.answer(SurveyStep.level, 'Self assessed', 'x');
    await survey.answer(SurveyStep.target, 'B2', 'x');
    await survey.answer(SurveyStep.skills, 'Reading', 'x');
    await survey.answer(SurveyStep.preferences, 'Flashcards', 'x');
    await survey.answer(SurveyStep.time, '15 invalid units', 'x');
    expect(survey.draft!.complete, isFalse);
    expect(survey.resumePath, SurveyStep.time.path);
  });

  test('Restores the next step, the result, and the OAuth intent from disk',
      () async {
    SharedPreferences.setMockInitialValues({});
    final first = SurveyService.isolated();
    await first.answer(SurveyStep.goal, 'Mục tiêu thật', '🎯');
    final original = first.draft!.id;

    final resumed = SurveyService.isolated();
    await resumed.loadSurveyData();
    expect(resumed.resumePath, '/survey-level');
    expect(resumed.draft!.id, original);
    await resumed.answer(SurveyStep.level, 'Tự đánh giá', '📚');
    await resumed.answer(SurveyStep.time, '15 phút/ngày', '⏱️');
    await resumed.answer(SurveyStep.target, 'B2', '');
    await resumed.answer(SurveyStep.skills, 'Reading', '');
    await resumed.answer(SurveyStep.preferences, 'Flashcards', '');
    final completed = resumed.draft!.id;
    await resumed.prepareGoogle(fromSurvey: true);

    final relaunched = SurveyService.isolated();
    await relaunched.loadSurveyData();
    expect(relaunched.resumePath, '/survey-summary');
    expect(relaunched.draft!.status, DraftStatus.pendingAuthentication);
    await relaunched.claimGuestDraft('account-a');
    relaunched.selectAccount('account-a');
    final submitted = relaunched.draft!;
    expect(submitted.id, completed);
    expect(submitted.status, DraftStatus.pendingSync);

    await relaunched.claimGuestDraft('account-b');
    relaunched.selectAccount('account-b');
    expect(relaunched.draft, isNull);
    expect(relaunched.guestDraft, isNull);
    relaunched.selectAccount('account-a');
    expect(relaunched.draft!.id, completed);
    await relaunched.finishSync('account-a', submitted);
    expect(relaunched.draft, isNull);
  });

  test('Malformed and unknown versions reopen safely without inventing answers',
      () async {
    for (final raw in [
      '{not json',
      '{"guest":{"schemaVersion":99,"draftId":"future"}}',
    ]) {
      SharedPreferences.setMockInitialValues({SurveyService.storageKey: raw});
      final service = SurveyService.isolated();
      await service.loadSurveyData();
      expect(service.draft, isNull);
      expect(service.resumePath, '/survey-goal');
      expect(
          (await SharedPreferences.getInstance())
              .getString(SurveyService.storageKey),
          raw);
      await service.answer(SurveyStep.goal, 'Mục tiêu mới', '🎯');
      expect(service.resumePath, '/survey-level');
    }
  });

  test('Imports genuine v1 answers while leaving missing steps incomplete',
      () async {
    SharedPreferences.setMockInitialValues({
      'studydeck_survey_goal_title_v1': 'Du lịch & Khám phá',
      'studydeck_survey_goal_icon_v1': '🎯',
    });
    final service = SurveyService.isolated();
    await service.loadSurveyData();
    expect(
        service.draft?.answers[SurveyStep.goal]?.title, 'Du lịch & Khám phá');
    expect(service.resumePath, '/survey-level');
    expect(service.draft?.complete, isFalse);
  });
  test('Remembers which account deferred a guest draft after relaunch',
      () async {
    SharedPreferences.setMockInitialValues({});
    final service = SurveyService.isolated();
    await service.answer(SurveyStep.goal, 'Mục tiêu', '🎯');
    await service.deferGuestDraft('account-a');
    final relaunched = SurveyService.isolated();
    await relaunched.loadSurveyData();
    expect(relaunched.guestDraft!.dismissedBy, contains('account-a'));
    expect(relaunched.guestDraft!.dismissedBy, isNot(contains('account-b')));
    await relaunched.answer(SurveyStep.level, 'Mới bắt đầu', '📚');
    expect(relaunched.guestDraft!.dismissedBy, isEmpty);
  });
  test(
      'Keeps an existing account draft when a guest draft is explicitly claimed',
      () async {
    SharedPreferences.setMockInitialValues({});
    final service = SurveyService.isolated();
    service.selectAccount('account-a');
    await service.answer(SurveyStep.goal, 'Bản nháp trước', '🎯');
    final oldId = service.draft!.id;
    service.selectAccount(null);
    for (final step in SurveyStep.values) {
      await service.answer(
        step,
        step == SurveyStep.time ? '15 phút/ngày' : 'Khảo sát mới',
        '📘',
      );
    }
    final guestId = service.draft!.id;
    await service.prepareGoogle(fromSurvey: true);
    service.selectAccount('account-b');
    expect(service.draft, isNull);
    expect(service.guestDraft?.id, guestId);
    service.selectAccount('account-a');
    expect(service.draft?.id, oldId);
    await service.claimGuestDraft('account-a');
    expect(service.draft?.id, guestId);
    final stored = (await SharedPreferences.getInstance())
        .getString(SurveyService.storageKey)!;
    expect(stored, contains('archive:account-a:$oldId'));
  });
}
