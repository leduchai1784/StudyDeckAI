import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/models/user_custom_deck.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';

const a = 'deck_A';
const b = 'deck_B';

Future<void> setWords(Map<String, List<int>> values) async {
  final storage = UserScopedStorage();
  await storage.run(() async {
    await (await storage.open()).setString(
        'studydeck_custom_flashcards_v1',
        jsonEncode([
          for (final entry in values.entries)
            for (final id in entry.value)
              {
                'id': id,
                'custom_deck_id': entry.key,
                'level': 'PERSONAL',
                'title': '${entry.key} card $id',
                'viword': 'fixture',
              }
        ]));
  });
}

Future<void> seed() async {
  await FlashcardProgressService().saveCustomDecks([
    for (final id in [a, b])
      UserCustomDeck(id: id, name: id, createdAt: DateTime.utc(2026))
  ]);
  await setWords({
    a: [101, 102],
    b: [201, 202],
  });
}

Future<void> checkpoint(FlashcardProgressService service, String id,
    List<int> words, int index) =>
    service.saveDeckCheckpoint('PERSONAL',
        personalDeckId: id, wordIds: words, index: index);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('owner-a');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  test('Home resolves latest exact deck, not aggregate index; reads do not write',
      () async {
    await seed();
    final s = FlashcardProgressService();
    await s.saveDeckProgress(UserDeckProgress(
        deckId: 'PERSONAL',
        totalCards: 99,
        status: DeckStatus.inProgress,
        lastStudiedIndex: 50));
    await checkpoint(s, a, [101, 102], 1);
    await Future<void>.delayed(const Duration(milliseconds: 2));
    await checkpoint(s, b, [201, 202], 1);
    final prefs = await SharedPreferences.getInstance();
    Map<String, Object?> snapshot() =>
        {for (final key in prefs.getKeys()) key: prefs.get(key)};
    final original = snapshot();
    final resume = (await s.getPersonalHomeResume()).latest!;
    expect(resume.deckId, b);
    expect(resume.wordId, 202);
    expect(resume.index, 1);
    expect(resume.words.map((w) => w.id), [201, 202]);
    expect(resume.lease.isCurrent, isTrue);
    expect((await s.resolvePersonalHomeResume(a))!.wordId, 102);
    expect((await s.getDeckProgress('PERSONAL'))!.lastStudiedIndex, 50);
    expect(snapshot(), original);
  });

  test('old exact checkpoint remains valid but does not invent recency',
      () async {
    await seed();
    final store = UserScopedStorage();
    Future<void> old(String deck, int word) => store.run(() async {
          await (await store.open()).setInt(
              'studydeck_personal_resume_v1_$deck', word);
        });
    await old(a, 102);
    final s = FlashcardProgressService();
    expect((await s.getPersonalHomeResume()).latest!.deckId, a);
    expect((await s.getPersonalHomeResume()).latest!.viewedAt, isNull);
    await old(b, 202);
    final ambiguous = await s.getPersonalHomeResume();
    expect(ambiguous.latest, isNull);
    expect(ambiguous.needsSelection, isTrue);
  });

  test('legacy aggregate alone offers chooser, never mixed deck study',
      () async {
    await seed();
    final s = FlashcardProgressService();
    await s.saveDeckProgress(UserDeckProgress(
        deckId: 'PERSONAL',
        totalCards: 2,
        status: DeckStatus.inProgress,
        lastStudiedIndex: 1));
    expect((await s.getPersonalHomeResume()).latest, isNull);
    expect((await s.getPersonalHomeResume()).needsSelection, isTrue);
  });

  test('reordered membership resolves word ID, deleted word/deck cannot resume',
      () async {
    await seed();
    final s = FlashcardProgressService();
    await checkpoint(s, a, [101, 102], 1);
    await setWords({
      a: [102, 103, 101],
      b: [201, 202],
    });
    final reordered = (await s.resolvePersonalHomeResume(a))!;
    expect(reordered.wordId, 102);
    expect(reordered.index, 0);
    expect(reordered.words.map((w) => w.id), [102, 103, 101]);
    await setWords({
      a: [101, 103],
      b: [201, 202],
    });
    expect(await s.resolvePersonalHomeResume(a), isNull);
    await checkpoint(s, b, [201, 202], 1);
    await s.deleteCustomDeck(b);
    expect(await s.resolvePersonalHomeResume(b), isNull);
    expect(await s.getPersonalResume(b), isNull);
    expect((await s.getPersonalHomeResume()).latest, isNull);
    // The user-owned words/stat history were not removed by checkpoint cleanup.
    expect((await s.getWordsForCustomDeck(b)).map((w) => w.id), [201, 202]);
  });

  test('completed deck excluded; another incomplete exact checkpoint remains',
      () async {
    await seed();
    final s = FlashcardProgressService();
    await checkpoint(s, b, [201, 202], 1);
    await checkpoint(s, a, [101, 102], 1);
    final words = await s.getWordsForCustomDeck(a);
    for (var i = 0; i < words.length; i++) {
      await s.recordStudyResponse(
          word: words[i],
          deckId: 'PERSONAL',
          totalCards: words.length,
          cardIndex: i,
          isMastered: true,
          studyMode: true,
          personalWordIds: words.map((w) => w.id).toSet(),
          completesSession: i == words.length - 1);
    }
    expect(await s.resolvePersonalHomeResume(a), isNull);
    expect((await s.getPersonalHomeResume()).latest!.deckId, b);
  });

  test('account switch invalidates old resume lease and keeps exact IDs private',
      () async {
    await seed();
    final ownerA = FlashcardProgressService();
    await checkpoint(ownerA, a, [101, 102], 1);
    final old = (await ownerA.getPersonalHomeResume()).latest!;
    UserScope.instance.selectForTesting('owner-b');
    await seed();
    final ownerB = FlashcardProgressService();
    expect(old.lease.isCurrent, isFalse);
    expect((await ownerB.getPersonalHomeResume()).latest, isNull);
    await expectLater(ownerA.resolvePersonalHomeResume(a),
        throwsA(isA<UserScopeException>()));
    await checkpoint(ownerB, a, [101, 102], 0);
    expect((await ownerB.getPersonalHomeResume()).latest!.wordId, 101);
    UserScope.instance.selectForTesting('owner-a');
    expect((await FlashcardProgressService().getPersonalHomeResume())
        .latest!.wordId, 102);
  });

  test('duplicate IDs in one deck cannot masquerade as an exact resume',
      () async {
    await seed();
    final s = FlashcardProgressService();
    await checkpoint(s, a, [101, 102], 1);
    await setWords({
      a: [101, 102, 102],
      b: [201, 202],
    });
    expect(await s.resolvePersonalHomeResume(a), isNull);
  });

  test('Profile counts distinct completed personal decks, not their aggregate',
      () async {
    await seed();
    final service = FlashcardProgressService();
    await service.recordDeckCompletion('A1', 10);
    expect(await service.completedDeckCount(), 1);
    for (final deck in [a, b]) {
      final words = await service.getWordsForCustomDeck(deck);
      for (var i = 0; i < words.length; i++) {
        await service.recordStudyResponse(
          word: words[i],
          deckId: 'PERSONAL',
          totalCards: words.length,
          cardIndex: i,
          isMastered: true,
          studyMode: true,
          personalWordIds: words.map((w) => w.id).toSet(),
          completesSession: i == words.length - 1,
        );
      }
    }
    expect(await service.completedPersonalDecks(), 2);
    expect(await service.completedDeckCount(), 3);
    // Change membership: prior answered words cannot complete a new card.
    await setWords({
      a: [101, 103],
      b: [201, 202],
    });
    expect(await service.completedDeckCount(), 2);
    await service.deleteCustomDeck(b);
    expect(await service.completedDeckCount(), 1);
    // The legacy aggregate still shows its last session completed.
    expect((await service.getDeckProgress('PERSONAL'))!.status,
        DeckStatus.completed);
    UserScope.instance.selectForTesting('owner-c');
    expect(await FlashcardProgressService().completedDeckCount(), 0);
    await expectLater(service.completedDeckCount(),
        throwsA(isA<UserScopeException>()));
  });
}
