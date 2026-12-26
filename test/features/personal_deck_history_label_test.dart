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
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final fonts = FontLoader('BeVietnamPro');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      fonts.addFont(rootBundle.load(
          'assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
    }
    await fonts.load();
    await (FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });

  Future<void> saveAttempt(
      String deck, String id, int correct, DateTime date) async {
    await FlashcardProgressService().recordQuizResult(QuizSession(
      id: id, deckId: deck, totalQuestions: 10, correctAnswers: correct,
      score: correct * 10.0, completedAt: date,
    ));
  }

  Future<GoRouter> openHistory(WidgetTester tester, double width, String location,
      {GlobalKey? surface}) async {
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(initialLocation: location, routes: userRoutes);
    addTearDown(router.dispose);
    await tester.pumpWidget(RepaintBoundary(
      key: surface,
      child: MaterialApp.router(
        routerConfig: router,
        theme: width == 320 ? AppTheme.lightTheme : AppTheme.darkTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.5),
          ), child: child!,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    return router;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> capture(WidgetTester tester, GlobalKey surface, String label) async {
    const path = String.fromEnvironment('PERSONAL_DECK_CAPTURE_DIR');
    if (path.isEmpty) return;
    await tester.runAsync(() async {
      final boundary = surface.currentContext!.findRenderObject()!
          as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1.5);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('$path/$label.png').writeAsBytes(png!.buffer.asUint8List());
      image.dispose();
    });
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Private Quiz names refresh without rewriting old receipts at $width',
        (tester) async {
      final owner = 'private-history-$width';
      final ownerKey = 'user:${Uri.encodeComponent(owner)}:private:v1';
      SharedPreferences.setMockInitialValues({});
      UserScope.instance.selectForTesting(owner);
      final service = FlashcardProgressService();
      late String deckId;
      await tester.runAsync(() async {
        final deck = await service.createCustomDeck(name: 'Bộ thẻ du lịch');
        deckId = deck.id;
        await service.addCustomWord(title: 'Ticket', viword: 'Vé', customDeckId: deck.id);
        await service.addCustomWord(title: 'Map', viword: 'Bản đồ', customDeckId: deck.id);
        final words = await service.getPersonalQuizWords(deck.id);
        await service.recordPersonalQuizResult(QuizSession(
          id: 'private-one',
          deckId: deck.id,
          totalQuestions: 2,
          correctAnswers: 1,
          score: 50,
          completedAt: DateTime.utc(2026, 1, 1),
        ), [
          (word: words.first, correct: true),
          (word: words.last, correct: false),
        ]);
      });
      final original = (await service.getQuizSessions(deckId)).single.toJson();
      final prefs = await SharedPreferences.getInstance();
      final bytes = prefs.getString(ownerKey);
      final surface = GlobalKey();
      final router = await openHistory(tester, width, '/profile/history', surface: surface);
      expect(find.text('Quiz · Bộ thẻ du lịch'), findsOneWidget);
      expect(prefs.getString(ownerKey), bytes);
      await capture(tester, surface, width == 320 ? 'history-320-light' : 'history-390-dark');
      await tap(tester, find.text('Quiz · Bộ thẻ du lịch'));
      expect(find.text('Điểm Quiz đã lưu: 50.0/100'), findsOneWidget);
      await tester.runAsync(() async {
        await service.renameCustomDeck(
          deckId: deckId, name: 'Đi lại', description: '', colorValue: 0xFF6D28D9);
      });
      final renamed = prefs.getString(ownerKey);
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('Quiz · Đi lại'), findsOneWidget);
      expect(find.text('Quiz · Bộ thẻ du lịch'), findsNothing);
      expect(prefs.getString(ownerKey), renamed);
      await tester.runAsync(() async {
        await service.deleteCustomDeck(deckId);
      });
      final deleted = prefs.getString(ownerKey);
      await tap(tester, find.byTooltip('Tải lại lịch sử Quiz'));
      expect(find.text('Quiz · Bộ thẻ đã bỏ'), findsOneWidget);
      expect(prefs.getString(ownerKey), deleted);
      expect((await service.getQuizSessions(deckId)).single.toJson(), original);
      await tap(tester, find.text('Quiz · Bộ thẻ đã bỏ'));
      expect(find.text('Điểm Quiz đã lưu: 50.0/100'), findsOneWidget);
      UserScope.instance.selectForTesting('other-private-history-$width');
      await tester.pumpAndSettle();
      expect(find.text('Quiz · Bộ thẻ đã bỏ'), findsNothing);
      expect(find.text('Điểm Quiz đã lưu: 50.0/100'), findsNothing);
      expect(find.text('Phiên đăng nhập đã thay đổi'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      UserScope.instance.selectForTesting(null);
      await tester.pump();
    });
  }

  testWidgets('Missing private name does not initialize a deck or hide a stored score',
      (tester) async {
    const owner = 'private-history-unknown';
    const key = 'user:private-history-unknown:private:v1';
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting(owner);
    await tester.runAsync(() async {
      // A retained aggregate fixture with no inventory metadata.
      await saveAttempt('deck_123', 'retained', 8, DateTime.utc(2026, 1, 1));
    });
    final prefs = await SharedPreferences.getInstance();
    final original = prefs.getString(key);
    final router = await openHistory(tester, 390, '/profile/history');
    expect(find.text('Quiz · Chưa xác minh tên bộ thẻ'), findsOneWidget);
    expect(prefs.getString(key), original);
    await tap(tester, find.text('Quiz · Chưa xác minh tên bộ thẻ'));
    expect(find.text('Điểm Quiz đã lưu: 80.0/100'), findsOneWidget);
    expect(prefs.getString(key), original);
    final storage = UserScopedStorage();
    await storage.run(() async {
      await (await storage.open()).setString('studydeck_custom_decks_v1', '{corrupt');
    });
    final corrupt = prefs.getString(key);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('Quiz · Chưa xác minh tên bộ thẻ'), findsOneWidget);
    expect(prefs.getString(key), corrupt);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    UserScope.instance.selectForTesting(null);
    await tester.pump();
  });

}
