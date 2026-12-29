import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/learning/widgets/learning_overview.dart';
import 'package:studydeck_ai/features/skills/reading/screens/cloud_reading_screen.dart';
import 'package:studydeck_ai/services/survey_service.dart';

import 'catalog_fixture.dart';

void main() {
  useCatalogFixture();
  setUpAll(() async {
    await SurveyService().loadSurveyData();
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPreferences.getInstance();
    UserScope.instance.selectForTesting('learning-entry-fixture');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)));
      await tester.pump(const Duration(milliseconds: 50));
      if (i > 8 && !tester.binding.hasScheduledFrame) break;
    }
    await tester.pumpAndSettle(const Duration(milliseconds: 50),
        EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      for (final competing in [false, true]) {
        testWidgets(
            'Learning one route then one Back at $width dark=$dark competing=$competing',
            (tester) async {
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final router =
              GoRouter(initialLocation: '/learning', routes: userRoutes);
          addTearDown(router.dispose);
          await tester.pumpWidget(MaterialApp.router(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
          ));
          await settle(tester);
          final overview = find.byType(LearningOverview);
          final search =
              find.descendant(of: overview, matching: find.byType(TextField));
          if (!competing) {
            await tester.enterText(search, 'reading');
            await settle(tester);
            expect(tester.testTextInput.isVisible, isTrue);
          }
          final focus = tester.widget<EditableText>(find.descendant(
              of: overview, matching: find.byType(EditableText))).focusNode;
          final reading = find.widgetWithText(InkWell, 'Reading');
          final listening = find.widgetWithText(InkWell, 'Listening');
          await tester.ensureVisible(reading);
          await settle(tester);
          final first = tester.getCenter(reading);
          final second = competing ? tester.getCenter(listening) : first;
          // Both physical touches arrive before the first route paints.
          await tester.tapAt(first);
          await tester.tapAt(second);
          await settle(tester);
          expect(
              router.routerDelegate.currentConfiguration.last.matchedLocation,
              '/reading');
          expect(find.byType(CloudReadingScreen), findsOneWidget);
          expect(focus.canRequestFocus, isFalse);
          expect(focus.hasFocus, isFalse);
          expect(tester.testTextInput.isVisible, isFalse);
          final back = find.byTooltip('Quay lại');
          expect(back, findsOneWidget);
          await tester.tap(back);
          await settle(tester);
          expect(
              router.routerDelegate.currentConfiguration.last.matchedLocation,
              '/learning');
          expect(overview, findsOneWidget);
          expect(tester.widget<TextField>(search).controller!.text,
              competing ? '' : 'reading');
          expect(focus.canRequestFocus, isTrue);
          expect(focus.hasFocus, isFalse);
          expect(tester.testTextInput.isVisible, isFalse);
          if (!competing) {
            expect(listening, findsNothing);
            // A deliberate tap should still reopen the keyboard.
            await tester.tap(search);
            await settle(tester);
            expect(focus.hasFocus, isTrue);
            expect(tester.testTextInput.isVisible, isTrue);
          }
          // The guard must release after return; re-entry is not blocked.
          await tester.ensureVisible(reading);
          await tester.tap(reading);
          await settle(tester);
          expect(find.byType(CloudReadingScreen), findsOneWidget);
          await tester.tap(find.byTooltip('Quay lại'));
          await settle(tester);
          expect(overview, findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        });
      }
    }
  }
  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets(
          'IELTS go and Learning tab reset stay usable at $width dark=$dark',
          (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final router =
            GoRouter(initialLocation: '/learning', routes: userRoutes);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
        ));
        await settle(tester);
        final ielts = find.widgetWithText(InkWell, 'IELTS');
        final vocabulary = find.widgetWithText(InkWell, 'Từ vựng');
        await tester.ensureVisible(ielts);
        await settle(tester);
        expect(ielts.hitTestable(), findsOneWidget);
        expect(vocabulary.hitTestable(), findsOneWidget);
        final staleVocabularyTap = tester.widget<InkWell>(vocabulary).onTap!;
        await tester.tapAt(tester.getCenter(ielts));
        await tester.tapAt(tester.getCenter(vocabulary));
        await settle(tester);
        expect(router.routerDelegate.currentConfiguration.last.matchedLocation,
            '/learning/ielts');
        expect(find.text('Từ vựng · IELTS'), findsOneWidget);
        // Even after the transition frame, a callback from the old overview
        // must not navigate away from the already-open catalog.
        staleVocabularyTap();
        await settle(tester);
        expect(router.routerDelegate.currentConfiguration.last.matchedLocation,
            '/learning/ielts');
        await tester.tap(find.byTooltip('Quay lại'));
        await settle(tester);
        expect(find.byType(LearningOverview), findsOneWidget);
        await tester.ensureVisible(vocabulary);
        await tester.tap(vocabulary);
        await settle(tester);
        expect(router.routerDelegate.currentConfiguration.last.matchedLocation,
            '/learning/vocabulary');
        // A same-tab reset replaces this pushed child, instead of popping it.
        router.go('/learning');
        await settle(tester);
        expect(find.byType(LearningOverview), findsOneWidget);
        await tester.ensureVisible(ielts);
        await tester.tap(ielts);
        await settle(tester);
        expect(router.routerDelegate.currentConfiguration.last.matchedLocation,
            '/learning/ielts');
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
}
