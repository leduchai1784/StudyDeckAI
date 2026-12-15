import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/services/survey_service.dart';
import 'package:studydeck_ai/features/onboarding/domain/onboarding_questions.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final invalid in [
    (SurveyStep.goal, 'Obsolete goal'),
    (SurveyStep.level, 'B1'),
    (SurveyStep.time, '60 phút/ngày'),
    (SurveyStep.priority, ''),
  ]) {
    test(
        'Restored invalid ${invalid.$1.name} remains preserved and needs repair: ${invalid.$2}',
        () async {
      SharedPreferences.setMockInitialValues({});
      final service = SurveyService.isolated();
      service.selectAccount('a');
      final responses = {
        for (final step in SurveyStep.values)
          (step == SurveyStep.priority ? 'practice_priority' : step.name):
              OnboardingQuestion.forStep(step, goal: 'Chinh phục IELTS')
                  .options
                  .first,
        (invalid.$1 == SurveyStep.priority
            ? 'practice_priority'
            : invalid.$1.name): invalid.$2,
      };
      await service.restoreServerAnswers('a', responses, 5);
      expect(service.draft!.complete, isFalse);
      expect(service.resumePath, invalid.$1.path);
      expect(service.draft!.legacyAnswers, responses);
      await expectLater(service.markForSync('a'), throwsStateError);
      if (invalid.$2.isNotEmpty) {
        expect(service.draft!.answers[invalid.$1]!.title, invalid.$2);
      }
      expect(OnboardingDraft.parse(service.draft!.toJson())!.complete, isFalse);
    });
  }

  test('Legacy 60-minute draft resumes time without discarding other answers',
      () async {
    SharedPreferences.setMockInitialValues({});
    final service = SurveyService.isolated();
    for (final step in SurveyStep.values) {
      await service.answer(
          step,
          step == SurveyStep.time
              ? '60 phút/ngày'
              : OnboardingQuestion.forStep(step, goal: 'Chinh phục IELTS')
                  .options
                  .first,
          '');
    }
    final before = service.draft!.responses;
    final restored = SurveyService.isolated();
    await restored.loadSurveyData();
    expect(restored.draft!.complete, isFalse);
    expect(restored.draft!.unavailableStudyTime, isTrue);
    expect(restored.resumePath, SurveyStep.time.path);
    expect(restored.draft!.responses, before);
    await expectLater(restored.markForSync('guest'), throwsStateError);
    await restored.answer(SurveyStep.time, '10 phút/ngày', '');
    expect(restored.draft!.complete, isTrue);
    expect(restored.draft!.responses, {...before, 'time': '10 phút/ngày'});
  });

  test('Restored server answers never overwrite local edits or cross owners',
      () async {
    SharedPreferences.setMockInitialValues({});
    final service = SurveyService.isolated();
    service.selectAccount('a');
    await service.restoreServerAnswers(
        'a', {'goal': 'Cơ hội nghề nghiệp & Thăng tiến', 'level': 'B1'}, 60);
    await service.answer(SurveyStep.goal, 'Du lịch & Định cư nước ngoài', '');
    await service.setAnswer(SurveyStep.level, '', '');
    final id = service.draft!.id;
    await service.restoreServerAnswers(
        'a', {'goal': 'Cơ hội nghề nghiệp & Thăng tiến', 'level': 'B1'}, 30);
    expect(service.draft!.id, id);
    expect(service.draft!.answers.containsKey(SurveyStep.level), isFalse);
    service.selectAccount('b');
    expect(service.draft, isNull);
    await service.restoreServerAnswers(
        'b', {'goal': 'Phát triển bản thân & Rèn luyện trí não'}, 5);
    expect(service.draft!.answers[SurveyStep.goal]!.title,
        'Phát triển bản thân & Rèn luyện trí não');
    service.selectAccount('a');
    expect(service.draft!.answers[SurveyStep.goal]!.title,
        'Du lịch & Định cư nước ngoài');
    expect(service.draft!.unavailableStudyTime, isTrue);
  });

  test(
      'Invalid survey input cannot replace a stored draft or fake study duration',
      () async {
    SharedPreferences.setMockInitialValues({});
    final survey = SurveyService.isolated();
    await survey.answer(
        SurveyStep.goal, 'Cơ hội nghề nghiệp & Thăng tiến', 'x');
    final id = survey.draft!.id;
    await expectLater(
        survey.answer(SurveyStep.goal, ' ', 'x'), throwsArgumentError);
    expect(survey.draft!.id, id);
    await survey.answer(SurveyStep.level, 'Giao tiếp được câu đơn giản', 'x');
    await survey.answer(SurveyStep.priority, 'reading', 'x');
    await survey.answer(SurveyStep.time, '15 invalid units', 'x');
    expect(survey.draft!.complete, isFalse);
    expect(survey.resumePath, SurveyStep.time.path);
  });

  test('Restores the next step, the result, and the OAuth intent from disk',
      () async {
    SharedPreferences.setMockInitialValues({});
    final first = SurveyService.isolated();
    await first.answer(
        SurveyStep.goal, 'Cơ hội nghề nghiệp & Thăng tiến', '🎯');
    final original = first.draft!.id;

    final resumed = SurveyService.isolated();
    await resumed.loadSurveyData();
    expect(resumed.resumePath, '/survey-level');
    expect(resumed.draft!.id, original);
    await resumed.answer(SurveyStep.level, 'Giao tiếp được câu đơn giản', '📚');
    await resumed.answer(SurveyStep.time, '15 phút/ngày', '⏱️');
    await resumed.answer(SurveyStep.priority, 'reading', '');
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
      await service.answer(
          SurveyStep.goal, 'Cơ hội nghề nghiệp & Thăng tiến', '🎯');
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
    expect(service.resumePath, '/survey-goal');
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
        step == SurveyStep.time
            ? '15 phút/ngày'
            : OnboardingQuestion.forStep(step, goal: 'Chinh phục IELTS')
                .options
                .first,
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
