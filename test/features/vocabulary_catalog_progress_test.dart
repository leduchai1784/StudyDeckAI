import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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
