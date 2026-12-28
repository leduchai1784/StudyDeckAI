import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/learning/screens/ielts_topic_screen.dart';
import 'package:studydeck_ai/features/learning/screens/vocabulary_topic_loader.dart';
import 'package:studydeck_ai/features/learning/widgets/ielts_vocabulary_topic_card.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'catalog_fixture.dart';

void main() {
  useCatalogFixture();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPreferences.getInstance();
    UserScope.instance.selectForTesting('ielts-catalog-entry-fixture');
    CloudLearningCatalog.instance.clearCache();
  });
  tearDown(() => UserScope.instance.selectForTesting(null));
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 80; i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)));
      await t.pump(const Duration(milliseconds: 50));
      if (i > 10 &&
          !t.binding.hasScheduledFrame &&
          find.byType(CircularProgressIndicator).evaluate().isEmpty) {
        break;
      }
    }
    await t.pumpAndSettle(const Duration(milliseconds: 50),
        EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      for (final competing in [false, true]) {
        testWidgets(
            'IELTS topic entry first route and one Back $width dark=$dark competing=$competing',
            (t) async {
          t.view.physicalSize = Size(width, 844);
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.reset);
          final router =
              GoRouter(initialLocation: '/learning/ielts', routes: userRoutes);
          addTearDown(router.dispose);
          await t.pumpWidget(MaterialApp.router(
              theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
              routerConfig: router,
              builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: const TextScaler.linear(1.5)),
                  child: child!)));
          await settle(t);
          final cards = find.byType(IeltsVocabularyTopicCard);
          expect(cards, findsAtLeastNWidgets(2));
          final firstTitle =
              t.widget<IeltsVocabularyTopicCard>(cards.at(0)).summary.title;
          final secondTitle =
              t.widget<IeltsVocabularyTopicCard>(cards.at(1)).summary.title;
          final first = find.widgetWithText(InkWell, firstTitle),
              second = find.widgetWithText(InkWell, secondTitle);
          await t.ensureVisible(first);
          await t.pumpAndSettle();
          expect(first.hitTestable(), findsOneWidget);
          if (competing) {
            for (var i = 0;
                i < 12 && second.hitTestable().evaluate().isEmpty;
                i++) {
              await t.drag(find.byType(Scrollable).first, const Offset(0, -35));
              await t.pumpAndSettle();
            }
            expect(first.hitTestable(), findsOneWidget);
            expect(second.hitTestable(), findsOneWidget);
          }
          final point = t.getCenter(first),
              other = competing ? t.getCenter(second) : point;
          await t.tapAt(point);
          await t.tapAt(other);
          await settle(t);
          final detail = t.widget<VocabularyTopicLoader>(find.byType(VocabularyTopicLoader));
          expect(detail.summary.title, firstTitle);
          expect(find.byType(IeltsTopicScreen), findsNothing);
          expect(find.text('Chủ đề chưa mở luyện tập.'), findsOneWidget);
          await t.tap(find.byTooltip('Quay lại'));
          await settle(t);
          expect(
              router.routerDelegate.currentConfiguration.last.matchedLocation,
              '/learning/ielts');
          expect(find.byType(IeltsTopicScreen), findsNothing);
          expect(first, findsOneWidget);
          // A deliberate different-topic choice after one Back is allowed.
          await t.ensureVisible(second);
          await t.pumpAndSettle();
          await t.tap(second);
          await settle(t);
          expect(
              t
                  .widget<VocabularyTopicLoader>(find.byType(VocabularyTopicLoader))
                  .summary.title,
              secondTitle);
          await t.tap(find.byTooltip('Quay lại'));
          await settle(t);
          expect(
              router.routerDelegate.currentConfiguration.last.matchedLocation,
              '/learning/ielts');
          expect(t.takeException(), isNull);
          await t.pumpWidget(const SizedBox.shrink());
        });
      }
    }
  }
}
