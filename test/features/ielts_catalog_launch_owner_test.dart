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

  for (final (width, dark, returnToA) in [
    (320.0, false, false),
    (320.0, true, false),
    (390.0, false, false),
    (390.0, true, false),
    (390.0, true, true),
  ]) {
    testWidgets(
        'IELTS launch owner before loader mount $width dark=$dark returnToA=$returnToA',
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
          child: child!,
        ),
      ));
      await settle(t);
      final cards = find.byType(IeltsVocabularyTopicCard);
      final title =
          t.widget<IeltsVocabularyTopicCard>(cards.first).summary.title;
      final entry = find.widgetWithText(InkWell, title);
      await t.ensureVisible(entry);
      await t.pumpAndSettle();
      await t.tap(entry);
      expect(find.byType(VocabularyTopicLoader), findsNothing);
      expect(find.byType(IeltsTopicScreen), findsNothing);
      UserScope.instance.selectForTesting('ielts-catalog-entry-other-owner');
      if (returnToA) {
        UserScope.instance.selectForTesting('ielts-catalog-entry-fixture');
      }
      await settle(t);
      expect(find.byType(IeltsTopicScreen), findsNothing,
          reason:
              'Old A catalog tap cannot open a B topic: ${router.routerDelegate.currentConfiguration.last.matchedLocation}');
      expect(
          find.textContaining('Phiên đăng nhập đã thay đổi'), findsOneWidget);
      expect(find.text('Thử lại'), findsNothing);
      await t.tap(find.byTooltip('Quay lại'));
      await settle(t);
      expect(router.routerDelegate.currentConfiguration.last.matchedLocation,
          '/learning/ielts');
      await t.ensureVisible(entry);
      await t.tap(entry);
      await settle(t);
      expect(find.byType(IeltsTopicScreen), findsNothing);
      expect(find.byType(VocabularyTopicLoader), findsOneWidget);
      expect(find.text('Chủ đề chưa mở luyện tập.'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('IELTS guest can deliberately open public topic', (t) async {
    UserScope.instance.selectForTesting(null);
    t.view.physicalSize = const Size(320, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final router =
        GoRouter(initialLocation: '/learning/ielts', routes: userRoutes);
    addTearDown(router.dispose);
    await t.pumpWidget(MaterialApp.router(
      theme: AppTheme.darkTheme,
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.5)),
        child: child!,
      ),
    ));
    await settle(t);
    final cards = find.byType(IeltsVocabularyTopicCard);
    final title = t.widget<IeltsVocabularyTopicCard>(cards.first).summary.title;
    final entry = find.widgetWithText(InkWell, title);
    await t.ensureVisible(entry);
    await t.tap(entry);
    await settle(t);
    expect(find.byType(IeltsTopicScreen), findsNothing);
      expect(find.byType(VocabularyTopicLoader), findsOneWidget);
      expect(find.text('Chủ đề chưa mở luyện tập.'), findsOneWidget);
    expect(find.textContaining('Phiên đăng nhập đã thay đổi'), findsNothing);
    await t.tap(find.byTooltip('Quay lại'));
    await settle(t);
    expect(router.routerDelegate.currentConfiguration.last.matchedLocation,
        '/learning/ielts');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });
}
