import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/models/user_custom_deck.dart';
import 'package:studydeck_ai/models/user_profile.dart';
import 'package:studydeck_ai/features/profile/screens/profile_screen.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';

Future<void> _seed(String name) async {
  await FlashcardProgressService().saveCustomDecks([
    UserCustomDeck(id: 'private-a', name: name, createdAt: DateTime.utc(2026)),
    UserCustomDeck(id: 'private-b', name: 'Second deck', createdAt: DateTime.utc(2026)),
  ]);
}

Future<void> _mount(WidgetTester tester, double width, {bool dark = false}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final router = GoRouter(
      initialLocation: '/personal-decks',
      routes: userRoutes.whereType<GoRoute>()
          .where((r) => ['/personal-decks', '/create-flashcard'].contains(r.path)).toList());
  addTearDown(router.dispose);
  await tester.pumpWidget(MaterialApp.router(
    theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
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


  for (final roundTrip in [false, true]) {
    for (final (path, label) in [
      ('/profile/progress', 'Tiến độ học tập'),
      ('/personal-decks', 'Bộ thẻ cá nhân'),
      ('/profile/favorites', 'Đã lưu trước đây'),
    ]) {
      testWidgets('Profile entry retains launch owner $path roundTrip=$roundTrip',
          (tester) async {
        UserScope.instance.selectForTesting('deck-owner-b');
        await _seed('Replacement owner deck');
        UserScope.instance.selectForTesting('deck-owner-a');
        await _seed('Original owner deck');
        final launch = UserScope.instance.capture();
        tester.view.physicalSize = Size(roundTrip ? 390 : 320, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final router = GoRouter(
          initialLocation: path == '/profile/favorites'
              ? '/personal-decks' : '/profile-entry-fixture',
          routes: [
            GoRoute(path: '/profile-entry-fixture', builder: (_, __) =>
              Scaffold(body: SingleChildScrollView(child: ProfileFoundation(
                lease: launch,
                data: ProfileSnapshot(
                  user: UserProfileModel(name: 'Fixture learner'),
                  targetBand: null,
                  streak: 0,
                  favoriteCount: 0,
                  activityDays: 0,
                  completedDecks: 0,
                  history: const [],
                ),
              )))),
            ...userRoutes,
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          routerConfig: router,
          theme: roundTrip ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
        ));
        await tester.pumpAndSettle();
        final tile = find.text(label);
        expect(tile, findsOneWidget);
        await tester.ensureVisible(tile);
        await tester.pumpAndSettle();
        // Same race as history launch: switch after tap but before mount.
        await tester.tap(tile);
        UserScope.instance.selectForTesting('deck-owner-b');
        if (roundTrip) UserScope.instance.selectForTesting('deck-owner-a');
        await tester.pumpAndSettle();
        expect(router.state.uri.path, path);
        expect(find.text('Phiên đăng nhập đã thay đổi'), findsOneWidget);
        expect(find.text('Original owner deck'), findsNothing);
        expect(find.text('Replacement owner deck'), findsNothing);
        expect(find.byKey(const ValueKey('learning-progress-CEFR')), findsNothing);
        expect(find.text('Chưa có từ yêu thích để hiển thị'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }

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

  for (final dark in [false, true]) {
    for (final accent in [0xff293344, 0xff136276, 0xff10b981]) {
      testWidgets('personal deck colors stay readable and unchanged dark=$dark accent=$accent',
          (tester) async {
        final service = FlashcardProgressService();
        await service.saveCustomDecks([
          UserCustomDeck(id: 'contrast-deck', name: 'Contrast deck',
              colorValue: accent, createdAt: DateTime.utc(2026)),
        ]);
        await _mount(tester, dark ? 320 : 390, dark: dark);
        final theme = dark ? AppTheme.darkTheme : AppTheme.lightTheme;
        final badge = tester.widget<Container>(find.byWidgetPredicate((widget) =>
            widget is Container && widget.child is Text &&
            (widget.child! as Text).data == '0 thẻ từ vựng'));
        final badgeFill = (badge.decoration! as BoxDecoration).color!;
        final label = badge.child! as Text;
        expect(_contrast(label.style!.color!, badgeFill), greaterThanOrEqualTo(4.5));
        final folder = tester.widget<Container>(find.byWidgetPredicate((widget) =>
            widget is Container && widget.child is Icon &&
            (widget.child! as Icon).icon == Icons.folder_special_rounded));
        final folderFill = (folder.decoration! as BoxDecoration).color!;
        expect(_contrast((folder.child! as Icon).color!, folderFill),
            greaterThanOrEqualTo(3));
        final add = find.widgetWithText(OutlinedButton, 'Thêm từ vựng');
        final addButton = tester.widget<OutlinedButton>(add);
        final addText = (tester.widget<Text>(find.text('Thêm từ vựng'))).style;
        final addFill = (addButton.style?.backgroundColor ??
            theme.outlinedButtonTheme.style!.backgroundColor)!.resolve({})!;
        final addInk = addText?.color ??
            (addButton.style?.foregroundColor ??
              theme.outlinedButtonTheme.style!.foregroundColor)!.resolve({})!;
        expect(_contrast(addInk, addFill), greaterThanOrEqualTo(4.5));

        await _menu(tester, 'Đổi tên & mô tả');
        final swatch = tester.widget<Container>(find.byWidgetPredicate((widget) =>
            widget is Container && widget.child is Icon &&
            (widget.child! as Icon).icon == Icons.check));
        final swatchFill = (swatch.decoration! as BoxDecoration).color!;
        expect(swatchFill.toARGB32(), accent);
        expect(_contrast((swatch.child! as Icon).color!, swatchFill),
            greaterThanOrEqualTo(3));
        // Close without writing any color/data; then exercise the existing entry.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect((await service.getCustomDecks()).single.colorValue, accent);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(add);
        await tester.tap(add);
        await tester.pumpAndSettle();
        final saveLabel = find.text('Lưu từ vựng');
        await tester.ensureVisible(saveLabel);
        await tester.pumpAndSettle();
        final save = tester.widget<ElevatedButton>(
            find.widgetWithText(ElevatedButton, 'Lưu từ vựng'));
        final saveFill = save.style!.backgroundColor!.resolve({})!;
        final saveText = tester.widget<Text>(saveLabel);
        expect(_contrast(saveText.style!.color!, saveFill),
            greaterThanOrEqualTo(4.5));
        expect((await service.getCustomDecks()).single.colorValue, accent);
        expect(await service.getCustomWords(), isEmpty);
        expect(tester.takeException(), isNull);
      });
    }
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

double _contrast(Color a, Color b) {
  final x = a.computeLuminance();
  final y = b.computeLuminance();
  return x >= y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
}
