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
