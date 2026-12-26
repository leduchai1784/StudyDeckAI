import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/models/user_custom_deck.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';

Future<void> _seed(String name) async {
  await FlashcardProgressService().saveCustomDecks([
    UserCustomDeck(id: 'private-a', name: name, createdAt: DateTime.utc(2026)),
    UserCustomDeck(id: 'private-b', name: 'Second deck', createdAt: DateTime.utc(2026)),
  ]);
}

Future<void> _mount(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final router = GoRouter(
      initialLocation: '/personal-decks',
      routes: userRoutes.whereType<GoRoute>()
          .where((r) => r.path == '/personal-decks').toList());
  addTearDown(router.dispose);
  await tester.pumpWidget(MaterialApp.router(
    theme: AppTheme.lightTheme,
    routerConfig: router,
    builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.5)),
        child: child!),
  ));
  await tester.pumpAndSettle();
}

Future<void> _menu(WidgetTester tester, String action) async {
  final menu = find.byType(PopupMenuButton<String>).first;
  await tester.ensureVisible(menu);
  await tester.tap(menu);
  await tester.pumpAndSettle();
  await tester.tap(find.text(action));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('deck-owner-a');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  for (final width in [320.0, 390.0]) {
    testWidgets('Personal decks hides retained list and edit sheet at $width',
        (tester) async {
      await _seed('Private subject A');
      await _mount(tester, width);
      expect(find.text('Tạo Deck mới'), findsOneWidget);
      expect(find.text('Thêm từ vựng'), findsOneWidget);
      expect(find.text('Private subject A'), findsOneWidget);
      await _menu(tester, 'Đổi tên & mô tả');
      final name = find.byType(TextField).first;
      expect(tester.widget<TextField>(name).controller!.text, 'Private subject A');
      await tester.enterText(name, 'Uncommitted private edit');
      await tester.pumpAndSettle();
      UserScope.instance.selectForTesting('deck-owner-b');
      await _seed('Private subject B');
      await tester.pumpAndSettle();
      expect(find.text('Phiên đăng nhập đã thay đổi.'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Lưu Thay Đổi'), findsNothing);
      expect(find.text('Private subject A'), findsNothing);
      expect(find.text('Private subject B'), findsNothing);
      await tester.tap(find.text('Đóng'));
      await tester.pumpAndSettle();
      expect(find.text('Cần đăng nhập'), findsOneWidget);
      expect(find.text('Học bộ này'), findsNothing);
      expect((await FlashcardProgressService().getCustomDecks()).first.name,
          'Private subject B');
      UserScope.instance.selectForTesting('deck-owner-a');
      await tester.pumpAndSettle();
      // Returning to the old owner is a new generation; remount required.
      expect(find.text('Cần đăng nhập'), findsOneWidget);
      expect(find.text('Private subject A'), findsNothing);
      expect((await FlashcardProgressService().getCustomDecks()).first.name,
          'Private subject A');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Personal decks hides stale delete dialog and preserves decks',
      (tester) async {
    await _seed('Private subject A');
    await _mount(tester, 320);
    await _menu(tester, 'Xoá bộ thẻ');
    expect(find.text('Xoá bộ thẻ "Private subject A"?'), findsOneWidget);
    UserScope.instance.selectForTesting('deck-owner-b');
    await _seed('Private subject B');
    await tester.pumpAndSettle();
    expect(find.text('Phiên đăng nhập đã thay đổi.'), findsOneWidget);
    expect(find.text('Xoá bộ thẻ "Private subject A"?'), findsNothing);
    expect(find.text('Xoá'), findsNothing);
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();
    expect(find.text('Cần đăng nhập'), findsOneWidget);
    expect((await FlashcardProgressService().getCustomDecks()).length, 2);
    UserScope.instance.selectForTesting('deck-owner-a');
    await tester.pumpAndSettle();
    expect((await FlashcardProgressService().getCustomDecks()).length, 2);
    expect(tester.takeException(), isNull);
  });
}
