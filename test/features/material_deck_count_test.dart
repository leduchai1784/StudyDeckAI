import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/features/profile/screens/learning_progress_screen.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/features/profile/screens/profile_screen.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/models/user_profile.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'material_roadmap_test.dart' show FixtureRepository;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const stats = 'studydeck_card_stats_v1_A1';
  const row = 'studydeck_deck_progress_v1_B1';
  const title = 'Bộ thẻ đã hoàn tất có đủ dữ liệu';
  final scope = UserScope.instance;
  late FixtureRepository repo;
  late FlashcardProgressService service;
  late UserScopedStorage storage;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    scope.selectForTesting('fixture-a');
    repo = FixtureRepository();
    service = repo.flashcards;
    storage = UserScopedStorage();
  });
  tearDown(() => scope.selectForTesting(null));

  Future<String?> replace(String key, String? value) => storage.run(() async {
        final prefs = await storage.open();
        final before = prefs.getString(key);
        if (value == null) {
          await prefs.remove(key);
        } else {
          await prefs.setString(key, value);
        }
        return before;
      });

  Future<void> check(int? expected) async {
    final prefs = await SharedPreferences.getInstance();
    final before = prefs.getString(storage.namespace!);
    final snapshot = await repo.load();
    expect(snapshot.verifiedCompletedDecks, expected);
    expect(snapshot.withDueCards(2).verifiedCompletedDecks, expected);
    expect(prefs.getString(storage.namespace!), before);
  }

  Future<void> answer() async {
    await service.saveDeckCheckpoint('A1', wordIds: [1], index: 0);
    await service.recordStudyResponse(
        word: EduWord.fromJson({'id': 1, 'level': 'A1', 'title': 'fixture'}),
        deckId: 'A1',
        totalCards: 1,
        cardIndex: 0,
        isMastered: false,
        studyMode: true,
        completesSession: true);
  }

  test('only reviewed content IDs count, separately from saved deck status',
      () async {
    await check(0);
    await service.saveDeckCheckpoint('A1', wordIds: [1], index: 0);
    await check(0);
    await service.saveCardStats('A1', {
      2: CardLearningStat(
          wordId: 2, deckId: 'A1', lastReviewedAt: DateTime.utc(2026))
    });
    await check(0);
    await service.saveCardStats('A1', {
      1: CardLearningStat(
          wordId: 1, deckId: 'A1', lastReviewedAt: DateTime.utc(2026))
    });
    expect(await service.getVerifiedCompletedDeckCount(), 0);
    await check(1);
    await service.recordDeckCompletion('B1', 30);
    await check(null);
    expect((await repo.load()).completedDecks, 1);
  });

  test('invalid review date cannot certify zero, legacy readers stay tolerant',
      () async {
    await service.saveDeckCheckpoint('A1', wordIds: [1], index: 0);
    final stat =
        CardLearningStat(wordId: 1, deckId: 'A1', incorrectCount: 1).toJson();
    await replace(
        stats,
        jsonEncode({
          '1': {...stat, 'last_reviewed_at': 'invalid'}
        }));
    final prefs = await SharedPreferences.getInstance();
    final before = prefs.getString(storage.namespace!);
    expect((await service.getCardStats('A1'))[1]!.lastReviewedAt, isNull);
    expect((await service.getCardStats('A1', strict: true))[1]!.lastReviewedAt,
        isNull);
    await expectLater(
        service.getCardStats('A1', verifyAnswers: true), throwsFormatException);
    await check(null);
    expect(prefs.getString(storage.namespace!), before);
    await replace(stats, jsonEncode({'1': stat}));
    await check(0);
    stat.remove('last_reviewed_at');
    await replace(stats, jsonEncode({'1': stat}));
    await check(0);
    stat['last_reviewed_at'] = DateTime.utc(2026).toIso8601String();
    await replace(stats, jsonEncode({'1': stat}));
    await check(1);
    await replace(stats, jsonEncode({'1': stat, '01': stat}));
    await check(null);
    expect((await service.getCardStats('A1', strict: true)).length, 1);
    await replace(stats, '');
    await check(null);
    expect(await service.getCardStats('A1', strict: true), isEmpty);
  });

  test('legacy 30/30, absent stats and duplicate IDs cannot certify completion',
      () async {
    await service.recordDeckCompletion('A1', 30);
    await check(null);
    await answer();
    await check(1);
    final saved = await replace(stats, null);
    await check(null);
    await replace(stats, saved);
    await service.saveDeckProgress(
        UserDeckProgress(deckId: 'A1', totalCards: 2, contentWordIds: [1, 1]));
    await check(null);
  });

  test('one missing or corrupt sibling cannot publish a partial total',
      () async {
    await answer();
    await service.saveDeckCheckpoint('B1', wordIds: [2], index: 0);
    await check(1);
    final good = await replace(row, null);
    await check(null);
    await replace(row, 'broken');
    await check(null);
    expect((await repo.load()).dueCards, 1);
    await replace(row, good);
    await check(1);
    await replace('studydeck_personal_answers_v1', 'broken');
    await check(null);
  });

  test('private answers count once with or without session aggregates',
      () async {
    await replace('studydeck_custom_flashcards_v1', '[{"id":11}]');
    await replace('studydeck_personal_answers_v1',
        '{"default_personal":{"contentWordIds":[11],"answeredWordIds":[11]}}');
    expect(await service.getDeckProgress('PERSONAL'), isNull);
    expect(await service.completedPersonalDecks(), 1);
    await check(1);
    await service.recordDeckCompletion('PERSONAL', 1);
    await service.recordDeckCompletion('SM2_REVIEW', 1);
    await check(1);
    await answer();
    await check(2);
    await replace('studydeck_personal_answers_v1', 'broken');
    await check(null);
    expect((await repo.load()).completedDecks, 1);
  });

  test('guest, account switch and previous lease', () async {
    await answer();
    await check(1);
    scope.selectForTesting('fixture-b');
    await expectLater(repo.load(), throwsA(isA<UserScopeException>()));
    expect((await FixtureRepository().load()).verifiedCompletedDecks, 0);
    scope.selectForTesting('fixture-a');
    await expectLater(repo.load(), throwsA(isA<UserScopeException>()));
    scope.selectForTesting(null);
    expect((await FixtureRepository().load()).verifiedCompletedDecks, isNull);
  });

  for (final width in [320, 390]) {
    testWidgets('Profile to Roadmap zero, unavailable, retry, switch at $width',
        (tester) async {
      tester.view.physicalSize = Size(width.toDouble(), 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final router = GoRouter(routes: [
        GoRoute(
            path: '/',
            builder: (_, __) => Scaffold(
                body: SingleChildScrollView(
                    child: ProfileFoundation(
                        lease: UserScope.instance.capture(),
                        data: ProfileSnapshot(
                            user: UserProfileModel(name: 'Fixture'),
                            targetBand: null,
                            streak: 0,
                            favoriteCount: 0,
                            activityDays: 0,
                            completedDecks: 0,
                            history: const []))))),
        GoRoute(path: '/profile/progress', builder: (_, __) =>
            LearningProgressScreen(loadProgress: () async => RoadmapProgressSnapshot({}))),
        GoRoute(
            path: '/profile/roadmap',
            builder: (_, __) => MaterialRoadmapScreen(repository: repo)),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
          theme: AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(width == 320 ? 2 : 1.25)),
              child: child!)));
      await tester.pumpAndSettle();
      Future<void> tap(String text) async {
        if (text == 'Lộ trình & học liệu' &&
            find.byType(ProfileFoundation).evaluate().isNotEmpty) {
          final entry = find.text('Tiến độ học tập');
          await tester.ensureVisible(entry);
          await tester.tap(entry);
          await tester.pumpAndSettle();
        }
        final f = find.text(text);
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      Future<void> metric(String value) async {
        final label = find.text(title);
        await tester.ensureVisible(label);
        await tester.pumpAndSettle();
        final column =
            find.ancestor(of: label, matching: find.byType(Column)).first;
        expect(find.descendant(of: column, matching: find.text(value)),
            findsOneWidget);
        expect(tester.takeException(), isNull);
      }

      await tap('Lộ trình & học liệu');
      await metric('0');
      router.pop();
      await tester.pumpAndSettle();
      await answer();
      final saved = await replace(stats, 'broken');
      await tap('Lộ trình & học liệu');
      await metric('Chưa xác định');
      await replace(stats, saved);
      await tap('Thử lại số bộ thẻ');
      await metric('1');
      expect(find.text('Thử lại số bộ thẻ'), findsNothing);
      scope.selectForTesting('fixture-b');
      await tester.pumpAndSettle();
      expect(find.text(title), findsNothing);
    });
  }
}
