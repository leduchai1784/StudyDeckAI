import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/services/survey_service.dart';
import 'package:studydeck_ai/features/onboarding/application/onboarding_controller.dart';
import 'package:studydeck_ai/features/onboarding/domain/onboarding_questions.dart';
import 'package:studydeck_ai/features/onboarding/screens/survey_question_screen.dart';
import 'package:studydeck_ai/shared/widgets/design_system.dart';
import 'package:studydeck_ai/shared/widgets/survey_step_layout.dart';

import '../helpers/survey_ui_setup.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> choose(WidgetTester tester, String label) async {
    final choice = find.text(PracticePriority.fromCode(label)?.label ?? label);
    await tester.ensureVisible(choice);
    await tester.tap(choice);
    await tester.pumpAndSettle();
  }

  testWidgets(
      'four steps validate, retain Back choices and do not survive restart',
      (tester) async {
    final survey = SurveyService.isolated();
    final router = GoRouter(initialLocation: SurveyStep.goal.path, routes: [
      for (final step in SurveyStep.values)
        GoRoute(
            path: step.path,
            builder: (_, __) => SurveyQuestionScreen(step: step)),
      GoRoute(
          path: SurveyStep.resultPath,
          builder: (_, __) => const Scaffold(body: Text('Review choices'))),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
        overrides: [
          onboardingSurveyProvider.overrideWithValue(survey),
          onboardingSetupProvider.overrideWithValue(SurveyUiSetup(survey))
        ],
        child: MaterialApp.router(
            theme: AppTheme.lightTheme, routerConfig: router)));
    await tester.pumpAndSettle();
    expect(tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed,
        isNull);
    Set<int>? progress() {
      final bar = tester
          .widget<OnboardingProgressBar>(find.byType(OnboardingProgressBar));
      for (var step = 1; step <= 4; step++) {
        final segment = tester.widget<AnimatedContainer>(
            find.byKey(ValueKey('survey-progress-step-$step')));
        expect(
            (segment.decoration! as BoxDecoration).color,
            step <= bar.currentStep
                ? AppColors.of(
                        tester.element(find.byType(OnboardingProgressBar)))
                    .primary
                : AppColors.of(
                        tester.element(find.byType(OnboardingProgressBar)))
                    .primaryContainer);
      }
      return bar.completedSteps;
    }

    expect(progress(), isEmpty);
    const answers = [
      'Luyện thi chứng chỉ quốc tế',
      'Giao tiếp được câu đơn giản',
      '30 phút/ngày',
      'reading'
    ];
    for (var index = 0; index < SurveyStep.values.length; index++) {
      expect(find.text('Bước ${index + 1}/4'), findsOneWidget);
      expect(progress(), isNot(contains(index + 1)));
      await choose(tester, answers[index]);
      expect(progress(), isNot(contains(index + 1)));
      final restored = SurveyService.isolated();
      await restored.loadSurveyData();
      expect(restored.draft, isNull);
      if (index > 0) {
        await tester.ensureVisible(find.byTooltip('Quay lại'));
        await tester.tap(find.byTooltip('Quay lại'));
        await tester.pumpAndSettle();
        expect(find.text('Bước $index/4'), findsOneWidget);
        expect(progress(), isNot(contains(index + 1)));
        await tester.ensureVisible(find.byType(PrimaryButton));
        await tester.tap(find.byType(PrimaryButton));
        await tester.pumpAndSettle();
        expect(
            tester
                .widget<SurveyStepLayout>(find.byType(SurveyStepLayout))
                .selectedIndex,
            OnboardingQuestion.forStep(SurveyStep.values[index])
                .options
                .indexOf(answers[index]));
      }
      await tester.ensureVisible(find.byType(PrimaryButton));
      await tester.tap(find.byType(PrimaryButton));
      await tester.pumpAndSettle();
    }
    expect(find.text('Review choices'), findsOneWidget);
    expect(survey.draft!.complete, isTrue);
    expect(survey.draft!.studyMinutes, 30);
    expect(survey.draft!.responses.keys,
        ['goal', 'level', 'time', 'practice_priority']);
  });

  test('six-step drafts retain raw answers and require real four-step answers',
      () async {
    final survey = SurveyService.isolated();
    await survey.answer(SurveyStep.goal, 'Công việc', '');
    final original = survey.draft!.toJson();
    final raw = {
      ...original,
      'schemaVersion': 2,
      'status': 'pendingSync',
      'answers': {
        'goal': {'title': 'Công việc', 'icon': ''},
        'level': {'title': 'B1', 'icon': ''},
        'target': {'title': 'IELTS 7.0', 'icon': ''},
        'skills': {'title': 'Reading', 'icon': ''},
        'time': {'title': '15 phút/ngày', 'icon': ''},
        'preferences': {'title': 'Flashcards', 'icon': ''},
      },
    };
    final parsed = OnboardingDraft.parse(raw)!;
    expect(parsed.id, original['draftId']);
    expect(parsed.complete, isFalse);
    expect(parsed.status, DraftStatus.inProgress);
    expect(parsed.resumePath, SurveyStep.goal.path);
    expect(parsed.legacyAnswers, raw['answers']);
    final restored = survey;
    for (final step in SurveyStep.values) {
      await restored.answer(
          step, OnboardingQuestion.forStep(step).options.first, '');
    }
    final relaunched = SurveyService.isolated();
    await relaunched.loadSurveyData();
    expect(relaunched.draft, isNull);
    expect(restored.draft!.complete, isTrue);
    expect(restored.draft!.responses.keys,
        ['goal', 'level', 'time', 'practice_priority']);
    expect(restored.draft!.responses, isNot(contains('target')));
    final v1 = OnboardingDraft.parse(
        {...restored.draft!.toJson(), 'schemaVersion': 1})!;
    expect(v1.complete, isTrue);
    expect(v1.resumePath, SurveyStep.resultPath);
    expect(OnboardingDraft.parse(v1.toJson())!.legacyAnswers, v1.legacyAnswers);
  });

  testWidgets(
      '60-minute warning preserves choices until a supported time is selected',
      (tester) async {
    final survey = SurveyService.isolated();
    await survey.answer(SurveyStep.goal, 'Công việc', '');
    await survey.answer(SurveyStep.time, '60 phút/ngày', '');
    await tester.pumpWidget(ProviderScope(
        overrides: [
          onboardingSurveyProvider.overrideWithValue(survey),
          onboardingSetupProvider.overrideWithValue(SurveyUiSetup(survey))
        ],
        child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const SurveyQuestionScreen(step: SurveyStep.time))));
    await tester.pumpAndSettle();
    expect(find.text('60 phút/ngày'), findsNothing);
    expect(
        find.text(
            'Mốc 60 phút không còn khả dụng. Bạn chọn lại thời lượng nhé.'),
        findsOneWidget);
    expect(tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed,
        isNull);
    await choose(tester, '5 phút/ngày');
    expect(survey.draft!.studyMinutes, 5);
    expect(survey.draft!.answers[SurveyStep.goal]!.title, 'Công việc');
    expect(find.textContaining('Mốc 60 phút'), findsNothing);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('time list scrolls with keyboard at 390dp scale $scale',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final survey = SurveyService.isolated();
      await tester.pumpWidget(ProviderScope(
          overrides: [
            onboardingSurveyProvider.overrideWithValue(survey),
            onboardingSetupProvider.overrideWithValue(SurveyUiSetup(survey))
          ],
          child: MaterialApp(
              theme: AppTheme.darkTheme,
              builder: (_, child) => MediaQuery(
                  data: MediaQueryData(
                      size: const Size(390, 844),
                      viewInsets: const EdgeInsets.only(bottom: 280),
                      textScaler: TextScaler.linear(scale)),
                  child: child!),
              home: const SurveyQuestionScreen(step: SurveyStep.time))));
      await tester.pumpAndSettle();
      final first =
          tester.getRect(find.byKey(const ValueKey('survey-choice-0')));
      final second =
          tester.getRect(find.byKey(const ValueKey('survey-choice-1')));
      expect(second.top, greaterThan(first.top));
      await choose(tester, '30 phút/ngày');
      await tester.ensureVisible(find.byType(PrimaryButton));
      expect(tester.getRect(find.byType(PrimaryButton)).bottom,
          lessThanOrEqualTo(564));
      expect(tester.takeException(), isNull);
    });
  }

  for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
    for (final size in const [
      Size(320, 568),
      Size(390, 844),
      Size(800, 1280)
    ]) {
      for (final scale in [1.0, 2.0]) {
        for (final step in SurveyStep.values) {
          testWidgets(
              '${theme.brightness.name} ${step.name} $size scale $scale',
              (tester) async {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            final survey = SurveyService.isolated();
            await survey.answer(SurveyStep.goal, 'Chinh phục IELTS', '');
            await tester.pumpWidget(ProviderScope(
                overrides: [
                  onboardingSurveyProvider.overrideWithValue(survey),
                  onboardingSetupProvider
                      .overrideWithValue(SurveyUiSetup(survey))
                ],
                child: MaterialApp(
                    theme: theme,
                    builder: (_, child) => MediaQuery(
                        data: MediaQueryData(
                            size: size,
                            padding: const EdgeInsets.only(top: 24, bottom: 20),
                            textScaler: TextScaler.linear(scale)),
                        child: child!),
                    home: SurveyQuestionScreen(step: step))));
            await tester.pumpAndSettle();
            final q =
                OnboardingQuestion.forStep(step, goal: 'Chinh phục IELTS');
            await choose(tester, q.options.last);
            await tester.ensureVisible(find.byType(PrimaryButton));
            final button = tester.getRect(find.byType(PrimaryButton));
            expect(button.left, greaterThanOrEqualTo(0));
            expect(button.right, lessThanOrEqualTo(size.width));
            expect(button.bottom, lessThanOrEqualTo(size.height - 20));
            expect(
                tester
                    .widget<SurveyStepLayout>(find.byType(SurveyStepLayout))
                    .selectedIndex,
                q.options.length - 1);
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  }
}
