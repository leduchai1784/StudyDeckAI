import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('vocab-receipt-a');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  final cases = <String, String>{
    'foreign deck':
        '{"1":{"word_id":1,"deck_id":"B1","last_reviewed_at":"2026-12-25T10:00:00"}}',
    'unparseable timestamp':
        '{"1":{"word_id":1,"deck_id":"A1","last_reviewed_at":"broken"}}',
    'normalized calendar date':
        '{"1":{"word_id":1,"deck_id":"A1","last_reviewed_at":"2026-02-30T10:00:00"}}',
    'alias card key':
        '{"01":{"word_id":1,"deck_id":"A1","last_reviewed_at":"2026-12-25T10:00:00"}}',
    'missing timestamp field':
        '{"1":{"word_id":1,"deck_id":"A1"}}',
  };

  for (final entry in cases.entries) {
    test('${entry.key} cannot become historical learning progress', () async {
      final cards = FlashcardProgressService();
      await cards.saveDeckCheckpoint('A1', wordIds: [1, 2], index: 0);
      await cards.saveDeckCheckpoint('IELTS_FIXTURE', wordIds: [3], index: 0);
      await cards.saveCardStats('IELTS_FIXTURE', {
        3: CardLearningStat(
          wordId: 3,
          deckId: 'IELTS_FIXTURE',
          lastReviewedAt: DateTime.utc(2026, 12, 25),
        ),
      });
      final storage = UserScopedStorage();
      await storage.run(() async {
        final prefs = await storage.open();
        await prefs.setString('studydeck_card_stats_v1_A1', entry.value);
      });
      final prefs = await SharedPreferences.getInstance();
      final before = prefs.getString(storage.namespace!);
      final snapshot = await MaterialProgressRepository(
        flashcards: cards,
        loadIpa: false,
      ).loadRoadmapProgress();
      expect(snapshot[RoadmapSection.cefr].state,
          RoadmapProgressState.readFailed);
      expect(snapshot[RoadmapSection.cefr].completed, isNull);
      expect(snapshot[RoadmapSection.cefr].fraction, isNull);
      expect(snapshot[RoadmapSection.ielts].completed, 1);
      expect(snapshot[RoadmapSection.ielts].fraction, isNull);
      expect(prefs.getString(storage.namespace!), before);
    });
  }

  test('explicit unanswered and actual answered cards remain distinct',
      () async {
    final cards = FlashcardProgressService();
    await cards.saveDeckCheckpoint('A1', wordIds: [1, 2], index: 0);
    await cards.saveCardStats('A1', {
      1: CardLearningStat(wordId: 1, deckId: 'A1'),
      2: CardLearningStat(
        wordId: 2,
        deckId: 'A1',
        lastReviewedAt: DateTime.utc(2026, 12, 25),
      ),
      3: CardLearningStat(
        wordId: 3,
        deckId: 'A1',
        lastReviewedAt: DateTime.utc(2026, 12, 25),
      ),
    });
    final snapshot =
        await MaterialProgressRepository(flashcards: cards, loadIpa: false)
            .loadRoadmapProgress();
    expect(snapshot[RoadmapSection.cefr].completed, 1);
    expect(snapshot[RoadmapSection.cefr].fraction, isNull);
  });
}
