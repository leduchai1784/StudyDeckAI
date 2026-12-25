import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('history-a');
  });
  test(
      'All-deck history sorts actual records without writing or crossing accounts',
      () async {
    final service = FlashcardProgressService();
    for (final entry in [
      ('A1', 'older', DateTime.utc(2026, 12, 1)),
      ('B2', 'newer', DateTime.utc(2026, 12, 2))
    ]) {
      await service.recordQuizResult(QuizSession(
          id: entry.$2,
          deckId: entry.$1,
          totalQuestions: 5,
          correctAnswers: 3,
          score: 60,
          completedAt: entry.$3));
    }
    final prefs = await SharedPreferences.getInstance();
    final before = {for (final key in prefs.getKeys()) key: prefs.get(key)};
    expect((await service.getAllQuizSessions()).map((s) => s.id),
        ['newer', 'older']);
    expect({for (final key in prefs.getKeys()) key: prefs.get(key)}, before);
    UserScope.instance.selectForTesting('history-b');
    expect(await FlashcardProgressService().getAllQuizSessions(), isEmpty);
    await expectLater(
        service.getAllQuizSessions(), throwsA(isA<UserScopeException>()));
  });
  test('Malformed historical date is an error, never replaced with today',
      () async {
    final storage = UserScopedStorage();
    await storage.run(() async => (await storage.open()).setString(
        'studydeck_quiz_results_v1_A1',
        jsonEncode([
          {
            'id': 'bad',
            'deck_id': 'A1',
            'total_questions': 3,
            'correct_answers': 1,
            'score': 33.3,
            'completed_at': 'invalid'
          }
        ])));
    await expectLater(
        FlashcardProgressService().getAllQuizSessions(), throwsFormatException);
  });
  Map<String, Object> row({
    String id = 'same',
    String deck = 'A1',
    int total = 3,
    int correct = 1,
    double score = 33.3,
    String completedAt = '2026-12-01T00:00:00Z',
  }) =>
      {
        'id': id,
        'deck_id': deck,
        'total_questions': total,
        'correct_answers': correct,
        'score': score,
        'completed_at': completedAt,
      };
  Future<String> saveRows(
      String deck, List<Map<String, Object>> rows) async {
    final storage = UserScopedStorage();
    final raw = jsonEncode(rows);
    await storage.run(() async => (await storage.open())
        .setString('studydeck_quiz_results_v1_$deck', raw));
    return raw;
  }

  Future<String?> readRows(String deck) {
    final storage = UserScopedStorage();
    return storage.run(() async => (await storage.open())
        .getString('studydeck_quiz_results_v1_$deck'));
  }

  test('Exact and compatible rounded scores are returned unchanged', () async {
    final raw = await saveRows('A1', [
      row(id: 'exact', score: 100 / 3),
      row(id: 'rounded-tenth', correct: 2, score: 66.7),
      row(id: 'rounded-whole', score: 33),
    ]);
    final history = await FlashcardProgressService().getAllQuizSessions();
    expect({for (final s in history) s.id: s.score},
        {'exact': 100 / 3, 'rounded-tenth': 66.7, 'rounded-whole': 33});
    expect(await readRows('A1'), raw);
  });

  test('Contradictory score fails closed without touching receipt bytes',
      () async {
    final raw = await saveRows('A1', [
      row(id: 'valid'),
      row(id: 'contradictory', total: 10, correct: 8, score: 45),
    ]);
    await expectLater(
        FlashcardProgressService().getAllQuizSessions(), throwsFormatException);
    expect(await readRows('A1'), raw);
  });

  test('Identical repeated attempt is one result, distinct deck is separate',
      () async {
    final rawA = await saveRows('A1', [row(), row()]);
    final rawB = await saveRows('B2', [
      row(deck: 'B2', completedAt: '2026-12-02T00:00:00Z'),
    ]);
    final history = await FlashcardProgressService().getAllQuizSessions();
    expect(history.map((s) => (s.deckId, s.id)),
        [('B2', 'same'), ('A1', 'same')]);
    expect(await readRows('A1'), rawA);
    expect(await readRows('B2'), rawB);
  });

  test('Conflicting same-deck session IDs cannot select arbitrary detail',
      () async {
    final raw = await saveRows('A1', [
      row(),
      row(correct: 2, score: 66.7),
    ]);
    await expectLater(
        FlashcardProgressService().getAllQuizSessions(), throwsFormatException);
    expect(await readRows('A1'), raw);
  });

  test('Blank attempt or deck identity is not treated as a saved result',
      () async {
    for (final (deck, record) in [
      ('A1', row(id: ' ')),
      (' ', row(deck: ' ')),
    ]) {
      final raw = await saveRows(deck, [record]);
      await expectLater(FlashcardProgressService().getAllQuizSessions(),
          throwsFormatException);
      expect(await readRows(deck), raw);
      final storage = UserScopedStorage();
      await storage.run(() async => (await storage.open())
          .remove('studydeck_quiz_results_v1_$deck'));
    }
  });

  test('Favorite removal is idempotent and preserves other saved IDs',
      () async {
    final service = FlashcardProgressService();
    await service.toggleFavoriteWordId(7);
    await service.toggleFavoriteWordId(8);
    await Future.wait(
        [service.removeFavoriteWordId(7), service.removeFavoriteWordId(7)]);
    expect(await service.getFavoriteWordIds(), {8});
  });
}
