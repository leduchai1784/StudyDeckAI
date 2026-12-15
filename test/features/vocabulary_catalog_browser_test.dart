import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/models/vocabulary_catalog.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/features/learning/widgets/vocabulary_catalog_browser.dart';
import 'package:studydeck_ai/features/learning/screens/vocabulary_topic_loader.dart';

class DevelopmentCatalog extends CloudLearningCatalog {
  final requests = <String>[];
  bool fail = false, empty = false, detailFails = false;
  int detailRequests = 0;
  int version = 1;
  Completer<Map<String, dynamic>>? detailHold;
  Completer<VocabularyCatalogPage>? hold;
  @override
  Future<VocabularyCatalogPage> vocabularyPage(VocabularyCollection c,
      {int offset = 0}) async {
    requests.add('${c.name}:$offset');
    if (c == VocabularyCollection.cefr && hold != null) return hold!.future;
    if (fail) throw const FormatException('development HTTP fixture');
    return page(c, offset, empty ? 0 : 3);
  }

  VocabularyCatalogPage page(VocabularyCollection c, int offset, int count) =>
      VocabularyCatalogPage(
          items: [
            for (var i = offset; i < count && i < offset + 2; i++)
              VocabularyTopicSummary(
                  collection: c,
                  courseId: 'course',
                  lessonId: 'lesson-$i',
                  title: '${c.name} topic $i',
                  orderIndex: i,
                  releaseDescription: 'fixture-$version')
          ],
          totalTopics: count,
          nextOffset: offset + 2 < count ? offset + 2 : null,
          releaseDescription: 'fixture-$version');
  @override
  Future<Map<String, dynamic>> vocabularyTopic(VocabularyTopicSummary s) async {
    detailRequests++;
    if (detailFails) throw const FormatException('fixture detail unavailable');
    if (detailHold != null) return detailHold!.future;
    return {
      'id': 'original-topic',
      'title': s.title,
      'catalog_preview': s.previewOnly,
      'words': [
        {'id': 417, 'title': 'fixture word', 'viword': 'fixture meaning'}
      ]
    };
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  Future<GoRouter> open(WidgetTester tester, DevelopmentCatalog catalog) async {
    final router = GoRouter(routes: [
      GoRoute(
          path: '/',
          builder: (_, __) => Scaffold(
              body: VocabularyCatalogBrowser(cefr: true, catalog: catalog))),
      GoRoute(
          path: '/ielts-topic',
          builder: (_, state) => VocabularyTopicLoader(
              summary: state.extra! as VocabularyTopicSummary,
              catalog: catalog)),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(
        MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router));
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('same mounted loader replaces A with B without showing stale A',
      (tester) async {
    final catalog = DevelopmentCatalog();
    VocabularyTopicSummary summary(String title) => VocabularyTopicSummary(
        collection: VocabularyCollection.cefr,
        courseId: 'course',
        lessonId: title,
        title: title,
        orderIndex: 0,
        releaseDescription: 'fixture');
    Future<void> show(String title) => tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        home: VocabularyTopicLoader(
            key: const ValueKey('same'),
            summary: summary(title),
            catalog: catalog)));
    await show('Topic A');
    await tester.pumpAndSettle();
    final state = tester.state(find.byType(VocabularyTopicLoader));
    expect(find.text('Topic A'), findsWidgets);
    catalog.detailHold = Completer<Map<String, dynamic>>();
    await show('Topic B');
    await tester.pump();
    expect(tester.state(find.byType(VocabularyTopicLoader)), same(state));
    expect(find.text('Topic A'), findsNothing);
    expect(find.text('Học bộ thẻ'), findsNothing);
    catalog.detailHold!.complete({
      'id': 'B',
      'title': 'Topic B',
      'words': [
        {'id': 418, 'title': 'B word'}
      ]
    });
    await tester.pumpAndSettle();
    expect(find.text('B word'), findsOneWidget);
    expect(catalog.detailRequests, 2);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'release change retries from page zero; transient retry keeps offset',
      (tester) async {
    final catalog = DevelopmentCatalog();
    await open(tester, catalog);
    catalog.version = 2;
    await tester.ensureVisible(find.text('Tải thêm chủ đề'));
    await tester.pumpAndSettle();
    if (find.text('Tải thêm chủ đề').evaluate().isNotEmpty) {
      await tester.tap(find.text('Tải thêm chủ đề'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Thử lại'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(catalog.requests.last, 'cefr:0');
    expect(find.text('Thử lại'), findsNothing);
    catalog.fail = true;
    await tester.ensureVisible(find.text('Tải thêm chủ đề'));
    await tester.pumpAndSettle();
    if (find.text('Tải thêm chủ đề').evaluate().isNotEmpty) {
      await tester.tap(find.text('Tải thêm chủ đề'));
      await tester.pumpAndSettle();
    }
    catalog.fail = false;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(catalog.requests.last, 'cefr:2');
    expect(find.text('cefr topic 2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'list pages contain no words and detail fetched only after selection',
      (tester) async {
    final catalog = DevelopmentCatalog();
    final router = await open(tester, catalog);
    expect(catalog.detailRequests, 0);
    expect(find.text('cefr topic 0'), findsOneWidget);
    await tester.tap(find.text('cefr topic 0'));
    await tester.pumpAndSettle();
    expect(catalog.detailRequests, 1);
    expect(find.text('fixture word'), findsOneWidget);
    expect(find.text('Học bộ thẻ'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('cefr topic 0'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('empty and failure retry never invent content', (tester) async {
    final catalog = DevelopmentCatalog()..fail = true;
    await open(tester, catalog);
    expect(find.text('Thử lại'), findsOneWidget);
    expect(catalog.detailRequests, 0);
    catalog.fail = false;
    catalog.empty = true;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có chủ đề trong bộ này'), findsOneWidget);
    expect(find.text('0 chủ đề'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('switching collection discards late original-list response',
      (tester) async {
    final catalog = DevelopmentCatalog()
      ..hold = Completer<VocabularyCatalogPage>();
    final router = GoRouter(routes: [
      GoRoute(
          path: '/',
          builder: (_, __) => Scaffold(
              body: VocabularyCatalogBrowser(cefr: true, catalog: catalog)))
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(
        MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.text('CEFR mở rộng · Chờ duyệt'));
    await tester.pumpAndSettle();
    catalog.hold!.complete(catalog.page(VocabularyCollection.cefr, 0, 3));
    await tester.pumpAndSettle();
    expect(find.text('expandedCefr topic 0'), findsOneWidget);
    expect(find.text('cefr topic 0'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('pending detail remains preview-only and detail errors can retry',
      (tester) async {
    final catalog = DevelopmentCatalog()..detailFails = true;
    await open(tester, catalog);
    await tester.tap(find.text('CEFR mở rộng · Chờ duyệt'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('expandedCefr topic 0'));
    await tester.pumpAndSettle();
    expect(find.text('Thử lại'), findsOneWidget);
    catalog.detailFails = false;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('fixture word'), findsOneWidget);
    expect(find.text('Học bộ thẻ'), findsNothing);
    expect(find.textContaining('Chế độ học sẽ mở'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
