import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';

const ledgerKey = 'studydeck_active_dates_v1';
const cachedStreakKey = 'studydeck_streak_days_v1';

String localDay(DateTime date) {
  final local = date.toLocal();
  return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
}

Future<void> seedDates(List<String> dates, int cached) async {
  final storage = UserScopedStorage();
  await storage.run(() async {
    final prefs = await storage.open();
    await prefs.setStringList(ledgerKey, dates);
    await prefs.setInt(cachedStreakKey, cached);
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('streak-a');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  test('Yesterday streak stays until a missed day, not lifetime best',
      () async {
    var now = DateTime(2026, 12, 23, 12);
    final progress = FlashcardProgressService(now: () => now);
    await seedDates(['2026-12-21', '2026-12-22'], 17);
    expect(await progress.getStreakDays(), 2);
    expect(await progress.getStudiedDaysForMonth(2026, 12), {21, 22});
    now = DateTime(2026, 12, 24, 12);
    expect(await progress.getStreakDays(), 0);
    expect(await progress.getStudiedDaysForMonth(2026, 12), {21, 22});
    // Reading did not delete valid history or overwrite the legacy cache.
    final storage = UserScopedStorage();
    expect(await storage.run(() async {
      return (await storage.open()).getInt(cachedStreakKey);
    }), 17);
    await progress.recordTodayStudyActivity();
    expect(await progress.getStreakDays(), 1);
    expect(await progress.getActiveStudyDates(),
        {'2026-12-21', '2026-12-22', '2026-12-24'});
    now = DateTime(2026, 12, 25, 12);
    await progress.recordTodayStudyActivity();
    expect(await progress.getStreakDays(), 2);
  });

  test('Civil day streak spans month/year boundary', () {
    final progress = FlashcardProgressService(
      now: () => DateTime(2027, 1, 1, 0, 5),
    );
    expect(progress.calculateRealTimeStreak(
        {'2026-12-30', '2026-12-31', '2027-01-01'}), 3);
    expect(progress.calculateRealTimeStreak(
        {'2026-12-30', '2027-01-01'}), 1);
    expect(progress.calculateRealTimeStreak(
        {'2026-12-30'}), 0);
  });

  test('Cache alone cannot claim a current streak or mark today', () async {
    final now = DateTime(2026, 12, 23, 12);
    await seedDates([], 12);
    final progress = FlashcardProgressService(now: () => now);
    expect(await progress.getStreakDays(), 0);
    expect(await progress.getActiveStudyDates(), isEmpty);
    expect(await progress.getStudiedDaysForMonth(2026, 12), isEmpty);
  });

  test('Browsing a checkpoint is not study; even one review answer is',
      () async {
    final now = DateTime.now();
    final progress = FlashcardProgressService(now: () => now);
    final word = EduWord(
      id: 101,
      title: 'Tube',
      viword: 'Ống',
      description: '',
      videscription: '',
      transcription: '',
      example: '',
      level: 'A1',
    );
    await progress.saveDeckCheckpoint('A1', wordIds: [101, 102], index: 0);
    expect(await progress.getActiveStudyDates(), isEmpty);
    expect(await progress.getStreakDays(), 0);
    await progress.recordStudyResponse(
      word: word,
      deckId: 'A1',
      totalCards: 2,
      cardIndex: 0,
      isMastered: false,
      studyMode: false,
      completesSession: false,
    );
    expect(await progress.getActiveStudyDates(), {localDay(now)});
    expect(await progress.getStreakDays(), 1);
    expect(await progress.getStudiedDaysForMonth(now.year, now.month),
        {now.day});
    expect((await progress.getDeckProgress('A1'))!.status, DeckStatus.notStarted);
  });

  test('Legacy actual card date is local, a newer browsing date is not activity',
      () async {
    final reviewed = DateTime.utc(2026, 12, 31, 23, 30);
    final local = reviewed.toLocal();
    final now = DateTime(local.year, local.month, local.day + 1, 12);
    final progress = FlashcardProgressService(now: () => now);
    await progress.saveDeckProgress(UserDeckProgress(
      deckId: 'A1',
      totalCards: 2,
      status: DeckStatus.inProgress,
      lastStudiedAt: now,
    ));
    await progress.saveCardStats('A1', {
      101: CardLearningStat(
        wordId: 101,
        deckId: 'A1',
        correctCount: 1,
        lastReviewedAt: reviewed,
      ),
    });
    expect(await progress.getActiveStudyDates(), {localDay(reviewed)});
    expect(await progress.getStreakDays(), 1);
    await progress.recordTodayStudyActivity();
    expect(await progress.getActiveStudyDates(),
        {localDay(reviewed), localDay(now)});
    expect(await progress.getStreakDays(), 2);
  });

  test('A second owner cannot inherit the first owner streak or dates',
      () async {
    final now = DateTime(2026, 12, 23, 12);
    final ownerA = FlashcardProgressService(now: () => now);
    await ownerA.recordTodayStudyActivity();
    expect(await ownerA.getStreakDays(), 1);
    UserScope.instance.selectForTesting('streak-b');
    final ownerB = FlashcardProgressService(now: () => now);
    expect(await ownerB.getStreakDays(), 0);
    expect(await ownerB.getActiveStudyDates(), isEmpty);
    await expectLater(ownerA.getStreakDays(),
        throwsA(isA<UserScopeException>()));
    UserScope.instance.selectForTesting('streak-a');
    expect(await FlashcardProgressService(now: () => now).getStreakDays(), 1);
  });
}
