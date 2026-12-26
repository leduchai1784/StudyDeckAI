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
import 'package:studydeck_ai/features/flashcard/screens/flashcard_review_screen.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/models/user_custom_deck.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';

const deckA = 'deck_A';
const deckB = 'deck_B';
const defaultId = 'default_personal';
final scope = UserScope.instance;

Future<void> seed({String first = deckA}) async {
  final storage = UserScopedStorage();
  await FlashcardProgressService().saveCustomDecks([
    for (final id in [first, deckB])
      UserCustomDeck(
          id: id,
          name: id == first ? 'Deck A' : 'Deck B',
          createdAt: DateTime.utc(2025)),
  ]);
  await storage.run(() async {
    await (await storage.open()).setString(
        'studydeck_custom_flashcards_v1',
        jsonEncode([
          for (final name in ['A', 'B'])
            for (final i in [1, 2])
              {
                'id': (name == 'A' ? 100 : 200) + i,
                'level': 'PERSONAL',
                if (name == 'B' || first != defaultId)
                  'custom_deck_id': name == 'A' ? first : deckB,
                'title': 'Card $name$i',
                'viword': 'word $i',
              }
        ]));
  });
}

Future<GlobalKey> mount(WidgetTester t) async {
  final router = GoRouter(
      initialLocation: '/personal-decks',
      routes: userRoutes
          .whereType<GoRoute>()
          .where(
              (r) => ['/personal-decks', '/personal-decks/detail', '/flashcard-review'].contains(r.path))
          .toList());
  addTearDown(router.dispose);
  final key = GlobalKey();
  await t.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp.router(
          theme: AppTheme.lightTheme, routerConfig: router)));
  await t.pumpAndSettle();
  return key;
}

Future<void> open(WidgetTester t, String name) async {
  final deck = find.text('Deck $name');
  await t.ensureVisible(deck);
  await t.tap(deck);
  await t.pumpAndSettle();
  final button = find.text('Học bộ này');
  await t.ensureVisible(button);
  await t.tap(button);
  await t.pumpAndSettle();
  final screen =
      t.widget<FlashcardReviewScreen>(find.byType(FlashcardReviewScreen));
  expect(screen.levelTitle, 'Deck $name');
  expect(screen.customWords!.map((w) => w.id),
      name == 'A' ? [101, 102] : [201, 202]);
}

Future<void> back(WidgetTester t) async {
  await t.binding.handlePopRoute();
  await t.pumpAndSettle();
  expect(find.text('Học bộ này'), findsOneWidget);
  await t.binding.handlePopRoute();
  await t.pumpAndSettle();
  expect(find.text('Deck A'), findsOneWidget);
}

Future<void> answer(WidgetTester t) async {
  await t.tap(find.text('Đã nhớ'));
  await t.pumpAndSettle();
}

void card(String name, int i) {
  expect(find.text('Card $name$i'), findsOneWidget);
  expect(find.text('Đang xem $i/2'), findsOneWidget);
}

Future<void> capture(WidgetTester t, GlobalKey key, String label) async {
  if (!const bool.fromEnvironment('CAPTURE_PERSONAL')) return;
  await t.runAsync(() async {
    final image =
        await (key.currentContext!.findRenderObject() as RenderRepaintBoundary)
            .toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('build/resume-$label.png')
        .writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
}

Future<void> finishSecondDeck(WidgetTester t) async {
  final materials = MaterialProgressRepository(loadIpa: false);
  final service = FlashcardProgressService();
  final a = (await service.getCardStats(deckA))[101]!.toJson();
  await back(t);
  await open(t, 'B');
  card('B', 1);
  expect((await materials.load()).completedDecks, 1);
  await answer(t);
  card('B', 2);
  expect((await materials.load()).completedDecks, 1);
  expect((await service.getDeckProgress('PERSONAL'))!.isCompleted, isFalse);
  await answer(t);
  expect((await materials.load()).completedDecks, 2);
  expect((await service.getCardStats(deckA))[101]!.toJson(), a);
  await back(t);
  await open(t, 'A');
  card('A', 2);
  await answer(t);
  expect((await materials.load()).completedDecks, 2);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final fonts = FontLoader('BeVietnamPro');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      fonts.addFont(rootBundle
          .load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
    }
    await fonts.load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    scope.selectForTesting('learner');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
  });
  tearDown(() => scope.selectForTesting(null));

  for (final width in [320, 390]) {
    testWidgets(
        'Personal A → unanswered B → A and independent B resume at $width dp',
        (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width.toDouble(), 844);
      addTearDown(t.view.reset);
      await seed();
      final s = FlashcardProgressService();
      final key = await mount(t);
      await open(t, 'A');
      card('A', 1);
      await answer(t);
      card('A', 2);
      await capture(t, key, '$width-A2');
      final stat = (await s.getCardStats('PERSONAL'))[101]!;
      expect(stat.correctCount, 1);
      expect(stat.masteryLevel, 1);
      expect(stat.isMastered, isTrue);
      expect(stat.nextReviewDue!.difference(stat.lastReviewedAt!),
          const Duration(days: 1));
      final before = (await s.getDeckProgress('PERSONAL'))!.toJson();
      final deckStat = (await s.getCardStats(deckA))[101]!.toJson();
      await back(t);
      await open(t, 'B');
      card('B', 1);
      await capture(t, key, '$width-B1');
      await back(t);
      await open(t, 'A');
      card('A', 2);
      await capture(t, key, '$width-return');
      expect(await s.getPersonalResume(deckA), 102);
      expect(await s.getPersonalResume(deckB), 201);
      expect((await s.getDeckProgress('PERSONAL'))!.toJson(), before);
      expect((await s.getCardStats('PERSONAL'))[101]!.toJson(), stat.toJson());
      expect(await s.getCardStats(deckB), isEmpty);
      expect((await s.getCardStats(deckA))[101]!.toJson(), deckStat);
      await back(t);
      await open(t, 'B');
      await answer(t);
      card('B', 2);
      expect((await s.getCardStats(deckB)).keys, [201]);
      expect((await s.getCardStats(deckA))[101]!.toJson(), deckStat);
      expect((await s.getDeckProgress('PERSONAL'))!.completedCards, 1);
      await back(t);
      await open(t, 'A');
      card('A', 2);
      await back(t);
      await open(t, 'B');
      card('B', 2);
      expect((await s.getCustomWords()).map((w) => w.id), [101, 102, 201, 202]);
      expect(await s.getAllQuizSessions(), isEmpty);
    });
  }

  testWidgets(
      'Materials counts a fresh personal deck only after explicit completion',
      (t) async {
    await seed();
    final materials = MaterialProgressRepository(loadIpa: false);
    await mount(t);
    await open(t, 'A');
    expect((await materials.load()).completedDecks, 0);
    await answer(t);
    expect((await materials.load()).completedDecks, 0);
    await answer(t);
    final snapshot = await materials.load();
    expect(snapshot.reviewedToday, 2);
    expect(snapshot.dueCards, 0);
    expect(snapshot.completedDecks, 1);
    await finishSecondDeck(t);
    await t.pumpWidget(const SizedBox());
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    scope.selectForTesting('other');
    await seed();
    await mount(t);
    await open(t, 'A');
    await answer(t);
    expect(
        (await MaterialProgressRepository(loadIpa: false).load())
            .completedDecks,
        0);
    await expectLater(materials.load(), throwsA(isA<UserScopeException>()));
    scope.selectForTesting('learner');
    expect(
        (await MaterialProgressRepository(loadIpa: false).load())
            .completedDecks,
        2);
    await t.pumpAndSettle();
  });

  testWidgets('legacy B position stays intact while answers count only A',
      (t) async {
    await seed();
    final s = FlashcardProgressService();
    await s.saveDeckCheckpoint('PERSONAL',
        wordIds: [201, 202], index: 0, title: 'Old B');
    final old = (await s.getDeckProgress('PERSONAL'))!;
    await s.saveDeckProgress(old.copyWith(lastStudiedAt: DateTime(2020)));
    final legacy = (await s.getDeckProgress('PERSONAL'))!.toJson();
    await mount(t);
    await open(t, 'A');
    expect((await s.getDeckProgress('PERSONAL'))!.toJson(), legacy);
    // A legacy checkpoint timestamp alone is not proof of study.
    expect(await s.getActiveStudyDates(), isEmpty);
    await answer(t);
    final partial = (await s.getDeckProgress('PERSONAL'))!;
    expect(partial.completedCards, 1);
    expect(partial.progress, 50);
    expect(partial.isCompleted, isFalse);
    await answer(t);
    final finished = (await s.getDeckProgress('PERSONAL'))!;
    expect(finished.completedCards, 2);
    expect(finished.progress, 100);
    expect(finished.isCompleted, isTrue);
    expect(finished.lastStudiedIndex, 0);
    expect(finished.lastViewedWordId, 201);
    expect(finished.contentWordIds, [201, 202]);
    expect(finished.title, 'Old B');
    expect(finished.completedAt, isNotNull);
    expect(
        (await MaterialProgressRepository(loadIpa: false).load())
            .completedDecks,
        1);
    expect(finished.lastStudiedAt!.isAfter(DateTime(2020)), isTrue);
    final today = DateTime.now().toIso8601String().split('T').first;
    expect(await s.getActiveStudyDates(), {today});
    expect(await s.getStreakDays(), 1);
    expect((await s.getCardStats(deckA)).keys, unorderedEquals([101, 102]));
    expect(await s.getCardStats(deckB), isEmpty);
    await finishSecondDeck(t);
    final afterB = (await s.getDeckProgress('PERSONAL'))!;
    expect(afterB.lastViewedWordId, 201);
    expect(afterB.lastStudiedIndex, 0);
    expect(afterB.contentWordIds, [201, 202]);
  });

  testWidgets(
      'default deck ignores ambiguous legacy position and survives fresh preferences and account changes',
      (t) async {
    await seed(first: defaultId);
    final s = FlashcardProgressService();
    await s.saveDeckCheckpoint('PERSONAL',
        wordIds: [101, 102], index: 1, title: 'Deck A');
    await mount(t);
    await open(t, 'A');
    card('A', 1);
    await answer(t);
    card('A', 2);
    await t.pumpWidget(const SizedBox());
    final prefs = await SharedPreferences.getInstance();
    const key = 'user:learner:private:v1';
    await prefs.reload();
    final persisted = prefs.getString(key)!;
    scope.selectForTesting(null);
    SharedPreferences.setMockInitialValues({key: persisted});
    scope.selectForTesting('other');
    await seed(first: defaultId);
    await mount(t);
    await open(t, 'A');
    card('A', 1);
    scope.selectForTesting('learner');
    await t.pumpAndSettle();
    expect(find.text('Card A1'), findsNothing);
    await t.pumpWidget(const SizedBox());
    await mount(t);
    await open(t, 'A');
    card('A', 2);
    expect(await FlashcardProgressService().getPersonalResume(defaultId), 102);
  });

  test(
      'historical evidence requires an exact, unambiguous personal deck and survives new answers',
      () async {
    await seed();
    final s = FlashcardProgressService();
    final materials = MaterialProgressRepository(loadIpa: false);
    for (final id in [101, 102, 201]) {
      await s.updateCardAnswer('PERSONAL', id, true);
    }
    await s.saveDeckCheckpoint('PERSONAL', wordIds: [101, 201], index: 0);
    expect((await materials.load()).completedDecks, 0);
    await s.saveDeckCheckpoint('PERSONAL', wordIds: [101, 102], index: 0);
    expect((await materials.load()).completedDecks, 1);
    final words = await s.getCustomWords();
    for (final word in words.where((w) => w.customDeckId == deckB)) {
      await s.recordStudyResponse(
          word: word,
          deckId: 'PERSONAL',
          totalCards: 2,
          cardIndex: word.id - 201,
          isMastered: false,
          studyMode: true,
          personalWordIds: {201, 202},
          completesSession: word.id == 202);
      expect((await materials.load()).completedDecks, word.id == 201 ? 1 : 2);
    }
  });

  Future<void> setMembers(Map<String, List<int>> decks) async {
    final storage = UserScopedStorage();
    await storage.run(() async {
      await (await storage.open()).setString(
          'studydeck_custom_flashcards_v1',
          jsonEncode([
            for (final entry in decks.entries)
              for (final id in entry.value)
                {
                  'id': id,
                  if (entry.key != defaultId) 'custom_deck_id': entry.key,
                  'level': 'PERSONAL',
                  'title': 'Fixture',
                  'viword': 'word',
                }
          ]));
    });
  }

  Future<void> expectReadOnlyCount(int count) async {
    final prefs = await SharedPreferences.getInstance();
    Map<String, Object?> snapshot() =>
        {for (final key in prefs.getKeys()) key: prefs.get(key)};
    final before = snapshot();
    expect(await FlashcardProgressService().completedPersonalDecks(), count);
    expect(snapshot(), before);
  }

  test('current membership controls completion despite retained answers',
      () async {
    await seed();
    final s = FlashcardProgressService();
    Future<void> respondLast() async {
      final words = await s.getWordsForCustomDeck(deckA);
      await s.recordStudyResponse(
          word: words.last,
          deckId: 'PERSONAL',
          totalCards: words.length,
          cardIndex: words.length - 1,
          isMastered: true,
          studyMode: true,
          personalWordIds: words.map((w) => w.id).toSet(),
          completesSession: true);
    }

    await setMembers({
      deckA: [101]
    });
    await respondLast();
    await expectReadOnlyCount(1);
    await setMembers({
      deckA: [101, 102]
    });
    await expectReadOnlyCount(0);
    await respondLast();
    await expectReadOnlyCount(1);
    await setMembers({});
    await expectReadOnlyCount(0);
  });

  for (final legacy in [false, true]) {
    test('deleted deck with retained words and evidence, legacy=$legacy',
        () async {
      await seed();
      final s = FlashcardProgressService();
      await s.saveDeckCheckpoint('PERSONAL', wordIds: [101, 102], index: 0);
      for (final word in await s.getWordsForCustomDeck(deckA)) {
        if (legacy) {
          await s.updateCardAnswer('PERSONAL', word.id, true);
        } else {
          await s.recordStudyResponse(
              word: word,
              deckId: 'PERSONAL',
              totalCards: 2,
              cardIndex: word.id - 101,
              isMastered: true,
              studyMode: true,
              personalWordIds: {101, 102},
              completesSession: word.id == 102);
        }
      }
      await s.saveDeckCheckpoint('PERSONAL',
          personalDeckId: deckB, wordIds: [201, 202], index: 1);
      await expectReadOnlyCount(1);
      await s.deleteCustomDeck(deckA);
      expect(await s.getWordsForCustomDeck(deckA), hasLength(2));
      await expectReadOnlyCount(0);
      expect(await s.getPersonalResume(deckB), 202);
      expect(
          (await MaterialProgressRepository(loadIpa: false).load())
              .completedDecks,
          0);
    });
  }

  test('absent metadata supports only the implicit default without writes',
      () async {
    final s = FlashcardProgressService();
    await setMembers({
      defaultId: [101],
      deckA: [102]
    });
    for (final id in [101, 102]) {
      await s.updateCardAnswer('PERSONAL', id, true);
      await s.saveDeckCheckpoint('PERSONAL', wordIds: [id], index: 0);
      await expectReadOnlyCount(id == 101 ? 1 : 0);
    }
  });

  test('identical word IDs and case-distinct deck IDs need independent answers',
      () async {
    final s = FlashcardProgressService();
    final materials = MaterialProgressRepository(loadIpa: false);
    await s.saveCustomDecks([
      for (final id in ['Case', 'case'])
        UserCustomDeck(id: id, name: id, createdAt: DateTime.utc(2025)),
    ]);
    await setMembers({
      'Case': [1, 2],
      'case': [1, 2]
    });
    Future<void> respond(String id, int card) => s.recordStudyResponse(
        word: EduWord.fromJson({
          'id': card,
          'custom_deck_id': id,
          'level': 'PERSONAL',
          'title': 'Fixture',
          'viword': 'word'
        }),
        deckId: 'PERSONAL',
        totalCards: 2,
        cardIndex: card - 1,
        isMastered: false,
        studyMode: true,
        personalWordIds: {1, 2},
        completesSession: card == 2);
    await respond('Case', 1);
    await respond('case', 2);
    expect((await materials.load()).completedDecks, 0);
    await respond('Case', 2);
    expect((await materials.load()).completedDecks, 1);
    await respond('case', 1);
    expect((await materials.load()).completedDecks, 2);
    await respond('case', 1);
    expect((await materials.load()).completedDecks, 2);
  });

  test('exact IDs and stale pending writes across logout and re-login',
      () async {
    final s = FlashcardProgressService();
    Future<void> save(String id, int index) => s.saveDeckCheckpoint('PERSONAL',
        personalDeckId: id, wordIds: [101, 102], index: index);
    await save('Case', 1);
    await save('case', 0);
    expect(await s.getPersonalResume('Case'), 102);
    expect(await s.getPersonalResume('case'), 101);
    final pending = save('Case', 0);
    scope.selectForTesting(null);
    scope.selectForTesting('learner');
    await expectLater(pending, throwsA(isA<UserScopeException>()));
    expect(await FlashcardProgressService().getPersonalResume('Case'), 102);
  });
}
