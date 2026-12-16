import 'catalog_fixture.dart';
import 'package:studydeck_ai/models/vocabulary_catalog.dart';
import 'package:studydeck_ai/features/learning/screens/vocabulary_topic_loader.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:studydeck_ai/features/learning/screens/learning_roadmap_screen.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';

void main() {
  useCatalogFixture();
  testWidgets(
      'CEFR combines source catalogs into A1-C2 without source controls',
      (tester) async {
    await tester
        .runAsync(() => CloudLearningCatalog.instance.expandedCefrPreview());
    final router = GoRouter(routes: [
      GoRoute(
          path: '/',
          builder: (context, state) =>
              const LearningRoadmapScreen(initialTab: 'cefr')),
      GoRoute(
          path: '/ielts-topic',
          builder: (context, state) => VocabularyTopicLoader(
              summary: state.extra! as VocabularyTopicSummary)),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    // Expanded CEFR is now the default. Wait for its initial SDK decode rather
    // than tapping the already-selected chip (which intentionally does nothing).
    for (var attempt = 0; attempt < 40; attempt++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 100));
      if (find.text('CEFR A1').evaluate().isNotEmpty) break;
    }
    for (final level in ['A1', 'A2', 'B1', 'B2', 'C1', 'C2']) {
      await tester.scrollUntilVisible(find.text('CEFR $level'), 220,
          maxScrolls: 10);
      expect(find.text('CEFR $level'), findsOneWidget,
          reason: find
              .byType(Text)
              .evaluate()
              .map((e) => (e.widget as Text).data)
              .join(' | '));
    }
    expect(find.text('Từ vựng C1'), findsNothing);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.textContaining('duyệt'), findsNothing);
    await tester.scrollUntilVisible(find.text('CEFR A1'), -300, maxScrolls: 10);
    await tester.pumpAndSettle();
    // Start the selected-detail request in the real event loop: SDK decoding
    // of the bundled payload uses an isolate, outside the widget fake clock.
    await tester.runAsync(() async {
      await tester.tap(find.text('CEFR A1'));
      await tester.pump();
    });
    for (var attempt = 0; attempt < 40; attempt++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 100));
      if (find.byType(ExpansionTile).evaluate().isNotEmpty ||
          find.text('Thử lại').evaluate().isNotEmpty) {
        break;
      }
    }
    await tester.pumpAndSettle();
    expect(find.textContaining('duyệt'), findsNothing);
    expect(find.text('Học bộ thẻ'), findsNothing);
    expect(find.byType(ExpansionTile), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
