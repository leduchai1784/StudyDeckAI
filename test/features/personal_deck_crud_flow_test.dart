import 'dart:async';
import 'dart:convert';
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
import 'package:studydeck_ai/services/flashcard_progress_service.dart';

const _words = 'studydeck_custom_flashcards_v1';
const _decks = 'studydeck_custom_decks_v1';

Future<void> _writeRaw(String key, String value) async {
  final store = UserScopedStorage();
  await store.run(() async => (await store.open()).setString(key, value));
}

Future<String?> _readRaw(String key) async {
  final store = UserScopedStorage();
  return store.run(() async => (await store.open()).getString(key));
}

Future<GlobalKey> _mount(WidgetTester tester, double width, bool dark) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: '/personal-decks',
    routes: userRoutes.whereType<GoRoute>().where((route) =>
        ['/personal-decks', '/personal-decks/detail', '/create-flashcard'].contains(route.path)).toList(),
  );
  addTearDown(router.dispose);
  final key = GlobalKey();
  await tester.pumpWidget(RepaintBoundary(
    key: key,
    child: MaterialApp.router(
      routerConfig: router,
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: const TextScaler.linear(1.5),
        ),
        child: child!,
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return key;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _menu(WidgetTester tester, String item) async {
  final menu = find.byType(PopupMenuButton<String>).first;
  await _tap(tester, menu);
  await _tap(tester, find.text(item));
}

Future<void> _capture(WidgetTester tester, GlobalKey surface, String label) async {
  const path = String.fromEnvironment('PERSONAL_DECK_CAPTURE_DIR');
  if (path.isEmpty) return;
  await tester.runAsync(() async {
    final boundary = surface.currentContext!.findRenderObject()!
        as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1.5);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('$path/$label.png').writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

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
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('personal-crud-a');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  test('new identity, exact deck and malformed inventory protections', () async {
    final service = FlashcardProgressService(now: () => DateTime.utc(2026));
    final first = await service.createCustomDeck(name: 'First');
    final second = await service.createCustomDeck(name: 'Second');
    expect(first.id, isNot(second.id));
    await service.addCustomWord(title: 'one', viword: 'một', customDeckId: first.id);
    await service.addCustomWord(title: 'two', viword: 'hai', customDeckId: first.id);
    final words = await service.getCustomWords(strict: true);
    expect(words.map((word) => word.id).toSet(), hasLength(2));
    expect(words.every((word) => word.customDeckId == first.id), isTrue);
    await service.renameCustomDeck(deckId: second.id, name: 'Renamed',
        description: 'description', colorValue: second.colorValue);
    expect((await service.getCustomDecks(strict: true)).first.name, 'Renamed');
    await service.deleteCustomDeck(first.id);
    final retained = await _readRaw(_words);
    await expectLater(service.addCustomWord(
        title: 'not saved', viword: 'không lưu', customDeckId: first.id),
        throwsStateError);
    expect(await _readRaw(_words), retained);
    await _writeRaw(_words, 'broken-word-inventory');
    await expectLater(service.addCustomWord(
        title: 'not saved', viword: 'không lưu', customDeckId: second.id),
        throwsFormatException);
    expect(await _readRaw(_words), 'broken-word-inventory');
    await _writeRaw(_decks, 'broken-deck-inventory');
    await expectLater(service.createCustomDeck(name: 'not saved'),
        throwsFormatException);
    expect(await _readRaw(_decks), 'broken-deck-inventory');
  });

  test('legacy equal IDs in different exact decks remain readable', () async {
    final service = FlashcardProgressService();
    final first = await service.createCustomDeck(name: 'A');
    final second = await service.createCustomDeck(name: 'B');
    await _writeRaw(_words, jsonEncode([
      {'id': 7, 'title': 'word A', 'custom_deck_id': first.id},
      {'id': 7, 'title': 'word B', 'custom_deck_id': second.id},
    ]));
    expect(await service.getCustomWords(strict: true), hasLength(2));
    final before = await _readRaw(_words);
    expect(await service.getVerifiedPersonalReviewedCounts({
      first.id: {7}, second.id: {7}, 'default_personal': <int>{},
    }), isNull);
    expect(await _readRaw(_words), before);
    await _writeRaw(_words, jsonEncode([
      {'id': 7, 'title': 'word A', 'custom_deck_id': first.id},
      {'id': 7, 'title': 'duplicate', 'custom_deck_id': first.id},
    ]));
    await expectLater(service.getCustomWords(strict: true), throwsFormatException);
  });

  test('read-only exact reviewed progress uses the current deck ledger', () async {
    final service = FlashcardProgressService(now: () => DateTime.utc(2026));
    final deck = await service.createCustomDeck(name: 'Review deck');
    await service.addCustomWord(title: 'alpha', viword: 'a', customDeckId: deck.id);
    await service.addCustomWord(title: 'beta', viword: 'b', customDeckId: deck.id);
    final words = await service.getWordsForCustomDeck(deck.id);
    final ids = words.map((word) => word.id).toSet();
    final membership = {deck.id: ids, 'default_personal': <int>{}};
    expect(await service.getVerifiedPersonalReviewedCounts(membership),
        {deck.id: 0, 'default_personal': 0});
    await service.recordStudyResponse(
        word: words.first, deckId: 'PERSONAL', totalCards: 2,
        cardIndex: 0, isMastered: false, studyMode: true,
        personalWordIds: ids, completesSession: false);
    final prefs = await SharedPreferences.getInstance();
    final before = prefs.getString('user:personal-crud-a:private:v1');
    expect(await service.getVerifiedPersonalReviewedCounts(membership),
        {deck.id: 1, 'default_personal': 0});
    expect(await service.getVerifiedPersonalReviewedCounts(
        {deck.id: {words.first.id}, 'default_personal': <int>{}}), isNull);
    expect(prefs.getString('user:personal-crud-a:private:v1'), before);
  });

  for (final (width, dark) in [(320.0, false), (390.0, true)]) {
    testWidgets('create, rename, add, exact review progress, and retain on delete $width/$dark', (tester) async {
      final service = FlashcardProgressService();
      final surface = await _mount(tester, width, dark);
      await _tap(tester, find.text('Tạo Deck mới'));
      final create = find.widgetWithText(ElevatedButton, 'Tạo Bộ Thẻ Mới');
      expect(tester.widget<ElevatedButton>(create).onPressed, isNull);
      await tester.enterText(find.byType(TextField).first, 'Fixture deck');
      await tester.pumpAndSettle();
      await _tap(tester, create);
      expect(find.text('Fixture deck'), findsOneWidget);
      await _menu(tester, 'Đổi tên & mô tả');
      await tester.enterText(find.byType(TextField).first, 'Fixture renamed');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Lưu Thay Đổi'));
      expect(find.text('Fixture renamed'), findsOneWidget);
      final deckId = (await service.getCustomDecks()).first.id;
      await _tap(tester, find.text('Thêm từ vựng'));
      final fields = find.byType(TextField);
      await tester.ensureVisible(fields.at(0));
      await tester.enterText(fields.at(0), 'Practice word');
      await tester.ensureVisible(fields.at(1));
      await tester.enterText(fields.at(1), 'Nghĩa thử');
      await tester.pumpAndSettle();
      final save = find.byKey(const ValueKey('personal-word-save'));
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(save).dy, lessThanOrEqualTo(584));
      tester.view.resetViewInsets();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await _capture(tester, surface, 'form-${width.toInt()}-${dark ? 'dark' : 'light'}');
      await _tap(tester, save);
      expect(find.text('Fixture renamed'), findsOneWidget);
      final words = await service.getWordsForCustomDeck(deckId);
      expect(words.single.title, 'Practice word');
      expect(find.text('0/1 thẻ đã xác nhận'), findsOneWidget);
      await service.recordStudyResponse(
          word: words.single, deckId: 'PERSONAL', totalCards: 1,
          cardIndex: 0, isMastered: true, studyMode: true,
          personalWordIds: {words.single.id}, completesSession: true);
      // Re-enter through the real list return flow to refresh its ledger.
      await _tap(tester, find.text('Thêm từ vựng'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      // The list refreshes even on a cancelled add form.
      expect(find.text('1/1 thẻ đã xác nhận'), findsOneWidget);
      expect(tester.widget<LinearProgressIndicator>(
          find.byKey(ValueKey('personal-progress-$deckId'))).value, 1);
      await _capture(tester, surface, 'decks-${width.toInt()}-${dark ? 'dark' : 'light'}');
      await _menu(tester, 'Xoá bộ thẻ');
      expect(find.textContaining('từ và kết quả học cũ vẫn được giữ'), findsOneWidget);
      await _tap(tester, find.text('Xoá'));
      expect(find.text('Fixture renamed'), findsNothing);
      expect((await service.getWordsForCustomDeck(deckId)).single.id,
          words.single.id);
      expect(await service.getCardStats(deckId), isNotEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('stale add-word form and quick deck dialog hide old account', (tester) async {
    final service = FlashcardProgressService();
    await service.createCustomDeck(name: 'Private A');
    await _mount(tester, 320, true);
    await _tap(tester, find.text('Thêm từ vựng'));
    await tester.enterText(find.byType(TextField).first, 'Private draft');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('+ Tạo Deck mới'));
    await tester.enterText(find.descendant(of: find.byType(AlertDialog),
        matching: find.byType(TextField)), 'Private new deck');
    await tester.pumpAndSettle();
    UserScope.instance.selectForTesting('personal-crud-b');
    await tester.pumpAndSettle();
    expect(find.text('Phiên đăng nhập đã thay đổi.'), findsOneWidget);
    expect(find.text('Private draft'), findsNothing);
    expect(find.text('Private new deck'), findsNothing);
    expect(find.text('Private A'), findsNothing);
    await _tap(tester, find.text('Đóng'));
    expect(find.text('Cần đăng nhập'), findsOneWidget);
    expect(find.byKey(const ValueKey('personal-word-save')), findsNothing);
    expect(await FlashcardProgressService().getCustomWords(), isEmpty);
    UserScope.instance.selectForTesting('personal-crud-a');
    await tester.pumpAndSettle();
    expect(find.text('Cần đăng nhập'), findsOneWidget);
    expect(await FlashcardProgressService().getCustomWords(), isEmpty);
    expect((await FlashcardProgressService().getCustomDecks()).map((d) => d.name),
        isNot(contains('Private new deck')));
    expect(tester.takeException(), isNull);
  });

  testWidgets('removed selected deck cannot silently save to another deck', (tester) async {
    final service = FlashcardProgressService();
    final target = await service.createCustomDeck(name: 'Selected deck');
    await _mount(tester, 390, false);
    await _tap(tester, find.text('Selected deck'));
    await _tap(tester, find.byTooltip('Thêm từ'));
    await tester.enterText(find.byType(TextField).at(0), 'Retained draft');
    await tester.enterText(find.byType(TextField).at(1), 'Nghĩa thử');
    await tester.pumpAndSettle();
    await service.deleteCustomDeck(target.id);
    final save = find.byKey(const ValueKey('personal-word-save'));
    await _tap(tester, save);
    expect(await service.getCustomWords(), isEmpty);
    expect(tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'Retained draft');
    expect(find.text('Chọn bộ thẻ hiện có trước khi lưu.'), findsOneWidget);
    expect(tester.widget<ElevatedButton>(save).onPressed, isNull);
    expect(tester.takeException(), isNull);
  });

  for (final (width, dark) in [(320.0, false), (390.0, true)]) {
    testWidgets('Quick-deck same-frame double tap creates only one deck $width/$dark',
        (tester) async {
      final service = FlashcardProgressService();
      await service.createCustomDeck(name: 'Existing');
      await _mount(tester, width, dark);
      await _tap(tester, find.text('Thêm từ vựng'));
      await tester.enterText(find.byType(TextField).first, 'Retained draft');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('+ Tạo Deck mới'));
      final name = find.descendant(
          of: find.byType(AlertDialog), matching: find.byType(TextField));
      await tester.enterText(name, 'One new deck');
      await tester.pumpAndSettle();
      final create = find.widgetWithText(ElevatedButton, 'Tạo Deck');
      expect(tester.widget<ElevatedButton>(create).onPressed, isNotNull);

      // Keep the first write queued while both taps hit the same rendered
      // callback. This is isolated mock preferences, not learner storage.
      final release = Completer<void>();
      final started = Completer<void>();
      addTearDown(() {
        if (!release.isCompleted) release.complete();
      });
      final blocker = UserScopedStorage().run(() async {
        started.complete();
        await release.future;
      });
      await tester.pump();
      expect(started.isCompleted, isTrue);
      await tester.tap(create);
      await tester.tap(create);
      release.complete();
      await blocker;
      await tester.pumpAndSettle();

      final decks = await service.getCustomDecks(strict: true);
      expect(decks.where((deck) => deck.name == 'One new deck'), hasLength(1));
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Thêm Từ Vựng Mới'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField).first)
          .controller!.text, 'Retained draft');
      expect(await service.getCustomWords(strict: true), isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
