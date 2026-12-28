import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/flashcard/widgets/personal_word_picker.dart';
import 'package:studydeck_ai/features/profile/screens/favorite_words_screen.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';

class _FailFirstSave extends InMemorySharedPreferencesStore {
  _FailFirstSave() : super.empty();
  var attempts = 0;
  @override
  Future<bool> setValue(String type, String key, Object value) async {
    if (key == 'flutter.user:picker-owner:private:v1' && ++attempts == 1) {
      return false;
    }
    return super.setValue(type, key, value);
  }
}

EduWord _word({String meaning = 'Từ mẫu'}) => EduWord(
  id: 42,
  title: 'sample',
  viword: meaning,
  description: 'A synthetic source definition.',
  videscription: 'Giải nghĩa nguồn.',
  transcription: '/sample/',
  example: 'An example.',
  exampleVi: 'Một ví dụ.',
  partOfSpeech: 'noun',
  level: 'A1',
  customDeckId: 'source-topic-a',
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('picker-owner');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  test('exact source identity dedupes only within the selected deck', () async {
    final service = FlashcardProgressService();
    final a = await service.createCustomDeck(name: 'A');
    final b = await service.createCustomDeck(name: 'B');
    await service.toggleFavoriteWordId(99);
    final source = _word();
    expect((await service.saveSourceWordToPersonalDeck(
        source: source, deckId: a.id)).alreadySaved, isFalse);
    expect((await service.saveSourceWordToPersonalDeck(
        source: source, deckId: a.id)).alreadySaved, isTrue);
    expect((await service.saveSourceWordToPersonalDeck(
        source: source, deckId: b.id)).alreadySaved, isFalse);
    // Same spelling and integer ID, different exact snapshot: no false merge.
    expect((await service.saveSourceWordToPersonalDeck(
        source: _word(meaning: 'Nghĩa khác'), deckId: a.id)).alreadySaved, isFalse);
    final words = await service.getCustomWords(strict: true);
    expect(words, hasLength(3));
    expect(words.map((word) => word.id).toSet(), hasLength(3));
    final copy = words.singleWhere((word) =>
        word.customDeckId == b.id && word.viword == source.viword);
    expect(copy.title, source.title);
    expect(copy.description, source.description);
    expect(copy.videscription, source.videscription);
    expect(copy.transcription, source.transcription);
    expect(copy.example, source.example);
    expect(copy.exampleVi, source.exampleVi);
    expect(copy.partOfSpeech, source.partOfSpeech);
    expect(copy.level, 'PERSONAL');
    expect(await service.getFavoriteWordIds(), {99});
    expect(await service.getSavedSourceWordKeys(), contains(
        FlashcardProgressService.savedSourceWordKey(source)));
    // A copied private word retains the original source identity in another
    // deck, and adding it to its own deck cannot duplicate it.
    expect((await service.saveSourceWordToPersonalDeck(
        source: copy, deckId: a.id)).alreadySaved, isTrue);
    expect((await service.getCustomWords(strict: true)), hasLength(3));
  });

  for (final broken in [false, true]) {
    testWidgets('legacy favorites remain reachable from personal deck hub error=$broken',
        (tester) async {
      if (broken) {
        final storage = UserScopedStorage();
        await storage.run(() async {
          await (await storage.open()).setString(
              'studydeck_custom_decks_v1', 'invalid fixture JSON');
        });
      }
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final router = GoRouter(
        initialLocation: '/personal-decks',
        routes: userRoutes.whereType<GoRoute>().where((route) =>
            ['/personal-decks', '/profile/favorites'].contains(route.path)).toList(),
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.darkTheme, routerConfig: router,
      ));
      await tester.pumpAndSettle();
      if (broken) {
        expect(find.text('Không thể tải danh sách bộ thẻ trên thiết bị.'), findsOneWidget);
      }
      final legacy = find.byKey(const ValueKey('personal-decks-legacy-saved'));
      expect(legacy, findsOneWidget);
      await tester.ensureVisible(legacy);
      await tester.tap(legacy);
      await tester.pumpAndSettle();
      expect(find.text('Từ vựng yêu thích'), findsOneWidget);
      // Imperative GoRouter pushes do not necessarily change the browser URL.
      // Assert the actual destination widget and one Back returning to hub.
      expect(find.byType(FavoriteWordsScreen), findsOneWidget);
      await tester.tap(find.byTooltip('Quay lại').last);
      await tester.pumpAndSettle();
      expect(legacy, findsOneWidget);
      expect(find.byType(FavoriteWordsScreen), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      Future<void> mountPicker(
          WidgetTester tester, FlashcardProgressService service,
          UserLease lease, void Function(PersonalWordSaveResult?) onResult) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder: (_, child) => MediaQuery(
            data: MediaQueryData.fromView(tester.view).copyWith(
                textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: Builder(builder: (context) => Scaffold(
            body: Center(child: TextButton(
              onPressed: () async => onResult(await showPersonalWordPicker(
                context, word: _word(), lease: lease, service: service)),
              child: const Text('Mở lưu từ'),
            )),
          )),
        ));
        await tester.pumpAndSettle();
      }

      Future<void> tap(WidgetTester tester, Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder.hitTestable());
        await tester.pumpAndSettle();
      }

      testWidgets('existing deck selection, cancel, save and duplicate $width dark=$dark',
          (tester) async {
        final service = FlashcardProgressService();
        final deck = await service.createCustomDeck(name: 'Bộ có sẵn');
        final lease = UserScope.instance.capture();
        PersonalWordSaveResult? result;
        await mountPicker(tester, service, lease, (value) => result = value);
        await tap(tester, find.text('Mở lưu từ'));
        expect(find.text('Lưu vào bộ thẻ'), findsOneWidget);
        await tap(tester, find.byKey(ValueKey('save-word-deck-${deck.id}')));
        await tap(tester, find.byTooltip('Đóng'));
        expect(result, isNull);
        expect(await service.getCustomWords(strict: true), isEmpty);

        await tap(tester, find.text('Mở lưu từ'));
        await tap(tester, find.byKey(ValueKey('save-word-deck-${deck.id}')));
        await tap(tester, find.text('Lưu từ'));
        expect(result?.deckName, deck.name);
        expect(result?.alreadySaved, isFalse);
        expect((await service.getCustomWords(strict: true)).single.customDeckId,
            deck.id);
        await tap(tester, find.text('Mở lưu từ'));
        await tap(tester, find.byKey(ValueKey('save-word-deck-${deck.id}')));
        await tap(tester, find.text('Lưu từ'));
        expect(result?.alreadySaved, isTrue);
        expect(await service.getCustomWords(strict: true), hasLength(1));
        expect(tester.takeException(), isNull);
      });

      testWidgets('empty picker cancel and failed atomic create retry $width dark=$dark',
          (tester) async {
        final previous = SharedPreferencesStorePlatform.instance;
        final store = _FailFirstSave();
        SharedPreferencesStorePlatform.instance = store;
        addTearDown(() => SharedPreferencesStorePlatform.instance = previous);
        final service = FlashcardProgressService();
        final lease = UserScope.instance.capture();
        PersonalWordSaveResult? result;
        await mountPicker(tester, service, lease, (value) => result = value);
        await tap(tester, find.text('Mở lưu từ'));
        expect(find.textContaining('Bạn chưa có bộ thẻ'), findsOneWidget);
        await tester.enterText(find.byKey(const ValueKey('save-word-new-name')), 'Bộ mới');
        await tester.pumpAndSettle();
        await tap(tester, find.byTooltip('Đóng'));
        expect(result, isNull);
        expect(store.attempts, 0);
        expect(await service.getPersonalWordPickerDecks(), isEmpty);

        await tap(tester, find.text('Mở lưu từ'));
        await tester.enterText(find.byKey(const ValueKey('save-word-new-name')), 'Bộ mới');
        await tester.pumpAndSettle();
        await tap(tester, find.text('Lưu từ'));
        expect(find.text('Chưa lưu được từ. Vui lòng thử lại.'), findsOneWidget);
        expect(result, isNull);
        expect(await service.getPersonalWordPickerDecks(), isEmpty);
        expect(await service.getCustomWords(strict: true), isEmpty);
        await tap(tester, find.text('Lưu từ'));
        final decks = await service.getPersonalWordPickerDecks();
        expect(decks, hasLength(1));
        expect(decks.single.name, 'Bộ mới');
        expect((await service.getCustomWords(strict: true)).single.customDeckId,
            decks.single.id);
        expect(result?.alreadySaved, isFalse);
        expect(store.attempts, 2);
        expect(tester.takeException(), isNull);
      });

      testWidgets('picker account lifetime A to B to A stays stale $width dark=$dark',
          (tester) async {
        final service = FlashcardProgressService();
        final deck = await service.createCustomDeck(name: 'Bộ của A');
        final lease = UserScope.instance.capture();
        PersonalWordSaveResult? result;
        await mountPicker(tester, service, lease, (value) => result = value);
        await tap(tester, find.text('Mở lưu từ'));
        await tap(tester, find.byKey(ValueKey('save-word-deck-${deck.id}')));
        UserScope.instance.selectForTesting('picker-other');
        await tester.pumpAndSettle();
        expect(find.text('Bộ của A'), findsNothing);
        expect(find.text('Tài khoản đã thay đổi. Hãy mở lại bài.'), findsOneWidget);
        expect(find.text('Lưu từ'), findsNothing);
        expect(await FlashcardProgressService().getCustomWords(strict: true), isEmpty);
        UserScope.instance.selectForTesting('picker-owner');
        await tester.pumpAndSettle();
        expect(find.text('Tài khoản đã thay đổi. Hãy mở lại bài.'), findsOneWidget);
        expect(find.text('Lưu từ'), findsNothing);
        await tap(tester, find.byTooltip('Đóng'));
        expect(result, isNull);
        expect(await FlashcardProgressService().getCustomWords(strict: true), isEmpty);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
