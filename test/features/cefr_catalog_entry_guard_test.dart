import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/flashcard/screens/flashcard_review_screen.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/survey_service.dart';

import 'catalog_fixture.dart';

void main() {
  useCatalogFixture();
  setUpAll(() async {
    await SurveyService().loadSurveyData();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPreferences.getInstance();
    UserScope.instance.selectForTesting('cefr-catalog-entry-fixture');
    CloudLearningCatalog.instance.clearCache();
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 80; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 50));
      if (i > 10 &&
          !tester.binding.hasScheduledFrame &&
          find.byType(CircularProgressIndicator).evaluate().isEmpty) {
        break;
      }
    }
    await tester.pumpAndSettle(const Duration(milliseconds: 50),
        EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      for (final competing in [false, true]) {
        testWidgets(
            'CEFR catalog opens one deck and one Back $width dark=$dark competing=$competing',
            (tester) async {
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final router = GoRouter(
              initialLocation: '/learning/vocabulary', routes: userRoutes);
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
          final first = find.widgetWithText(InkWell, 'C1');
          final second = find.widgetWithText(InkWell, 'C2');
          // C1/C2 have the existing base catalog in this bundled fixture.
          await tester.scrollUntilVisible(first, 200,
              scrollable: find.byType(Scrollable).first);
          await tester.pumpAndSettle();
          expect(first.hitTestable(), findsOneWidget);
          if (competing) {
            await tester.ensureVisible(second);
            await tester.pumpAndSettle();
            expect(first.hitTestable(), findsOneWidget);
            expect(second.hitTestable(), findsOneWidget);
          }
          final service = FlashcardProgressService();
          expect(await tester.runAsync(() => service.getDeckProgress('C2')),
              isNull);
          final firstPoint = tester.getCenter(first);
          final secondPoint = competing ? tester.getCenter(second) : firstPoint;
          await tester.tapAt(firstPoint);
          await tester.tapAt(secondPoint);
          await settle(tester);
          final screen = tester.widget<FlashcardReviewScreen>(
              find.byType(FlashcardReviewScreen));
          expect(screen.level, 'C1');
          expect(screen.cefrPractice, true);
          expect(await tester.runAsync(() => service.getDeckProgress('C2')),
              isNull);
          await tester.tap(find.byTooltip('Quay lại'));
          await settle(tester);
          expect(
              router.routerDelegate.currentConfiguration.last.matchedLocation,
              '/learning/vocabulary');
          expect(find.byType(FlashcardReviewScreen), findsNothing);
          expect(find.text('Từ vựng · CEFR'), findsOneWidget);
          await tester.scrollUntilVisible(first, 150,
              scrollable: find.byType(Scrollable).first);
          await tester.pumpAndSettle();
          await tester.tap(first.hitTestable());
          await settle(tester);
          expect(
              tester
                  .widget<FlashcardReviewScreen>(
                      find.byType(FlashcardReviewScreen))
                  .level,
              'C1');
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        });
      }
    }
  }
}
