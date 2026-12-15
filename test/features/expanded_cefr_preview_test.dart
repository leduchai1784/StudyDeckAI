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
  testWidgets('CEFR section opens new A1-B2 preview without old study data',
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
    await tester.pumpAndSettle();
    await tester.tap(find.text('CEFR mở rộng · Chờ duyệt'));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)));
    await tester.pumpAndSettle();
    for (final level in ['A1', 'A2', 'B1', 'B2']) {
      expect(find.text('CEFR-J $level'), findsOneWidget);
    }
    expect(find.text('Từ vựng C1'), findsNothing);
    // Start the selected-detail request in the real event loop: SDK decoding
    // of the bundled payload uses an isolate, outside the widget fake clock.
    await tester.runAsync(() async {
      await tester.tap(find.text('CEFR-J A1'));
      await tester.pump();
    });
    for (var attempt = 0; attempt < 40; attempt++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 100));
      if (find.textContaining('Chờ duyệt nội dung').evaluate().isNotEmpty ||
          find.text('Thử lại').evaluate().isNotEmpty) {
        break;
      }
    }
    await tester.pumpAndSettle();
    expect(find.textContaining('Chờ duyệt nội dung'), findsOneWidget);
    expect(find.text('Học bộ thẻ'), findsNothing);
    expect(find.byType(ExpansionTile), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
