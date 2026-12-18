import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/app/routes/app_router.dart';
import 'package:studydeck_ai/services/survey_service.dart';
import 'package:studydeck_ai/features/onboarding/application/onboarding_controller.dart';
import 'package:studydeck_ai/features/onboarding/screens/survey_question_screen.dart';
import 'package:studydeck_ai/features/placement_test/screens/survey_summary_screen.dart';
import 'package:studydeck_ai/shared/widgets/survey_step_layout.dart';
import '../helpers/survey_ui_setup.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  Future<SurveyUiSetup> open(WidgetTester tester,
      {Size size = const Size(390, 844),
      double scale = 1,
      double keyboard = 0}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final survey = SurveyService.isolated();
    final setup = SurveyUiSetup(survey);
    final router = GoRouter(
        initialLocation: SurveyStep.goal.path,
        refreshListenable: setup,
        redirect: (_, state) => AppRouter.redirectFor(
            setup, state.matchedLocation,
            editing: state.uri.queryParameters['edit'] == 'true'),
        routes: [
          for (final step in SurveyStep.values)
            GoRoute(
                path: step.path,
                builder: (_, __) => SurveyQuestionScreen(step: step)),
          GoRoute(
              path: SurveyStep.resultPath,
              builder: (_, __) => SurveySummaryScreen(setup: setup)),
          GoRoute(
              path: '/',
              builder: (_, __) => const Scaffold(body: Text('Fixture Home'))),
        ]);
    addTearDown(router.dispose);
    addTearDown(setup.dispose);
    await tester.pumpWidget(ProviderScope(
        overrides: [
          onboardingSurveyProvider.overrideWithValue(survey),
          onboardingSetupProvider.overrideWithValue(setup),
        ],
        child: MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: router,
            builder: (_, child) => MediaQuery(
                data: MediaQueryData(
                    size: size,
                    textScaler: TextScaler.linear(scale),
                    viewInsets: EdgeInsets.only(bottom: keyboard)),
                child: child!))));
    await tester.pumpAndSettle();
    return setup;
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, int index) async {
    final target = find.byKey(ValueKey('survey-choice-$index'));
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets(
      'selection is not saved until Continue; Back updates progress and retains choices',
      (tester) async {
    final setup = await open(tester);
    await choose(tester, 0);
    expect(setup.saves, 0);
    await tap(tester, 'Tiếp tục');
    await choose(tester, 1);
    await tester.ensureVisible(find.byTooltip('Quay lại'));
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    expect(find.text('Bước 1/4'), findsOneWidget);
    expect(
        tester
            .widget<SurveyStepLayout>(find.byType(SurveyStepLayout))
            .selectedIndex,
        0);
    await tap(tester, 'Tiếp tục');
    expect(find.text('Bước 2/4'), findsOneWidget);
    expect(
        tester
            .widget<SurveyStepLayout>(find.byType(SurveyStepLayout))
            .selectedIndex,
        1);
  });

  testWidgets(
      'partial answers show only answered rows, can edit, and save once',
      (tester) async {
    final setup = await open(tester);
    await choose(tester, 0);
    await tap(tester, 'Tiếp tục');
    await tap(tester, 'Bỏ qua câu hỏi');
    await tap(tester, 'Bỏ qua câu hỏi');
    await choose(tester, 4);
    await tap(tester, 'Tiếp tục');
    expect(find.text('Xem lại câu trả lời'), findsOneWidget);
    expect(setup.saves, 0);
    expect(setup.submissions, 0);
    expect(find.byIcon(Icons.logout), findsNothing);
    expect(find.text('Mục tiêu học tập'), findsOneWidget);
    expect(find.text('Ưu tiên luyện tập'), findsOneWidget);
    expect(find.text('Trình độ tự đánh giá'), findsNothing);
    expect(find.text('Thời gian học mỗi ngày'), findsNothing);
    await tap(tester, 'Mục tiêu học tập');
    await choose(tester, 2);
    await tap(tester, 'Tiếp tục');
    expect(find.text('Du lịch & Định cư nước ngoài'), findsOneWidget);
    await tap(tester, 'Hoàn tất khảo sát');
    expect(find.text('Fixture Home'), findsOneWidget);
    expect(setup.submissions, 1);
    expect(setup.saves, 0);
  });

  testWidgets(
      'skipping each question through the end goes Home with no empty summary',
      (tester) async {
    final setup = await open(tester);
    for (var step = 1; step <= 4; step++) {
      expect(find.text('Bước $step/4'), findsOneWidget);
      await tap(tester, 'Bỏ qua câu hỏi');
    }
    expect(find.text('Fixture Home'), findsOneWidget);
    expect(find.text('Xem lại câu trả lời'), findsNothing);
    expect(setup.survey.draft!.responses, isEmpty);
    expect(setup.survey.draft!.skippedSteps.length, 4);
  });

  for (var step = 0; step < 4; step++) {
    testWidgets('skip whole survey at step ${step + 1} goes Home',
        (tester) async {
      final setup = await open(tester);
      for (var previous = 0; previous < step; previous++) {
        await choose(tester, 0);
        await tap(tester, 'Tiếp tục');
      }
      await tap(tester, 'Bỏ qua khảo sát');
      expect(find.text('Fixture Home'), findsOneWidget);
      expect(setup.submissions, 1);
      expect(setup.survey.draft!.responses, isEmpty);
    });
  }

  testWidgets('Continue stays local and does not require a server draft save',
      (tester) async {
    final setup = await open(tester);
    setup.failNextSave = true;
    await choose(tester, 0);
    await tap(tester, 'Tiếp tục');
    expect(find.text('Bước 2/4'), findsOneWidget);
    expect(setup.saves, 0);
    expect(find.byTooltip('Đăng xuất'), findsNothing);
    expect(setup.submissions, 0);
    expect(setup.survey.draft!.validAnswer(SurveyStep.goal), isTrue);
  });

  for (final size in [const Size(320, 568), const Size(390, 844)]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
          'survey CTA and skip stay reachable $size scale=$scale keyboard',
          (tester) async {
        await open(tester, size: size, scale: scale, keyboard: 180);
        for (var step = 1; step <= 4; step++) {
          await tester.ensureVisible(find.text('Bỏ qua câu hỏi'));
          final rect = tester.getRect(find.text('Bỏ qua câu hỏi'));
          expect(rect.bottom, lessThanOrEqualTo(size.height - 180));
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(size.width));
          expect(tester.takeException(), isNull);
          await tap(tester, 'Bỏ qua câu hỏi');
        }
        expect(find.text('Fixture Home'), findsOneWidget);
      });
    }
  }
}
