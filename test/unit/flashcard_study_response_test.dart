import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';

final word = EduWord.fromJson(
    {'id': 417, 'title': 'fixture', 'viword': 'fixture', 'level': 'A1'});
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting(null);
    UserScope.instance.selectForTesting('study-a');
  });
  Future<void> save(FlashcardProgressService service,
          {bool complete = false}) =>
      service.recordStudyResponse(
          word: word,
          deckId: 'A1',
          totalCards: 2,
          cardIndex: 1,
          isMastered: false,
          studyMode: true,
          completesSession: complete);
  test('one scoped envelope stores self-rating and exact resume index',
      () async {
    final service = FlashcardProgressService();
    await save(service);
    final progress = await service.getDeckProgress('A1');
    expect(progress!.lastStudiedIndex, 1);
    expect(progress.status, DeckStatus.inProgress);
    expect((await service.getCardStats('A1')).keys, contains(417));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), {'user:study-a:private:v1'});
    final data = jsonDecode(prefs.getString('user:study-a:private:v1')!);
    expect(data['ownerId'], 'study-a');
  });
  test('completion awaited and survives new service instance', () async {
    final service = FlashcardProgressService();
    await save(service, complete: true);
    expect((await service.getDeckProgress('A1'))!.isCompleted, isFalse);
    await service.recordStudyResponse(
        word: EduWord.fromJson({
          'id': 418,
          'title': 'Other fixture',
          'viword': 'Fixture',
          'level': 'A1'
        }),
        deckId: 'A1',
        totalCards: 2,
        cardIndex: 0,
        isMastered: false,
        studyMode: true,
        completesSession: true);
    final progress = await FlashcardProgressService().getDeckProgress('A1');
    expect(progress!.isCompleted, isTrue);
  });
  test('A B A does not transfer responses and old service fails closed',
      () async {
    final a = FlashcardProgressService();
    await save(a);
    UserScope.instance.selectForTesting('study-b');
    final b = FlashcardProgressService();
    expect(await b.getDeckProgress('A1'), isNull);
    await expectLater(save(a), throwsA(isA<UserScopeException>()));
    expect(await b.getCardStats('A1'), isEmpty);
    UserScope.instance.selectForTesting('study-a');
    expect(
        (await FlashcardProgressService().getDeckProgress('A1'))!
            .lastStudiedIndex,
        1);
  });
  test('corrupt storage fails without replacing original private envelope',
      () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        'user:study-a:private:v1', 'original corrupt envelope');
    await expectLater(save(FlashcardProgressService()), throwsFormatException);
    expect(prefs.getString('user:study-a:private:v1'),
        'original corrupt envelope');
  });
  test(
      'an exception inside composed transaction rolls all response fields back',
      () async {
    final storage = UserScopedStorage();
    await expectLater(storage.run(() async {
      await save(FlashcardProgressService());
      throw StateError('fixture post-write validation fails');
    }), throwsStateError);
    final service = FlashcardProgressService();
    expect(await service.getDeckProgress('A1'), isNull);
    expect(await service.getCardStats('A1'), isEmpty);
  });
}
