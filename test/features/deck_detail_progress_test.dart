import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/flashcard/screens/deck_detail_screen.dart';
import 'package:studydeck_ai/features/learning/widgets/vocabulary_progress_indicator.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/services/catalog_study_resume.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/eduwords_service.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';

import 'catalog_fixture.dart';

void main() {
  useCatalogFixture();
  for (final (width, scale, dark) in [(320.0, 1.0, false), (390.0, 1.0, false),
      (320.0, 1.5, false), (320.0, 1.5, true), (390.0, 1.0, true)]) {
    testWidgets('Deck detail reads current card IDs at ${width.toInt()}dp scale $scale dark=$dark',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      UserScope.instance.selectForTesting('detail-progress-owner');
      addTearDown(() => UserScope.instance.selectForTesting(null));
      final capture = Platform.environment['VOCABULARY_PROGRESS_CAPTURE_DIR'];
      final shotKey = GlobalKey();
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
      final progress = FlashcardProgressService();
      // Derive denominator from the current playable topic, not raw bulk
      // compatibility groups (which no longer expose Cloud catalog words).
      final words = (await tester.runAsync(() async =>
          CloudLearningCatalog.enabled
              ? await resolveCatalogStudyDeck('A1', progress, UserScope.instance.capture())
              : (await EduwordsService().fetchWordsByLevel())['A1']!))!;
      final ids = words.map((word) => word.id).toSet();
      expect(ids.length, greaterThan(1));
      // A prior deck revision was completed. The actual current catalog has
      // more IDs, and this is what the user sees after opening that deck.
      await progress.saveDeckProgress(UserDeckProgress(
        deckId: 'A1',
        totalCards: 1,
        completedCards: 1,
        progress: 100,
        status: DeckStatus.completed,
      ));
      await progress.updateCardAnswer('A1', ids.first, true);
      await progress.updateCardAnswer('A1', ids.first, false);
      final stale = ids.reduce((a, b) => a > b ? a : b) + 1000;
      await progress.updateCardAnswer('A1', stale, true);
      final route = userRoutes.whereType<GoRoute>().singleWhere(
            (route) => route.path == '/deck-detail',
          );
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: FilledButton(
              onPressed: () => context.push('/deck-detail', extra: {
                'deckId': 'A1',
                'deckTitle': 'A1 từ vựng',
              }),
              child: const Text('Mở bộ đã học'),
            ),
          ),
        ),
        route,
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: RepaintBoundary(key: shotKey, child: child),
        ),
      ));
      await tester.runAsync(() async {
        await tester.tap(find.text('Mở bộ đã học'));
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 150));
      });
      await tester.pumpAndSettle();
      Future<void> frame(String name) async {
        if (capture == null || scale != 1 || dark) return;
        final boundary =
            shotKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 2);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$capture/${width.toInt()}-deck-$name.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
          image.dispose();
        });
      }
      expect(find.byType(DeckDetailScreen), findsOneWidget);
      final scheme = (dark ? AppTheme.darkTheme : AppTheme.lightTheme).colorScheme;
      for (final icon in [Icons.verified_outlined, Icons.repeat_rounded,
        Icons.analytics_outlined]) {
        final actual = tester.widget<Icon>(find.byIcon(icon));
        final a = actual.color!.computeLuminance();
        final b = scheme.surface.computeLuminance();
        expect(a >= b ? (a + .05) / (b + .05) : (b + .05) / (a + .05),
            greaterThanOrEqualTo(3));
      }
      final countLabel = find.text('1/${ids.length} từ đã học');
      expect(countLabel, findsOneWidget);
      final bar = find.byType(VocabularyProgressIndicator);
      final indicator = find.descendant(
          of: bar, matching: find.byType(LinearProgressIndicator));
      expect(tester.widget<LinearProgressIndicator>(indicator).value,
          closeTo(1 / ids.length, .00001));
      expect(find.text('100%'), findsNothing);
      expect(find.textContaining('Tiến độ 100%'), findsNothing);
      expect(tester.takeException(), isNull);

      await frame('verified');

      // Legacy completed metadata without exact card review evidence and
      // malformed current stats both fail closed, rather than showing 0/100%.
      final storage = UserScopedStorage();
      for (final raw in ['{}', 'invalid-json']) {
        await storage.run(() async {
          final prefs = await storage.open();
          await prefs.setString('studydeck_card_stats_v1_A1', raw);
        });
        await tester.runAsync(() async {
          await tester.tap(find.byIcon(Icons.refresh));
          await tester.pump();
          await Future<void>.delayed(const Duration(milliseconds: 150));
        });
        await tester.pumpAndSettle();
        expect(find.text('Chưa xác định tiến độ'), findsOneWidget);
        expect(bar, findsNothing);
        expect(find.text('100%'), findsNothing);
        expect(tester.takeException(), isNull);
      }
      await frame('unavailable');
      await tester.pumpWidget(const SizedBox());
    });
  }
}
