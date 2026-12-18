import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/onboarding/application/onboarding_controller.dart';
import 'package:studydeck_ai/features/onboarding/domain/onboarding_questions.dart';
import 'package:studydeck_ai/features/onboarding/screens/survey_question_screen.dart';
import 'package:studydeck_ai/services/survey_service.dart';
import 'package:studydeck_ai/shared/widgets/foundation_buttons.dart';
import 'package:studydeck_ai/shared/widgets/survey_action_footer.dart';
import 'package:studydeck_ai/shared/widgets/onboarding_progress_bar.dart';

void main() {
  setUpAll(() async {
    final font = FontLoader('BeVietnamPro');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      font.addFont(rootBundle
          .load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
    }
    await font.load();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));
  for (final size in [
    const Size(360, 800),
    const Size(390, 844),
    const Size(412, 915)
  ]) {
    for (final dark in [false, true]) {
      for (final step in SurveyStep.values) {
        testWidgets(
            'all $step options reachable and CTA aligned $size dark=$dark',
            (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(ProviderScope(
            overrides: [
              onboardingSurveyProvider
                  .overrideWithValue(SurveyService.isolated())
            ],
            child: MaterialApp(
                theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
                builder: (_, child) => MediaQuery(
                    data: MediaQueryData(
                        size: size,
                        padding: const EdgeInsets.only(top: 24, bottom: 20)),
                    child: child!),
                home: SurveyQuestionScreen(key: ValueKey(step), step: step)),
          ));
          await tester.pumpAndSettle();
          final question = OnboardingQuestion.forStep(step);
          final rects = <Rect>[];
          for (var index = 0; index < question.options.length; index++) {
            final rect =
                tester.getRect(find.byKey(ValueKey('survey-choice-$index')));
            rects.add(rect);
            expect(rect.top, greaterThanOrEqualTo(24));
            expect(rect.height, greaterThanOrEqualTo(48));
          }
          for (final rect in rects.skip(1)) {
            expect(rect.height, closeTo(rects.first.height, .01));
          }
          if (step == SurveyStep.priority) {
            for (var index = 0; index < 6; index += 2) {
              expect(rects[index].top, closeTo(rects[index + 1].top, .01));
              expect(rects[index].right, lessThan(rects[index + 1].left));
            }
            expect(rects.last.width, greaterThan(rects.first.width * 2));
          }
          final button = tester.getRect(find.byType(PrimaryButton));
          expect(button.left, closeTo(rects.first.left, .01));
          expect(button.right, closeTo(rects.last.right, .01));
          for (var index = 0; index < question.options.length; index++) {
            final choice = find.byKey(ValueKey('survey-choice-$index'));
            await tester.ensureVisible(choice);
            expect(choice.hitTestable(), findsOneWidget);
            expect(tester.getRect(find.byType(PrimaryButton)), button);
          }
          expect(
              tester
                  .getRect(find.byKey(
                      ValueKey('survey-choice-${question.options.length - 1}')))
                  .bottom,
              lessThanOrEqualTo(button.top - 12));
          expect(
              tester
                  .widget<PrimaryButton>(find.byType(PrimaryButton))
                  .onPressed,
              isNull);
          await tester.pumpWidget(MaterialApp(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            builder: (_, child) => MediaQuery(
                data: MediaQueryData(
                    size: size,
                    padding: const EdgeInsets.only(top: 24, bottom: 20)),
                child: child!),
            home: Scaffold(
              bottomNavigationBar: SurveyActionFooter(
                label: 'Hoàn thành khảo sát',
                onPressed: () {},
                onSkipQuestion: () {},
              ),
            ),
          ));
          await tester.pumpAndSettle();
          expect(tester.getRect(find.byType(PrimaryButton)), button);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
  for (final width in [280.0, 320.0]) {
    testWidgets('priority remains readable and scrollable at $width / 2x text',
        (tester) async {
      final size = Size(width, 568);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          onboardingSurveyProvider.overrideWithValue(SurveyService.isolated())
        ],
        child: MaterialApp(
            theme: AppTheme.lightTheme,
            builder: (_, child) => MediaQuery(
                data: MediaQueryData(
                    size: size, textScaler: const TextScaler.linear(2)),
                child: child!),
            home: const SurveyQuestionScreen(step: SurveyStep.priority)),
      ));
      await tester.pumpAndSettle();
      final fixedButton = tester.getRect(find.byType(PrimaryButton));
      final rects = [
        for (var index = 0; index < 7; index++)
          tester.getRect(find.byKey(ValueKey('survey-choice-$index')))
      ];
      for (var index = 1; index < rects.length; index++) {
        expect(rects[index].top, greaterThan(rects[index - 1].bottom));
        expect(rects[index].height, closeTo(rects.first.height, .01));
      }
      for (var index = 0; index < 7; index++) {
        final choice = find.byKey(ValueKey('survey-choice-$index'));
        await tester.ensureVisible(choice);
        expect(choice.hitTestable(), findsOneWidget);
        expect(tester.getRect(find.byType(PrimaryButton)), fixedButton);
      }
      await tester.ensureVisible(find.byType(PrimaryButton));
      expect(find.byType(PrimaryButton).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('Back moves visual progress while retaining completion count',
      (tester) async {
    for (final current in [4, 3, 2, 1]) {
      await tester.pumpWidget(MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
              body: OnboardingProgressBar(
                  currentStep: current,
                  totalSteps: 4,
                  completedSteps: const {1, 2, 3, 4}))));
      await tester.pumpAndSettle();
      for (var step = 1; step <= 4; step++) {
        final segment = tester.widget<AnimatedContainer>(
            find.byKey(ValueKey('survey-progress-step-$step')));
        final colors =
            AppColors.of(tester.element(find.byType(OnboardingProgressBar)));
        expect((segment.decoration! as BoxDecoration).color,
            step <= current ? colors.primary : colors.primaryContainer);
      }
      expect(
          tester
              .widget<OnboardingProgressBar>(find.byType(OnboardingProgressBar))
              .completedSteps,
          {1, 2, 3, 4});
    }
  });
}
