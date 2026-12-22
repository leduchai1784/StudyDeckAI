import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FlashcardProgressService service;
  final word = EduWord.fromJson({
    'id': 417,
    'title': 'fixture',
    'viword': 'fixture',
    'level': 'PERSONAL',
    'custom_deck_id': 'Case'
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting(null);
    UserScope.instance.selectForTesting('review-test');
    service = FlashcardProgressService();
  });

  Future<void> remember(String deck) => service.recordStudyResponse(
      word: word,
      deckId: deck,
      totalCards: 2,
      cardIndex: 0,
      isMastered: true,
      studyMode: deck != 'SM2_REVIEW',
      completesSession: false);

  Future<void> check(String deck, int count, int days) async {
    final stat = (await service.getCardStats(deck))[word.id]!;
    expect(stat.correctCount, count);
    expect(stat.masteryLevel, count);
    expect(stat.nextReviewDue, stat.lastReviewedAt!.add(Duration(days: days)));
  }

  Future<void> makeDue(String deck) async {
    final stats = await service.getCardStats(deck);
    final stat = stats[word.id]!;
    const elapsed = Duration(days: 4);
    stats[word.id] = stat.copyWith(
        lastReviewedAt: stat.lastReviewedAt!.subtract(elapsed),
        nextReviewDue: stat.nextReviewDue!.subtract(elapsed));
    await service.saveCardStats(deck, stats);
  }

  Future<FlashcardDueSummary> summary() =>
      service.getGlobalDueFlashcardsSummary(groupedWords: {
        'PERSONAL': [word],
        'Case': [word]
      });

  test('two Remember responses advance once and day four opens one card',
      () async {
    await remember('PERSONAL');
    for (final deck in ['Case', 'PERSONAL']) {
      await check(deck, 1, 1);
    }
    await remember('PERSONAL');
    for (final deck in ['Case', 'PERSONAL']) {
      await check(deck, 2, 3);
      await makeDue(deck);
    }
    expect((await service.getGlobalDueFlashcardsSummary()).totalDueCount, 1);
    final due = await summary();
    expect(due.periodicDueCount, 1);
    expect(due.dueWords.map((w) => w.id), [417]);
  });

  test('custom-only history creates a fresh PERSONAL row', () async {
    await service.updateCardAnswer('Case', 417, true);
    await remember('PERSONAL');
    await check('Case', 2, 3);
    await check('PERSONAL', 1, 1);
  });

  test('case aliases share stats while preserving legacy mastered lists',
      () async {
    await remember('case');
    await check('Case', 1, 1);
    for (final deck in ['Case', 'case']) {
      expect(await service.getMasteredWordIds(deck), contains(417));
    }
    expect(await service.getMasteredWordIds('CASE'), isEmpty);
  });

  test('review updates existing decks without a synthetic row', () async {
    await remember('PERSONAL');
    await service.updateCardAnswer('B1', 417, true);
    await remember('SM2_REVIEW');
    for (final deck in ['B1', 'PERSONAL', 'Case']) {
      await check(deck, 2, 3);
    }
    expect(await service.getCardStats('SM2_REVIEW'), isEmpty);
  });

  test('unmastered takes precedence without dropping other periodic cards',
      () async {
    final periodic = EduWord.fromJson({
      'id': 418,
      'title': 'periodic fixture',
      'viword': 'periodic fixture',
      'level': 'A1'
    });
    await service.updateCardAnswer('A1', 417, true);
    await service.updateCardAnswer('A1', 418, true);
    await service.updateCardAnswer('PERSONAL', 417, false);
    await makeDue('A1');
    await makeDue('PERSONAL');
    final stats = await service.getCardStats('A1');
    final stat = stats[418]!;
    stats[418] = stat.copyWith(
        lastReviewedAt: stat.lastReviewedAt!.subtract(const Duration(days: 2)),
        nextReviewDue: stat.nextReviewDue!.subtract(const Duration(days: 2)));
    await service.saveCardStats('A1', stats);

    final badge = await service.getGlobalDueFlashcardsSummary();
    final due = await service.getGlobalDueFlashcardsSummary(groupedWords: {
      'PERSONAL': [word],
      'A1': [periodic]
    });
    for (final result in [badge, due]) {
      expect(result.totalDueCount, 2);
      expect(result.unmasteredCount, 1);
      expect(result.periodicDueCount, 1);
    }
    expect(due.dueWords.map((w) => w.id), [417, 418]);
  });
}
