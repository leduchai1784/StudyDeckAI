import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/models/user_custom_deck.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';

const tracked = 'studydeck_all_tracked_deck_ids_v1';
const prefix = 'studydeck_deck_progress_v1_';
const words = 'studydeck_custom_flashcards_v1';
const decks = 'studydeck_custom_decks_v1';
const ledger = 'studydeck_personal_answers_v1';
const stats = 'studydeck_card_stats_v1_PERSONAL';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final scope = UserScope.instance;
  late FlashcardProgressService service;
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    scope.selectForTesting(null);
    scope.selectForTesting('A');
    service = FlashcardProgressService();
    prefs = await SharedPreferences.getInstance();
  });

  Future<void> write(String key, Object? value) async {
    final store = UserScopedStorage();
    await store.run(() async {
      final p = await store.open();
      if (value == null) {
        await p.remove(key);
      } else if (key == tracked) {
        await p.setStringList(key, value as List<String>);
      } else {
        await p.setString(key, value is String ? value : jsonEncode(value));
      }
    });
  }

  Map<String, Object?> bytes() =>
      {for (final key in prefs.getKeys()) key: prefs.get(key)};
  Future<void> check(int? expected, {int? old}) async {
    final before = bytes();
    expect(await service.getVerifiedCompletedDeckCount(), expected);
    expect(bytes(), before);
    if (old != null) {
      expect(await service.completedDeckCount(), old);
      expect(bytes(), before);
    }
  }

  test('clean zero, incomplete, complete, excluded aggregates', () async {
    await check(0, old: 0);
    await service.saveDeckProgress(UserDeckProgress(
        deckId: 'a1',
        totalCards: 3,
        completedCards: 1,
        status: DeckStatus.inProgress));
    await check(0, old: 0);
    for (final id in ['B1', 'C1', 'SM2_REVIEW', 'PERSONAL']) {
      await service.recordDeckCompletion(id, 2);
    }
    await check(2, old: 2);
    await write('${prefix}SM2_REVIEW', 'broken');
    await check(2, old: 2);
  });

  test(
      'missing or unreadable cannot become zero or a partial count, retry reads repaired evidence',
      () async {
    await service.recordDeckCompletion('B1', 2);
    await write('${prefix}B1', 'broken');
    await check(null, old: 0);
    await service.recordDeckCompletion('A1', 3);
    await check(null, old: 1);
    await write('${prefix}B1', null);
    await check(null, old: 1);
    await service.recordDeckCompletion('B1', 2);
    await check(2, old: 2);
    await service.resetDeckProgress('B1');
    await check(null, old: 1);
  });

  test('tracked IDs and raw status and counts must agree', () async {
    await service.recordDeckCompletion('A1', 2);
    final valid = (await service.getDeckProgress('A1'))!.toJson();
    for (final bad in <Map<String, Object?>>[
      {'status': null},
      {'status': 'unknown'},
      {'review_count': -1},
      {'progress': '100'},
      {'deck_id': 'B1'},
      {'total_cards': 0},
      {'completed_cards': 1},
      {'completed_cards': 3},
      {'completed_cards': -1},
      {'total_cards': '2'},
      {'completed_cards': null},
      {'status': 'notStarted'},
      {'status': 'inProgress'},
    ]) {
      await write('${prefix}A1', {...valid, ...bad});
      await check(null);
    }
    await write('${prefix}A1', valid);
    for (final ids in <List<String>>[
      ['A1', 'A1'],
      ['a1'],
      []
    ]) {
      await write(tracked, ids);
      await check(null);
    }
  });

  Future<void> privateDeck() async {
    await service.saveCustomDecks([
      UserCustomDeck(id: 'p', name: 'fixture', createdAt: DateTime.utc(2026))
    ]);
    await write(words, [
      {'id': 11, 'custom_deck_id': 'p'}
    ]);
    await service.recordStudyResponse(
        word: (await service.getWordsForCustomDeck('p')).single,
        deckId: 'PERSONAL',
        totalCards: 1,
        cardIndex: 0,
        isMastered: true,
        studyMode: true,
        personalWordIds: {11},
        completesSession: true);
    await check(1, old: 1);
  }

  test(
      'current membership, deletion and authoritative ledger supersede legacy stats',
      () async {
    await privateDeck();
    await write(stats, 'broken');
    await check(1, old: 1);
    final first = {'id': 11, 'custom_deck_id': 'p'};
    await write(words, [
      first,
      {'id': 12, 'custom_deck_id': 'p'}
    ]);
    await check(0, old: 0);
    await write(words, [first]);
    await check(1, old: 1);
    await service.deleteCustomDeck('p');
    await check(0, old: 0);
  });

  test('missing private inventory differs from an explicit removal', () async {
    await privateDeck();
    await write(words, null);
    await check(null, old: 0);
    await write(words, []);
    await check(0, old: 0);
    await write(words, [
      {'id': 11, 'custom_deck_id': 'p'}
    ]);
    await check(1, old: 1);
    await write(decks, null);
    await check(null, old: 0);
  });

  for (final key in [decks, words, ledger]) {
    test('corrupt $key does not discard private completion', () async {
      await privateDeck();
      await write(key, 'broken');
      await check(null, old: key == ledger ? null : 0);
    });
  }

  test('ambiguous private IDs and invalid answer membership fail closed',
      () async {
    await write(words, [
      {'id': 11}
    ]);
    await write(ledger, {
      'default_personal': {
        'contentWordIds': [11],
        'answeredWordIds': [11]
      }
    });
    await check(1, old: 1);
    for (final invalid in [
      [11, 11],
      [12]
    ]) {
      await write(ledger, {
        'default_personal': {
          'contentWordIds': [11],
          'answeredWordIds': invalid
        }
      });
      await check(null);
    }
    await write(ledger, null);
    await write(decks, [
      {'id': 'p'},
      {'id': 'p'}
    ]);
    await check(null);
    await write(decks, null);
    for (final invalid in [
      [
        {'id': 11},
        {'id': 11}
      ],
      [
        {'title': 'missing ID'}
      ]
    ]) {
      await write(words, invalid);
      await check(null);
    }
  });

  test('legacy exact membership requires readable PERSONAL answer stats',
      () async {
    await write(words, [
      {'id': 11}
    ]);
    await service.saveDeckProgress(UserDeckProgress(
        deckId: 'PERSONAL', totalCards: 1, contentWordIds: [11]));
    await check(0, old: 0);
    final stat = CardLearningStat(
        wordId: 11, deckId: 'PERSONAL', lastReviewedAt: DateTime.utc(2026));
    await service.saveCardStats('PERSONAL', {11: stat});
    await check(1, old: 1);
    await service.saveCustomDecks([
      UserCustomDeck(
          id: 'default_personal',
          name: 'fixture',
          createdAt: DateTime.utc(2026))
    ]);
    await write(words, [
      {'id': 11},
      {'id': 11, 'custom_deck_id': 'retired'}
    ]);
    await check(null, old: 0);
    await write(words, [
      {'id': 11}
    ]);
    for (final bad in [
      {'word_id': 12},
      {'deck_id': 'A1'},
      {'last_reviewed_at': 'invalid'}
    ]) {
      await write(stats, {
        '11': {...stat.toJson(), ...bad}
      });
      await check(null);
    }
    await write(stats, 'broken');
    await check(null, old: 0);
    await write(words, []);
    await check(0, old: 0);
  });

  test('in-flight read and stale service cannot cross A to B or back to A',
      () async {
    await service.recordDeckCompletion('A1', 2);
    final before = bytes();
    final blocked = Completer<void>();
    final entered = Completer<void>();
    final pending = UserScopedStorage().run(() async {
      entered.complete();
      await blocked.future;
    });
    await entered.future;
    final stale = service;
    final rejected = expectLater(stale.getVerifiedCompletedDeckCount(),
        throwsA(isA<UserScopeException>()));
    scope.selectForTesting('B');
    blocked.complete();
    await Future.wait(
        [expectLater(pending, throwsA(isA<UserScopeException>())), rejected]);
    service = FlashcardProgressService();
    await check(0);
    scope.selectForTesting('A');
    await expectLater(stale.getVerifiedCompletedDeckCount(),
        throwsA(isA<UserScopeException>()));
    service = FlashcardProgressService();
    await check(1);
    expect(bytes(), before);
  });

  test('implicit default is stable across deletion and opening the list',
      () async {
    const id = 'default_personal';
    expect((await service.getCustomDecks()).single.id, id);
    await write(words, [
      {'id': 11}
    ]);
    await service.recordStudyResponse(
        word: (await service.getWordsForCustomDeck(id)).single,
        deckId: 'PERSONAL',
        totalCards: 1,
        cardIndex: 0,
        isMastered: true,
        studyMode: true,
        personalWordIds: {11},
        completesSession: true);
    await check(1, old: 1);
    await service.deleteCustomDeck(id);
    await check(1, old: 1);
    expect((await service.getCustomDecks()).single.id, id);
    await check(1, old: 1);
  });

  test('current guest has no count and stale guest cannot read a new session',
      () async {
    await service.recordDeckCompletion('A1', 2);
    scope.selectForTesting(null);
    service = FlashcardProgressService();
    await check(null, old: 0);
    final guest = service;
    scope.selectForTesting('A');
    await expectLater(guest.getVerifiedCompletedDeckCount(),
        throwsA(isA<UserScopeException>()));
    service = FlashcardProgressService();
    await check(1);
    scope.selectForTesting(null);
    await expectLater(guest.getVerifiedCompletedDeckCount(),
        throwsA(isA<UserScopeException>()));
  });

  test(
      'legacy membership distinguishes missing inventory from explicit removal',
      () async {
    await check(0);
    await write(words, [
      {'id': 11}
    ]);
    await service.saveDeckProgress(UserDeckProgress(
        deckId: 'PERSONAL', totalCards: 1, contentWordIds: [11]));
    await service.saveCardStats('PERSONAL', {
      11: CardLearningStat(
          wordId: 11, deckId: 'PERSONAL', lastReviewedAt: DateTime.utc(2026))
    });
    await check(1, old: 1);
    await write(words, null);
    await check(null, old: 0);
    await write(words, []);
    await check(0, old: 0);
    await write(words, [
      {'id': 11}
    ]);
    await check(1, old: 1);
  });
}
