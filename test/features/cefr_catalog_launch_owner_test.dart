import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/flashcard/screens/flashcard_review_screen.dart';
import 'package:studydeck_ai/features/learning/screens/vocabulary_topic_loader.dart';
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

  for (final (width, dark, returnToA) in [
    (320.0, false, false),
    (320.0, true, false),
    (390.0, false, false),
    (390.0, true, false),
    (390.0, true, true),
  ]) {
    testWidgets(
        'CEFR launch owner before loader mount $width dark=$dark returnToA=$returnToA',
        (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router =
          GoRouter(initialLocation: '/learning/vocabulary', routes: userRoutes);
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
      final entry = find.widgetWithText(InkWell, 'C1');
      await tester.scrollUntilVisible(entry, 200,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(entry.hitTestable(), findsOneWidget);
      final a = FlashcardProgressService();
      expect(await tester.runAsync(() => a.getDeckProgress('C1')), isNull);
      await tester.tap(entry);
      // No loader or flashcard has mounted after the first tap yet.
      expect(find.byType(FlashcardReviewScreen), findsNothing);
      expect(find.byType(VocabularyTopicLoader), findsNothing);
      UserScope.instance.selectForTesting('cefr-catalog-entry-other-owner');
      final b = FlashcardProgressService();
      expect(await tester.runAsync(() => b.getDeckProgress('C1')), isNull);
      if (returnToA) {
        UserScope.instance.selectForTesting('cefr-catalog-entry-fixture');
      }
      final current = FlashcardProgressService();
      await settle(tester);
      final progress =
          await tester.runAsync(() => current.getDeckProgress('C1'));
      expect(progress, isNull,
          reason:
              'A stale tap must not create a new generation checkpoint. Current route: '
              '${router.routerDelegate.currentConfiguration.last.matchedLocation}');
      expect(find.byType(FlashcardReviewScreen), findsNothing);
      expect(
          find.textContaining('Phiên đăng nhập đã thay đổi'), findsOneWidget);
      expect(find.text('Thử lại'), findsNothing);
      await tester.tap(find.byTooltip('Quay lại'));
      await settle(tester);
      expect(router.routerDelegate.currentConfiguration.last.matchedLocation,
          '/learning/vocabulary');
      expect(find.text('Từ vựng · CEFR'), findsOneWidget);
      await tester.scrollUntilVisible(entry, 150,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(entry.hitTestable());
      await settle(tester);
      expect(find.byType(FlashcardReviewScreen), findsOneWidget);
      expect(await tester.runAsync(() => current.getDeckProgress('C1')),
          isNotNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
