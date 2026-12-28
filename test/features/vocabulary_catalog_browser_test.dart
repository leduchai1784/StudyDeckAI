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
  Future<VocabularyCatalogPage> combinedCefrPage({int offset = 0}) async {
    requests.add('cefr:$offset');
    if (hold != null) return hold!.future;
    if (fail) throw const FormatException('development HTTP fixture');
    return page(VocabularyCollection.cefr, offset, empty ? 0 : 3);
  }

  bool pendingDetail = false;
  @override
  Future<VocabularyCatalogPage> vocabularyPage(VocabularyCollection c,
      {int offset = 0}) async {
    requests.add('${c.name}:$offset');
    if (c == VocabularyCollection.expandedCefr && hold != null) {
      return hold!.future;
    }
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
      'catalog_preview': s.previewOnly || pendingDetail,
      'words': [
        {
          'id': 417,
          'title': 'fixture word',
          'viword': 'fixture meaning',
          'description': 'A complete local fixture.',
          'part_of_speech': 'n.',
          'transcription': '/fixture/',
          'example': 'This is a fixture.',
          if (!s.collection.isCefr) 'source_id': 'word_atlas_cc_by_4',
        }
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

  for (final cefr in [true, false]) {
    testWidgets('expanded data opens by default for cefr=$cefr',
        (tester) async {
      final catalog = DevelopmentCatalog();
      final expected =
          cefr ? VocabularyCollection.cefr : VocabularyCollection.expandedTopic;
      final router = GoRouter(routes: [
        GoRoute(
            path: '/',
            builder: (_, __) => Scaffold(
                body: VocabularyCatalogBrowser(cefr: cefr, catalog: catalog))),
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
      expect(catalog.requests.first, '${expected.name}:0');
      expect(find.text('${expected.name} topic 0'), findsOneWidget);
      expect(find.text('Chờ duyệt nội dung · Chỉ xem trước'), findsNothing);
      expect(find.byType(ChoiceChip), findsNothing);
      if (!cefr) {
        expect(find.text('Khám phá chủ đề'), findsOneWidget);
        expect(find.byType(ChoiceChip), findsNothing);
        expect(find.textContaining('duyệt'), findsNothing);
        expect(find.text('IELTS hiện có'), findsNothing);
        expect(find.text('Xem trước · Chờ duyệt'), findsNothing);
      }
      expect(catalog.detailRequests, 0);
      await tester.tap(find.text('${expected.name} topic 0'));
      await tester.pumpAndSettle();
      expect(find.textContaining('fixture word'), cefr ? findsOneWidget : findsNothing);
      if (!cefr) {
        expect(find.text('Chủ đề chưa mở luyện tập.'), findsOneWidget);
        expect(find.textContaining('duyệt'), findsNothing);
        expect(find.textContaining('Chế độ học sẽ mở'), findsNothing);
        expect(find.text('Nguồn & giấy phép'), findsNothing);
      }
      expect(find.text('Học bộ thẻ'), cefr ? findsOneWidget : findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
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
    await tester.ensureVisible(find.text('Tải thêm cấp độ'));
    await tester.pumpAndSettle();
    if (find.text('Tải thêm cấp độ').evaluate().isNotEmpty) {
      await tester.tap(find.text('Tải thêm cấp độ'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Thử lại'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(catalog.requests.last, 'cefr:0');
    expect(find.text('Thử lại'), findsNothing);
    catalog.fail = true;
    await tester.ensureVisible(find.text('Tải thêm cấp độ'));
    await tester.pumpAndSettle();
    if (find.text('Tải thêm cấp độ').evaluate().isNotEmpty) {
      await tester.tap(find.text('Tải thêm cấp độ'));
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
    expect(find.textContaining('fixture word'), findsOneWidget);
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
    expect(find.text('Chưa có cấp độ trong bộ từ vựng'), findsOneWidget);
    expect(find.text('Từ vựng CEFR'), findsOneWidget);
    expect(find.text('0 cấp độ'), findsNothing);
    expect(find.text('A1'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('switching catalog discards late original-list response',
      (tester) async {
    final catalog = DevelopmentCatalog()
      ..hold = Completer<VocabularyCatalogPage>();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: VocabularyCatalogBrowser(cefr: true, catalog: catalog))));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    // Replace the same browser state while its old CEFR request is pending.
    final state = tester.state(find.byType(VocabularyCatalogBrowser));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: VocabularyCatalogBrowser(cefr: false, catalog: catalog))));
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(VocabularyCatalogBrowser)), same(state));
    catalog.hold!
        .complete(catalog.page(VocabularyCollection.expandedCefr, 0, 3));
    await tester.pumpAndSettle();
    expect(find.text('expandedTopic topic 0'), findsOneWidget);
    expect(find.text('expandedCefr topic 0'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  for (final retrySucceeds in [true, false]) {
    testWidgets(
        'detail retry replaces stale error with loading, then '
        '${retrySucceeds ? 'preview' : 'new error'}', (tester) async {
      final catalog = DevelopmentCatalog()..detailFails = true;
      await open(tester, catalog);
      await tester.tap(find.text('cefr topic 0'));
      await tester.pumpAndSettle();
      expect(catalog.detailRequests, 1);
      expect(find.text('Thử lại'), findsOneWidget);

      final detail = Completer<Map<String, dynamic>>();
      catalog
        ..detailFails = false
        ..detailHold = detail;
      await tester.tap(find.text('Thử lại'));
      // A deliberately unresolved request must paint one loading frame, not
      // the old error or a second Retry that can start another fetch.
      await tester.pump();
      expect(catalog.detailRequests, 2);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Thử lại'), findsNothing);
      expect(find.textContaining('Chưa mở được chủ đề'), findsNothing);
      expect(find.text('Học bộ thẻ'), findsNothing);
      expect(find.textContaining('fixture word'), findsNothing);

      if (retrySucceeds) {
        detail.complete({
          'id': 'original-topic',
          'title': 'cefr topic 0',
          'catalog_preview': true,
          'words': [
            {'id': 417, 'title': 'fixture word', 'viword': 'fixture meaning'}
          ]
        });
      } else {
        detail.completeError(const FormatException('fixture retry failure'));
      }
      await tester.pumpAndSettle();
      expect(catalog.detailRequests, 2);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
          find.text('Thử lại'), retrySucceeds ? findsNothing : findsOneWidget);
      expect(find.textContaining('fixture word'),
          retrySucceeds ? findsOneWidget : findsNothing);
      expect(find.text('Học bộ thẻ'), findsNothing);
      expect(find.textContaining('Chế độ học sẽ mở'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
