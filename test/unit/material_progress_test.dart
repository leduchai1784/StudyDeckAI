import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/models/material_progress.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';
import 'catalog_flashcard_approval_test.dart' show ApprovedCatalogFixture;

void main() {
  late FlashcardProgressService service;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('progress-owner-a');
    service = FlashcardProgressService();
  });
  tearDown(() => UserScope.instance.selectForTesting(null));
  EduWord word(int id) => EduWord(
      id: id,
      title: 'Fixture $id',
      viword: 'Từ $id',
      description: '',
      videscription: '',
      transcription: '',
      example: '',
      level: 'A1');
  MaterialActivity activity(String id, {String? lesson}) => MaterialActivity(
      id: id.toUpperCase(),
      module: MaterialModule.ielts,
      title: 'Fixture',
      status: MaterialProgressStatus.notStarted,
      deck: UserDeckProgress(
          deckId: id,
          totalCards: 1,
          catalogCollection: 'expandedTopic',
          catalogLessonId: lesson));

  test('Browsing saves stable ID and cursor, never an answer or completion',
      () async {
    await service.saveDeckCheckpoint('A1',
        wordIds: [1, 2, 3], index: 2, title: 'CEFR A1');
    final p = (await service.getDeckProgress('A1'))!;
    expect(p.lastViewedWordId, 3);
    expect(p.lastStudiedIndex, 2);
    expect(p.completedCards, 0);
    expect(p.status, DeckStatus.notStarted);
    expect(await service.getCardStats('A1'), isEmpty);
    final snapshot = await MaterialProgressRepository(loadIpa: false).load();
    expect(snapshot.targetBand, isNull); // Never invent the legacy 6.5 default.
    expect(snapshot.continuing.single.position, 3);
    expect(
        snapshot.modules
            .singleWhere((m) => m.module == MaterialModule.cefr)
            .activities
            .single
            .fraction,
        0);
  });

  test(
      'Answering last card after skipping does not finish all cards; repeats deduplicate',
      () async {
    await service.saveDeckCheckpoint('A1', wordIds: [1, 2, 3], index: 2);
    for (var i = 0; i < 2; ++i) {
      await service.recordStudyResponse(
          word: word(3),
          deckId: 'A1',
          totalCards: 3,
          cardIndex: 2,
          isMastered: false,
          studyMode: true,
          completesSession: true);
    }
    final p = (await service.getDeckProgress('A1'))!;
    expect(p.completedCards, 1);
    expect(p.status, DeckStatus.inProgress);
    expect(p.progress, closeTo(100 / 3, .001));
    final data = await MaterialProgressRepository(loadIpa: false).load();
    expect(data.completedDecks, 0);
    expect(data.reviewedToday, 1);
    expect(data.dueCards, 1);
  });

  test('All explicit responses complete once, independent of correctness',
      () async {
    await service.saveDeckCheckpoint('A1', wordIds: [1, 2], index: 0);
    for (final id in [2, 1]) {
      await service.recordStudyResponse(
          word: word(id),
          deckId: 'A1',
          totalCards: 2,
          cardIndex: id - 1,
          isMastered: false,
          studyMode: true,
          completesSession: id == 2);
    }
    final p = (await service.getDeckProgress('A1'))!;
    expect(p.status, DeckStatus.completed);
    final data = await MaterialProgressRepository(loadIpa: false).load();
    final cefr =
        data.modules.singleWhere((m) => m.module == MaterialModule.cefr);
    expect(cefr.completed, 1);
    expect(cefr.activities.single.status, MaterialProgressStatus.reviewDue);
    expect(data.completedDecks, 1);
    expect(
        data.dueCards, 2); // Due cards remain separate from completed lessons.
  });

  test('Saved due IDs match Home without a checkpoint and reject corruption',
      () async {
    final fixture = ApprovedCatalogFixture();
    addTearDown(fixture.client.dispose);
    final storage = UserScopedStorage();
    // Simulate an older tracked deck whose checkpoint was never saved.
    await storage.run(() async {
      final prefs = await storage.open();
      await prefs.setStringList(
          'studydeck_all_tracked_deck_ids_v1', ['HISTORICAL']);
    });
    final now = DateTime.now();
    await service.saveCardStats('HISTORICAL', {
      1: CardLearningStat(
          wordId: 1, deckId: 'HISTORICAL', incorrectCount: 1),
      2: CardLearningStat(
          wordId: 2, deckId: 'HISTORICAL', incorrectCount: 2),
    });
    await service.saveCardStats('A1', {
      1: CardLearningStat(
          wordId: 1,
          deckId: 'A1',
          lastReviewedAt: now.subtract(const Duration(days: 2)),
          nextReviewDue: now.subtract(const Duration(days: 1))),
      3: CardLearningStat(
          wordId: 3,
          deckId: 'A1',
          lastReviewedAt: now,
          nextReviewDue: now.add(const Duration(days: 1))),
    });
    final repo =
        MaterialProgressRepository(catalog: fixture.catalog, loadIpa: false);
    final summary = await service.getGlobalDueFlashcardsSummary(strict: true);
    expect(summary.orderedIds.toSet(), {1, 2});
    expect((await repo.load()).dueCards, 2);
    expect(await repo.readSavedDueCount(), summary.totalDueCount);
    expect(await service.getAllDeckProgress(), isEmpty);

    // An unreadable deck must not turn the other valid due IDs into a
    // supposedly complete count. No repair or schedule write happens here.
    const key = 'studydeck_card_stats_v1_B2';
    await storage.run(() async => (await storage.open()).setString(key, 'bad'));
    expect((await repo.load()).dueCards, isNull);
    expect(await repo.readSavedDueCount(), isNull);
    expect(await storage.run(() async => (await storage.open()).getString(key)),
        'bad');
    await storage.run(() async => (await storage.open()).remove(key));
    expect(await repo.readSavedDueCount(), 2);
    expect(fixture.requests, isEmpty);

    UserScope.instance.selectForTesting('progress-owner-b');
    await expectLater(
        repo.readSavedDueCount(), throwsA(isA<UserScopeException>()));
    expect(await MaterialProgressRepository(loadIpa: false).readSavedDueCount(),
        0);
  });

  test('Daily interaction identities survive absent checkpoints and deduplicate',
      () async {
    final today = DateTime.now();
    final yesterday = today.subtract(const Duration(days: 1));
    await service.saveCardStats('A1', {
      1: CardLearningStat(wordId: 1, deckId: 'A1', lastReviewedAt: today),
      3: CardLearningStat(wordId: 3, deckId: 'A1', lastReviewedAt: yesterday),
    });
    await service.saveCardStats('deck_fixture', {
      1: CardLearningStat(
          wordId: 1, deckId: 'deck_fixture', lastReviewedAt: today),
      2: CardLearningStat(
          wordId: 2, deckId: 'deck_fixture', lastReviewedAt: today),
    });
    await service.saveCardStats('PERSONAL', {
      2: CardLearningStat(
          wordId: 2, deckId: 'PERSONAL', lastReviewedAt: today),
    });
    await service.saveCardStats('SM2_REVIEW', {
      4: CardLearningStat(
          wordId: 4, deckId: 'SM2_REVIEW', lastReviewedAt: today),
    });
    expect(await service.getAllDeckProgress(), isEmpty);

    final data = await MaterialProgressRepository(loadIpa: false).load();
    expect(data.reviewedToday, 2);
    expect(data.verifiedReviewedToday, 2);
    expect(data.withDueCards(null).verifiedReviewedToday, 2);
  });

  test('Strict daily read counts local day, not due or completed status',
      () async {
    final storage = UserScopedStorage();
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime(2026, 12, 25, 0, 3);
    final reader = FlashcardProgressService(now: () => now);
    expect(await reader.getVerifiedDailyInteractionCount(), 0);
    await service.saveCardStats('A1', {
      1: CardLearningStat(
          wordId: 1, deckId: 'A1', lastReviewedAt: now.toUtc()),
      2: CardLearningStat(
          wordId: 2,
          deckId: 'A1',
          lastReviewedAt: DateTime(2026, 12, 24, 23, 59)),
      3: CardLearningStat(
          wordId: 3, deckId: 'A1', nextReviewDue: now),
      4: CardLearningStat(
          wordId: 4,
          deckId: 'A1',
          lastReviewedAt: DateTime(2026, 12, 26)),
    });
    final offsetStamp = now
        .toUtc()
        .add(const Duration(hours: 7))
        .toIso8601String()
        .replaceFirst('Z', '+07:00');
    await storage.run(() async {
      final values = await storage.open();
      await values.setString('studydeck_card_stats_v1_B1',
          '{"5":{"word_id":5,"deck_id":"B1","last_reviewed_at":"$offsetStamp"}}');
    });
    // A broken completion checkpoint does not prove missing timestamps.
    await storage.run(() async {
      final values = await storage.open();
      await values.setStringList('studydeck_all_tracked_deck_ids_v1', ['A1']);
      await values.setString('studydeck_deck_progress_v1_A1', 'bad');
    });
    final before = prefs.getString(storage.namespace!);
    expect(await reader.getVerifiedDailyInteractionCount(), 2);
    expect(prefs.getString(storage.namespace!), before);
    UserScope.instance.selectForTesting('progress-owner-b');
    await expectLater(reader.getVerifiedDailyInteractionCount(),
        throwsA(isA<UserScopeException>()));
    expect(await FlashcardProgressService().getVerifiedDailyInteractionCount(),
        0);
    UserScope.instance.selectForTesting('progress-owner-a');
    await expectLater(reader.getVerifiedDailyInteractionCount(),
        throwsA(isA<UserScopeException>()));
    expect(
        await FlashcardProgressService(now: () => now)
            .getVerifiedDailyInteractionCount(),
        2);
    UserScope.instance.selectForTesting(null);
    expect(await FlashcardProgressService().getVerifiedDailyInteractionCount(),
        isNull);
  });

  test('Malformed sibling stat makes daily count unavailable, never partial',
      () async {
    final storage = UserScopedStorage();
    final prefs = await SharedPreferences.getInstance();
    final today = DateTime.now();
    await service.saveCardStats('A1', {
      1: CardLearningStat(wordId: 1, deckId: 'A1', lastReviewedAt: today),
    });
    const key = 'studydeck_card_stats_v1_B1';
    final stamp = today.toIso8601String();
    for (final broken in [
      '',
      'bad',
      '[]',
      '{"2":{"word_id":2,"deck_id":"B1","last_reviewed_at":"broken"}}',
      '{"2":{"word_id":2,"deck_id":"B1","last_reviewed_at":"2026-02-30T12:00:00"}}',
      '{"2":{"word_id":2,"deck_id":"B1","last_reviewed_at":"2026-12-25T24:00:00"}}',
      '{"2":{"word_id":2,"deck_id":"B1"}}',
      '{"2":{"word_id":3,"deck_id":"B1","last_reviewed_at":"$stamp"}}',
      '{"2":{"word_id":2,"deck_id":"A2","last_reviewed_at":"$stamp"}}',
      '{"02":{"word_id":2,"deck_id":"B1","last_reviewed_at":"$stamp"}}',
    ]) {
      await storage.run(() async => (await storage.open()).setString(key, broken));
      final before = prefs.getString(storage.namespace!);
      expect(await service.getVerifiedDailyInteractionCount(), isNull);
      final data = await MaterialProgressRepository(loadIpa: false).load();
      expect(data.verifiedReviewedToday, isNull);
      expect(data.withDueCards(0).verifiedReviewedToday, isNull);
      expect(prefs.getString(storage.namespace!), before);
    }
    await storage.run(() async => (await storage.open()).setInt(key, 7));
    final before = prefs.getString(storage.namespace!);
    expect(await service.getVerifiedDailyInteractionCount(), isNull);
    expect(prefs.getString(storage.namespace!), before);
    await storage.run(() async => (await storage.open()).setString(key, '{}'));
    expect(await service.getVerifiedDailyInteractionCount(), 1);
    final data = await MaterialProgressRepository(loadIpa: false).load();
    expect(data.verifiedReviewedToday, 1);
  });

  test('Legacy max-index counter stays unknown until content IDs are linked',
      () async {
    await service.saveDeckProgress(UserDeckProgress(
        deckId: 'A1',
        totalCards: 30,
        completedCards: 30,
        progress: 100,
        status: DeckStatus.completed));
    final data = await MaterialProgressRepository(loadIpa: false).load();
    final a = data.modules
        .singleWhere((m) => m.module == MaterialModule.cefr)
        .activities
        .single;
    expect(a.done, isNull);
    expect(a.fraction, isNull);
    expect(a.status, MaterialProgressStatus.unavailable);
    expect(data.completedDecks, 0);
    expect((await service.getDeckProgress('A1'))!.completedCards,
        30); // Preserve original.
  });

  test(
      'Repository reads no catalog payloads to compute tracked progress and blocks switched lease',
      () async {
    final fixture = ApprovedCatalogFixture();
    addTearDown(fixture.client.dispose);
    await service.saveDeckCheckpoint('environment',
        wordIds: [2],
        index: 0,
        catalogCollection: 'expandedTopic',
        catalogLessonId: 'lesson-expanded_topic');
    final repo =
        MaterialProgressRepository(catalog: fixture.catalog, loadIpa: false);
    final data = await repo.load();
    expect(
        data.modules
            .singleWhere((m) => m.module == MaterialModule.ielts)
            .activities,
        hasLength(1));
    expect(fixture.requests, isEmpty);
    UserScope.instance.selectForTesting('progress-owner-b');
    await expectLater(repo.load(), throwsA(isA<UserScopeException>()));
    expect((await MaterialProgressRepository(loadIpa: false).load()).continuing,
        isEmpty);
  });

  test(
      'Selected content is checked through current approval gate; revocation blocks resume',
      () async {
    final fixture = ApprovedCatalogFixture();
    addTearDown(fixture.client.dispose);
    final repo =
        MaterialProgressRepository(catalog: fixture.catalog, loadIpa: false);
    final a = activity('environment', lesson: 'lesson-expanded_topic');
    expect((await repo.vocabularyTopic(a))['catalog_preview'], false);
    fixture.status = 'rejected';
    await expectLater(repo.vocabularyTopic(a), throwsFormatException);
    await expectLater(
        repo.vocabularyTopic(
            activity('different', lesson: 'lesson-expanded_topic')),
        throwsFormatException);
    await expectLater(
        repo.vocabularyTopic(activity('environment')), throwsFormatException);
  });
}
