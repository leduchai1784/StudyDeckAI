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
      testWidgets('all goal options and Continue fit $size dark=$dark',
          (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(ProviderScope(
          overrides: [
            onboardingSurveyProvider.overrideWithValue(SurveyService.isolated())
          ],
          child: MaterialApp(
              theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
              builder: (_, child) => MediaQuery(
                  data: MediaQueryData(
                      size: size,
                      padding: const EdgeInsets.only(top: 24, bottom: 20)),
                  child: child!),
              home: const SurveyQuestionScreen(step: SurveyStep.goal)),
        ));
        await tester.pumpAndSettle();
        final question = OnboardingQuestion.forStep(SurveyStep.goal);
        for (var index = 0; index < question.options.length; index++) {
          final rect =
              tester.getRect(find.byKey(ValueKey('survey-choice-$index')));
          expect(rect.top, greaterThanOrEqualTo(24));
          expect(rect.bottom, lessThanOrEqualTo(size.height - 20));
          expect(rect.height, greaterThanOrEqualTo(48));
          expect(
              find.text(question.options[index]).hitTestable(), findsOneWidget);
        }
        final button = tester.getRect(find.byType(PrimaryButton));
        expect(button.bottom, lessThanOrEqualTo(size.height - 20));
        expect(
            tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed,
            isNull);
        expect(tester.takeException(), isNull);
      });
    }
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
