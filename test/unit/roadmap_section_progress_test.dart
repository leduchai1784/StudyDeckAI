import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_translation_repository.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('roadmap-a');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  test('Verified zero differs from an unknown total or unavailable data', () {
    final snapshot = RoadmapProgressSnapshot({
      RoadmapSection.cefr: RoadmapSectionProgress.count(
        RoadmapProgressUnit.deckCards,
        0,
      ),
      RoadmapSection.grammar: RoadmapSectionProgress.count(
        RoadmapProgressUnit.lessons,
        0,
        total: 5,
      ),
    });
    expect(snapshot.sections.length, 9);
    expect(snapshot[RoadmapSection.grammar].fraction, 0);
    expect(snapshot[RoadmapSection.cefr].fraction, isNull);
    expect(
      snapshot[RoadmapSection.listening].state,
      RoadmapProgressState.notTracked,
    );
    expect(snapshot[RoadmapSection.listening].completed, isNull);
  });

  test('Browsing does not count, answering a card twice counts once', () async {
    final cards = FlashcardProgressService();
    final repository = MaterialProgressRepository(
      flashcards: cards,
      loadIpa: false,
    );
    await cards.saveDeckCheckpoint('A1', wordIds: [1, 2], index: 1);
    expect(
      (await repository.loadRoadmapProgress())[RoadmapSection.cefr].completed,
      0,
    );
    final word = EduWord(
      id: 2,
      title: 'Tube',
      viword: 'Ống',
      description: '',
      videscription: '',
      transcription: '',
      example: '',
      level: 'A1',
    );
    for (var i = 0; i < 2; ++i) {
      await cards.recordStudyResponse(
        word: word,
        deckId: 'A1',
        totalCards: 2,
        cardIndex: 1,
        isMastered: false,
        studyMode: true,
        completesSession: false,
      );
    }
    final snapshot = await repository.loadRoadmapProgress();
    expect(snapshot[RoadmapSection.cefr].completed, 1);
    // Seen decks are not the entire CEFR catalog.
    expect(snapshot[RoadmapSection.cefr].fraction, isNull);
    expect(snapshot[RoadmapSection.ielts].completed, 0);
  });

  test(
    'Counts sentences per exercise; does not carry over to another owner',
    () async {
      final writer = WritingTranslationRepository.instance;
      await writer.markSentenceCompleted('buoc1-a', 0);
      await writer.markSentenceCompleted('buoc1-a', 0);
      await writer.markSentenceCompleted('buoc1-b', 0);
      final repository = MaterialProgressRepository(loadIpa: false);
      expect(
        (await repository.loadRoadmapProgress())[RoadmapSection.writing]
            .completed,
        2,
      );
      UserScope.instance.selectForTesting('roadmap-b');
      await expectLater(
        repository.loadRoadmapProgress(),
        throwsA(isA<UserScopeException>()),
      );
      final other = await MaterialProgressRepository(loadIpa: false)
          .loadRoadmapProgress();
      expect(other[RoadmapSection.writing].completed, 0);
    },
  );

  for (final (name, first, second, expected) in [
    ('empty', <String>[], <String>[], 0),
    ('duplicates per exercise', ['0', '0'], ['0'], 2),
    ('malformed only', ['not-an-index'], <String>[], null),
    ('mixed malformed', ['0', '0', 'bad'], ['1'], null),
    ('mixed negative', ['0', '0'], ['1', '-1'], null),
  ]) {
    test('Writing aggregate preserves evidence: $name', () async {
      final key = UserScopedStorage().namespace!;
      final raw = jsonEncode({
        'schemaVersion': 1,
        'ownerId': 'roadmap-a',
        'values': {
          'writing_trans_progress_buoc1-a': first,
          'writing_trans_progress_buoc1-b': second,
        },
      });
      SharedPreferences.setMockInitialValues({key: raw});
      final snapshot = await MaterialProgressRepository(loadIpa: false)
          .loadRoadmapProgress();
      final writing = snapshot[RoadmapSection.writing];
      expect(snapshot[RoadmapSection.cefr].completed, 0);
      expect((await SharedPreferences.getInstance()).getString(key), raw);

      UserScope.instance.selectForTesting('roadmap-b');
      final other = await MaterialProgressRepository(loadIpa: false)
          .loadRoadmapProgress();
      expect(other[RoadmapSection.writing].completed, 0);
      expect(
        writing.state,
        expected == null
            ? RoadmapProgressState.readFailed
            : RoadmapProgressState.countOnly,
      );
      expect(writing.completed, expected);
      expect(writing.fraction, isNull);
    });
  }

  test(
    'Malformed private storage is a read failure, not zero progress',
    () async {
      final key = UserScopedStorage().namespace!;
      SharedPreferences.setMockInitialValues({key: 'invalid'});
      final snapshot = await MaterialProgressRepository(loadIpa: false)
          .loadRoadmapProgress();
      expect(
        snapshot[RoadmapSection.cefr].state,
        RoadmapProgressState.readFailed,
      );
      expect(
        snapshot[RoadmapSection.writing].state,
        RoadmapProgressState.readFailed,
      );
      expect(snapshot[RoadmapSection.writing].fraction, isNull);
    },
  );
}
