import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/learning/screens/vocabulary_topic_loader.dart';
import 'package:studydeck_ai/features/learning/widgets/ielts_vocabulary_topic_card.dart';
import 'package:studydeck_ai/features/learning/widgets/vocabulary_catalog_browser.dart';
import 'package:studydeck_ai/features/learning/widgets/vocabulary_progress_indicator.dart';
import 'package:studydeck_ai/models/vocabulary_catalog.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';

/// Controlled catalog transport only; all progress writes/reads use the
/// production account-scoped repository.
class _CatalogFixture extends CloudLearningCatalog {
  @override
  Future<VocabularyCatalogPage> combinedCefrPage({int offset = 0}) async =>
      _page(VocabularyCollection.cefr, true);

  @override
  Future<VocabularyCatalogPage> vocabularyPage(
      VocabularyCollection collection, {int offset = 0}) async =>
      _page(collection, false);

  VocabularyCatalogPage _page(VocabularyCollection collection, bool cefr) {
    final titles = cefr
        ? ['CEFR A1', 'CEFR A2', 'CEFR B1']
        : ['Môi trường', 'Chủ đề chỉ xem'];
    return VocabularyCatalogPage(
      items: [
        for (var i = 0; i < titles.length; i++)
          VocabularyTopicSummary(
            collection: collection,
            courseId: 'catalog-fixture',
            lessonId: 'fixture-$i',
            title: titles[i],
            orderIndex: i,
            releaseDescription: 'fixture-release',
            cefrLevel: cefr ? ['A1', 'A2', 'B1'][i] : null,
          ),
      ],
      totalTopics: titles.length,
      nextOffset: null,
      releaseDescription: 'fixture-release',
    );
  }

  @override
  Future<Map<String, dynamic>> vocabularyTopic(
      VocabularyTopicSummary summary) async {
    final approved = summary.orderIndex != 1;
    return {
      'id': summary.cefrLevel ?? 'IELTS_FIXTURE_${summary.orderIndex}',
      'title': summary.title,
      'catalog_preview': !approved,
      'catalog_owner_approved': approved,
      'words': [
        if (summary.orderIndex != 2)
          for (final id in [100, 101])
            {
              'id': id,
              'title': 'fixture word $id',
              'review_status': approved ? 'approved' : 'pending',
            },
      ],
    };
  }
}

/// Delayed transport on the first topic only; lower rows can hydrate
/// independently while the learner scrolls or returns from the detail route.
class _DelayedIeltsCatalog extends CloudLearningCatalog {
  Completer<Map<String, dynamic>>? holdFirst;
  final titles = [
    'Môi trường và phát triển bền vững',
    for (var i = 1; i < 10; i++) 'IELTS chủ đề $i',
  ];

  @override
  Future<VocabularyCatalogPage> vocabularyPage(
      VocabularyCollection collection, {int offset = 0}) async =>
      VocabularyCatalogPage(
        items: [
          for (var i = 0; i < titles.length; i++)
            VocabularyTopicSummary(
              collection: collection,
              courseId: 'delayed-catalog',
              lessonId: 'delayed-$i',
              title: titles[i],
              orderIndex: i,
              releaseDescription: 'delayed-release',
            ),
        ],
        totalTopics: titles.length,
        nextOffset: null,
        releaseDescription: 'delayed-release',
      );

  Map<String, dynamic> topic(int index) => {
        'id': 'IELTS_DELAYED_$index',
        'title': titles[index],
        'catalog_owner_approved': true,
        'catalog_preview': false,
        'catalog_collection': 'expandedTopic',
        'catalog_lesson_id': 'delayed-$index',
        'words': [
          for (final id in [100, 101])
            {
              'id': id,
              'title': 'delayed word $id',
              'viword': 'nghĩa từ $id',
              'review_status': 'approved',
            },
        ],
      };

  @override
  Future<Map<String, dynamic>> vocabularyTopic(
      VocabularyTopicSummary summary) async {
    if (summary.orderIndex == 0 && holdFirst != null) {
      final hold = holdFirst!;
      holdFirst = null;
      return hold.future;
    }
    return topic(summary.orderIndex);
  }
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return la > lb ? (la + .05) / (lb + .05) : (lb + .05) / (la + .05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final (width, scale, dark) in [
    (320.0, 1.0, false),
    (390.0, 1.0, false),
    (320.0, 1.5, true),
    (390.0, 1.5, true),
  ]) {
    testWidgets(
        'IELTS delayed progress and detail Back keep row position at ${width.toInt()}dp $scale dark=$dark',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      UserScope.instance.selectForTesting('stable-ielts-owner');
      addTearDown(() => UserScope.instance.selectForTesting(null));
      await FlashcardProgressService()
          .updateCardAnswer('IELTS_DELAYED_0', 101, true);
      final firstRequest = Completer<Map<String, dynamic>>();
      final catalog = _DelayedIeltsCatalog()..holdFirst = firstRequest;
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => Scaffold(
            body: VocabularyCatalogBrowser(cefr: false, catalog: catalog),
          ),
        ),
        GoRoute(
          path: '/ielts-topic',
          builder: (_, state) => VocabularyTopicLoader(
            summary: state.extra! as VocabularyTopicSummary,
            catalog: catalog,
          ),
        ),
        GoRoute(path: '/flashcard-review', builder: (_, __) => const Scaffold(body: Text('Phiên bộ thẻ'))),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
      ));
      await tester.pumpAndSettle();
      final firstTitle = find.text(catalog.titles[0]);
      final lowerTitle = find.text(catalog.titles[1]);
      final firstCard = find.ancestor(
          of: firstTitle, matching: find.byType(IeltsVocabularyTopicCard));
      final lowerCard = find.ancestor(
          of: lowerTitle, matching: find.byType(IeltsVocabularyTopicCard));
      Finder firstText(String text) =>
          find.descendant(of: firstCard, matching: find.text(text));
      Finder firstBar() => find.descendant(
          of: firstCard, matching: find.byType(VocabularyProgressIndicator));

      expect(firstText('Đang tải tiến độ…'), findsOneWidget);
      expect(firstBar(), findsNothing);
      final scroll = tester.widget<ListView>(find.byType(ListView)).controller!;
      scroll.jumpTo(80);
      await tester.pumpAndSettle();
      expect(scroll.offset, 80);
      final beforeHydration = tester.getRect(lowerCard);
      final firstBefore = tester.getSize(firstCard);
      firstRequest.complete(catalog.topic(0));
      await tester.pumpAndSettle();
      expect(firstText('1/2 từ đã học'), findsOneWidget);
      expect(firstBar(), findsOneWidget);
      final scheme = (dark ? AppTheme.darkTheme : AppTheme.lightTheme).colorScheme;
      final titleColor = tester.widget<Text>(firstTitle).style!.color!;
      final statusColor = tester.widget<Text>(firstText('1/2 từ đã học')).style!.color!;
      final iconColor = tester.widget<Icon>(find.descendant(
          of: firstCard, matching: find.byIcon(Icons.menu_book_rounded))).color!;
      expect(_contrast(titleColor, scheme.surface), greaterThanOrEqualTo(4.5));
      expect(_contrast(statusColor, scheme.surface), greaterThanOrEqualTo(4.5));
      expect(_contrast(iconColor, AppColors.sky), greaterThanOrEqualTo(3));
      expect(tester.getSize(firstCard), firstBefore);
      expect(tester.getRect(lowerCard), beforeHydration);
      expect(scroll.offset, 80);
      expect(find.text('Học bộ thẻ'), findsNothing);

      // Only one catalogue entry: open the existing deck directly.
      await tester.ensureVisible(firstTitle);
      await tester.pumpAndSettle();
      final offsetAtOpen = scroll.offset;
      final beforeReturn = tester.getRect(lowerCard);
      await tester.tap(firstTitle);
      await tester.pumpAndSettle();
      expect(find.text('Phiên bộ thẻ'), findsOneWidget);
      expect(find.text('delayed word 100'), findsNothing);
      expect(find.text('Học bộ thẻ'), findsNothing);

      final failedRefresh = Completer<Map<String, dynamic>>();
      catalog.holdFirst = failedRefresh;
      router.pop();
      await tester.pumpAndSettle();
      expect(firstText('Đang tải tiến độ…'), findsOneWidget);
      expect(firstBar(), findsNothing);
      expect(tester.getRect(lowerCard), beforeReturn);
      expect(scroll.offset, offsetAtOpen);

      failedRefresh.completeError(StateError('delayed catalog failure'));
      await tester.pumpAndSettle();
      expect(firstText('Chưa xác định tiến độ'), findsOneWidget);
      expect(firstBar(), findsNothing);
      expect(firstText('0/2 từ đã học'), findsNothing);
      expect(tester.getSize(firstCard), firstBefore);
      expect(tester.getRect(lowerCard), beforeReturn);
      expect(scroll.offset, offsetAtOpen);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  for (final dark in [false, true]) {
    testWidgets('vocabulary progress contrast dark=$dark', (tester) async {
      final theme = dark ? AppTheme.darkTheme : AppTheme.lightTheme;
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: const Scaffold(
          body: VocabularyProgressIndicator(
            reviewed: 1,
            total: 2,
            label: 'fixture',
          ),
        ),
      ));
      final bar = tester.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator));
      expect(bar.value, .5);
      expect(_contrast(bar.color!, bar.backgroundColor!), greaterThanOrEqualTo(3));
      if (dark) {
        expect(_contrast(bar.backgroundColor!, theme.colorScheme.surface),
            greaterThanOrEqualTo(3));
      } else {
        expect(bar.backgroundColor, theme.colorScheme.outlineVariant);
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  for (final cefr in [true, false]) {
    for (final (width, scale) in [(320.0, 1.0), (390.0, 1.0), (320.0, 1.5)]) {
      testWidgets(
          '${cefr ? 'CEFR' : 'IELTS'} verified progress at ${width.toInt()}dp scale $scale',
          (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({});
        UserScope.instance.selectForTesting('progress-owner-a');
        addTearDown(() => UserScope.instance.selectForTesting(null));

        final deck = cefr ? 'A1' : 'IELTS_FIXTURE_0';
        await FlashcardProgressService().updateCardAnswer(deck, 101, true);
        await FlashcardProgressService().updateCardAnswer(deck, 101, false);
        await FlashcardProgressService().updateCardAnswer(deck, 999, true);
        // The current deck has two IDs. Only 101 was reviewed; neither a
        // second review nor old content ID 999 may increase the numerator.
        UserScope.instance.selectForTesting('progress-owner-corrupt');
        final storage = UserScopedStorage();
        await storage.run(() async {
          final prefs = await storage.open();
          await prefs.setString('studydeck_card_stats_v1_$deck', 'invalid-json');
        });
        UserScope.instance.selectForTesting('progress-owner-a');

        final shotKey = GlobalKey();
        final capture = Platform.environment['VOCABULARY_PROGRESS_CAPTURE_DIR'];
        if (capture != null && scale == 1) {
          await tester.runAsync(() async {
            final font = FontLoader('BeVietnamPro');
            for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
              font.addFont(rootBundle
                  .load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
            }
            await font.load();
            await (FontLoader('MaterialIcons')
                  ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
                .load();
          });
        }
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
            ),
            child: RepaintBoundary(key: shotKey, child: child),
          ),
          home: Scaffold(
            body: VocabularyCatalogBrowser(cefr: cefr, catalog: _CatalogFixture()),
          ),
        ));
        await tester.pumpAndSettle();
        if (!cefr) {
          expect(find.text('Khám phá chủ đề'), findsOneWidget);
          expect(find.text('2 chủ đề'), findsOneWidget);
          expect(
              find.text('Chọn chủ đề để xem từ hoặc học bộ thẻ khi có sẵn.'),
              findsNothing);
        }

        Future<void> frame(String name) async {
          if (capture == null || scale != 1) return;
          final layer =
              shotKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final image = await layer.toImage(pixelRatio: 2);
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            File('$capture/${width.toInt()}-${cefr ? 'cefr' : 'ielts'}-$name.png')
                .writeAsBytesSync(png!.buffer.asUint8List());
            image.dispose();
          });
        }

        final bar = find.byType(VocabularyProgressIndicator);
        final indicator = find.descendant(
            of: bar, matching: find.byType(LinearProgressIndicator));
        expect(find.text('1/2 từ đã học'), findsOneWidget);
        expect(find.text('Chỉ xem trước'), findsOneWidget);
        if (cefr) expect(find.text('Chưa có từ vựng'), findsOneWidget);
        expect(bar, findsOneWidget);
        expect(tester.widget<LinearProgressIndicator>(indicator).value, .5);
        expect(tester.takeException(), isNull);
        await frame('verified');

        UserScope.instance.selectForTesting('progress-owner-empty');
        await tester.pumpAndSettle();
        expect(find.text('1/2 từ đã học'), findsNothing);
        expect(find.text('0/2 từ đã học'), findsOneWidget);
        expect(bar, findsOneWidget);
        expect(tester.widget<LinearProgressIndicator>(indicator).value, 0);

        UserScope.instance.selectForTesting('progress-owner-corrupt');
        await tester.pumpAndSettle();
        expect(find.text('0/2 từ đã học'), findsNothing);
        expect(find.text('Chưa xác định tiến độ'), findsOneWidget);
        expect(bar, findsNothing);
        expect(find.text('Chỉ xem trước'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await frame('unavailable');
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
