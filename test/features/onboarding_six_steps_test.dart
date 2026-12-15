import 'dart:convert';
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

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> choose(WidgetTester tester, String label) async {
    final choice = find.widgetWithText(SelectionCard, label);
    await tester.ensureVisible(choice);
    await tester.tap(choice);
    await tester.pumpAndSettle();
  }

  testWidgets(
      'six steps validate, persist on Back/restart and retain multi-select',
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
        overrides: [onboardingSurveyProvider.overrideWithValue(survey)],
        child: MaterialApp.router(
            theme: AppTheme.lightTheme, routerConfig: router)));
    await tester.pumpAndSettle();
    expect(tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed,
        isNull);
    Set<int>? progress() {
      final bar = tester
          .widget<OnboardingProgressBar>(find.byType(OnboardingProgressBar));
      for (var step = 1; step <= 6; step++) {
        final segment = tester.widget<AnimatedContainer>(
            find.byKey(ValueKey('survey-progress-step-$step')));
        expect(
            (segment.decoration! as BoxDecoration).color,
            bar.completedSteps!.contains(step)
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
      'Chinh phục IELTS',
      'Chưa xác định',
      'IELTS 6.5',
      'Listening',
      '60 phút/ngày',
      'Flashcards'
    ];
    for (var index = 0; index < SurveyStep.values.length; index++) {
      expect(find.text('Bước ${index + 1}/6'), findsOneWidget);
      expect(progress(), isNot(contains(index + 1)));
      await choose(tester, answers[index]);
      expect(progress(), contains(index + 1));
      if (index == 3) {
        await choose(tester, 'Listening');
        expect(progress(), isNot(contains(4)));
        expect(
            tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed,
            isNull);
        await choose(tester, 'Listening');
        await choose(tester, 'Writing');
        await choose(tester, 'Listening');
        expect(survey.draft!.answers[SurveyStep.skills]!.title, 'Writing');
        await choose(tester, 'Listening');
      }
      if (index == 5) await choose(tester, 'AI conversations');
      final restored = SurveyService.isolated();
      await restored.loadSurveyData();
      expect(restored.draft!.answers, survey.draft!.answers);
      if (index > 0) {
        await tester.ensureVisible(find.byTooltip('Quay lại'));
        await tester.tap(find.byTooltip('Quay lại'));
        await tester.pumpAndSettle();
        expect(find.text('Bước $index/6'), findsOneWidget);
        expect(progress(), contains(index + 1));
        await tester.tap(find.byType(PrimaryButton));
        await tester.pumpAndSettle();
        expect(
            tester
                .widget<SelectionCard>(
                    find.widgetWithText(SelectionCard, answers[index]))
                .selected,
            isTrue);
      }
      await tester.tap(find.byType(PrimaryButton));
      await tester.pumpAndSettle();
    }
    expect(find.text('Review choices'), findsOneWidget);
    expect(survey.draft!.complete, isTrue);
    expect(survey.draft!.studyMinutes, 60);
    expect(
        survey.draft!.responses.keys,
        containsAll(
            ['goal', 'level', 'target', 'skills', 'time', 'preferences']));
    expect(survey.draft!.responses, isNot(contains('referral')));
  });

  test('changing goal invalidates only an incompatible target; v1 is retained',
      () async {
    final survey = SurveyService.isolated();
    await survey.answer(SurveyStep.goal, 'Chinh phục IELTS', '');
    await survey.answer(SurveyStep.target, 'IELTS 7.0', '');
    await survey.answer(SurveyStep.skills, 'Reading', '');
    await survey.answer(SurveyStep.goal, 'Giao tiếp tiếng Anh', '');
    expect(survey.draft!.answers.containsKey(SurveyStep.target), isFalse);
    expect(survey.draft!.answers[SurveyStep.skills]!.title, 'Reading');
    await survey.setAnswer(SurveyStep.skills, '', '');
    expect(survey.draft!.answers.containsKey(SurveyStep.skills), isFalse);
    final old = {
      ...survey.draft!.toJson(),
      'schemaVersion': 1,
      'answers': {
        'goal': {'title': 'Công việc', 'icon': ''},
        'referral': {'title': 'Bạn bè', 'icon': ''}
      }
    };
    final migrated = OnboardingDraft.parse(jsonDecode(jsonEncode(old)))!;
    expect(migrated.complete, isFalse);
    expect(migrated.resumePath, SurveyStep.level.path);
    expect(migrated.legacyAnswers['referral']['title'], 'Bạn bè');
    expect(OnboardingDraft.parse(migrated.toJson())!.legacyAnswers,
        migrated.legacyAnswers);
  });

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
                overrides: [onboardingSurveyProvider.overrideWithValue(survey)],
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
            final button = tester.getRect(find.byType(PrimaryButton));
            expect(button.left, greaterThanOrEqualTo(0));
            expect(button.right, lessThanOrEqualTo(size.width));
            expect(button.bottom, lessThanOrEqualTo(size.height - 20));
            expect(
                tester
                    .widget<SelectionCard>(
                        find.widgetWithText(SelectionCard, q.options.last))
                    .selected,
                isTrue);
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  }
}
