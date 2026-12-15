import 'catalog_fixture.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:studydeck_ai/features/learning/screens/learning_roadmap_screen.dart';
import 'package:studydeck_ai/features/learning/screens/ielts_topic_screen.dart';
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
          builder: (context, state) =>
              IeltsTopicScreen(topic: state.extra! as Map<String, dynamic>)),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    for (final level in ['A1', 'A2', 'B1', 'B2']) {
      expect(find.text('CEFR-J $level'), findsOneWidget);
    }
    expect(find.text('Từ vựng C1'), findsNothing);
    await tester.tap(find.text('CEFR-J A1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Chờ duyệt nội dung'), findsOneWidget);
    expect(find.text('Học bộ thẻ'), findsNothing);
    expect(find.byType(ExpansionTile), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
