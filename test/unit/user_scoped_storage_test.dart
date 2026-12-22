import 'package:studydeck_ai/features/skills/reading/models/reading_result_model.dart';
import 'package:studydeck_ai/features/skills/reading/services/reading_progress_service.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_translation_repository.dart';

class _DelayedStore extends InMemorySharedPreferencesStore {
  _DelayedStore() : super.empty();

  final pending = <String, Completer<bool>>{};
  final started = <String, Completer<void>>{};

  void hold(String key) {
    pending[key] = Completer<bool>();
    started[key] = Completer<void>();
  }

  @override
  Future<bool> setValue(String type, String key, Object value) async {
    final gate = pending[key];
    if (gate != null) {
      started[key]!.complete();
      if (!await gate.future) return false;
    }
    return super.setValue(type, key, value);
  }

  Future<Map?> envelope(String key) async {
    final raw = (await getAll())[key];
    return raw == null ? null : jsonDecode(raw as String) as Map;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting(null);
    UserScope.instance.selectForTesting('a');
  });

  group('platform commit failures', () {
    late _DelayedStore store;
    late UserScopedStorage a;
    late String key;
    setUp(() {
      final original = SharedPreferencesStorePlatform.instance;
      store = _DelayedStore();
      SharedPreferencesStorePlatform.instance = store;
      addTearDown(() => SharedPreferencesStorePlatform.instance = original);
      a = UserScopedStorage();
      key = 'flutter.${a.namespace}';
    });

    Future<bool> write(UserScopedStorage storage, int cursor) => storage
        .run(() async => (await storage.open()).setInt('cursor', cursor));

    Future<int?> read(UserScopedStorage storage) =>
        storage.run(() async => (await storage.open()).getInt('cursor'));

    for (final throws in [false, true]) {
      test('queued edit excludes rejected progress (throws: $throws)',
          () async {
        await write(a, 2);
        store.hold(key);
        final error = Exception('platform failed');
        final rejected = expectLater(
            write(a, 9), throwsA(throws ? same(error) : isA<StateError>()));
        await store.started[key]!.future;
        final next = UserScopedStorage();
        final queued = next.run(() async {
          final prefs = await next.open();
          expect(prefs.getInt('cursor'), 2);
          await prefs.setBool('benign', true);
        });
        final gate = store.pending.remove(key)!;
        if (throws) {
          gate.completeError(error);
        } else {
          gate.complete(false);
        }
        await rejected;
        await queued;
        expect(await read(a), 2);
        expect(
            await a.run(() async => (await a.open()).getBool('benign')), true);
        expect(await store.envelope(key), {
          'ownerId': 'a',
          'schemaVersion': 1,
          'values': {'cursor': 2, 'benign': true},
        });
      });
    }

    test('failed first write leaves no envelope', () async {
      store.hold(key);
      final rejected = expectLater(write(a, 9), throwsStateError);
      await store.started[key]!.future;
      store.pending.remove(key)!.complete(false);
      await rejected;
      expect(await read(UserScopedStorage()), isNull);
      expect(await store.envelope(key), isNull);
    });

    test('A failure leaves a pending B commit intact', () async {
      await write(a, 2);
      store.hold(key);
      final rejected = expectLater(write(a, 9), throwsStateError);
      await store.started[key]!.future;
      UserScope.instance.selectForTesting('b');
      final b = UserScopedStorage();
      final bKey = 'flutter.${b.namespace}';
      store.hold(bKey);
      final saving = write(b, 5);
      await store.started[bKey]!.future;
      store.pending.remove(key)!.complete(false);
      await rejected;
      store.pending.remove(bKey)!.complete(true);
      await saving;
      expect(await read(b), 5);
      expect((await store.envelope(bKey))!['values'], {'cursor': 5});
      UserScope.instance.selectForTesting('a');
      expect(await read(UserScopedStorage()), 2);
      expect((await store.envelope(key))!['values'], {'cursor': 2});
    });
  });

  test('favorites, SRS, personal decks and history stay with A across A B A',
      () async {
    final a = FlashcardProgressService();
    await a.toggleFavoriteWordId(123);
    await a.updateCardAnswer('A1', 123, true);
    final deck = await a.createCustomDeck(name: 'Private A');
    await a.recordWordProgress('A1', 123, true);
    await a.recordTodayStudyActivity();
    UserScope.instance.selectForTesting('b');
    final b = FlashcardProgressService();
    expect(await b.getFavoriteWordIds(), isEmpty);
    expect(await b.getCardStats('A1'), isEmpty);
    expect((await b.getCustomDecks()).any((d) => d.id == deck.id), isFalse);
    expect(await b.getMasteredWordIds('A1'), isEmpty);
    expect(await b.getActiveStudyDates(), isEmpty);
    await expectLater(
        a.toggleFavoriteWordId(456), throwsA(isA<UserScopeException>()));
    UserScope.instance.selectForTesting('a');
    final restored = FlashcardProgressService();
    expect(await restored.getFavoriteWordIds(), {123});
    expect((await restored.getCardStats('A1')).keys, contains(123));
    expect(
        (await restored.getCustomDecks()).map((d) => d.id), contains(deck.id));
    expect(await restored.getMasteredWordIds('A1'), {123});
    expect(await restored.getActiveStudyDates(), isNotEmpty);
    await expectLater(
        a.getFavoriteWordIds(), throwsA(isA<UserScopeException>()));
  });

  test(
      'reading answers, grammar completion and writing progress do not cross owners',
      () async {
    final reading = ReadingProgressService();
    final writing = WritingTranslationRepository.instance;
    final grammar = RoadmapProgressService();
    await reading.saveTestResult(ReadingTestResult(
      testId: 'stable-content-id',
      testTitle: 'Fixture',
      completedAt: DateTime(2026),
      durationSeconds: 20,
      correctCount: 1,
      totalQuestions: 1,
      bandScore: 0,
      userAnswers: {1: 'private answer'},
    ));
    await writing.markSentenceCompleted('stable-writing-id', 2);
    await grammar.recordLessonCompleted('stable-grammar-id');
    UserScope.instance.selectForTesting('b');
    expect(await ReadingProgressService().getAllResults(), isEmpty);
    expect(
        await WritingTranslationRepository.instance
            .getCompletedSentenceIndices('stable-writing-id'),
        isEmpty);
    expect(await RoadmapProgressService().getAllCompletedLessonIds(), isEmpty);
    await expectLater(
        reading.saveTestResult(ReadingTestResult(
          testId: 'late',
          testTitle: 'Fixture',
          completedAt: DateTime(2026),
          durationSeconds: 0,
          correctCount: 0,
          totalQuestions: 1,
          bandScore: 0,
          userAnswers: {},
        )),
        throwsA(isA<UserScopeException>()));
    UserScope.instance.selectForTesting('a');
    expect(
        (await ReadingProgressService().getLatestResult('stable-content-id'))!
            .userAnswers,
        {1: 'private answer'});
    expect(
        await WritingTranslationRepository.instance
            .getCompletedSentenceIndices('stable-writing-id'),
        {2});
    expect(await RoadmapProgressService().getAllCompletedLessonIds(),
        contains('stable-grammar-id'));
  });

  test('late A operation cannot commit after B authenticates', () async {
    final storage = UserScopedStorage();
    final paused = Completer<void>();
    final entered = Completer<void>();
    final work = storage.run(() async {
      final prefs = await storage.open();
      await prefs.setString('history', 'A only');
      entered.complete();
      await paused.future;
    });
    await entered.future;
    UserScope.instance.selectForTesting('b');
    final rejection = expectLater(work, throwsA(isA<UserScopeException>()));
    paused.complete();
    await rejection;
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('user:a:private:v1'), isFalse);
    expect(prefs.containsKey('user:b:private:v1'), isFalse);
  });

  test('concurrent updates serialize without lost favorites', () async {
    final service = FlashcardProgressService();
    await Future.wait(
        List.generate(20, (i) => service.toggleFavoriteWordId(i)));
    expect(await service.getFavoriteWordIds(),
        Set.of(List.generate(20, (i) => i)));
  });

  test('failed multi-key transaction retains source and previous envelope',
      () async {
    final storage = UserScopedStorage();
    await storage.run(() async => (await storage.open()).setInt('progress', 1));
    final prefs = await SharedPreferences.getInstance();
    final before = prefs.getString(storage.namespace!);
    await expectLater(storage.run(() async {
      await (await storage.open()).setInt('progress', 2);
      throw StateError('simulated interrupted operation');
    }), throwsStateError);
    expect(prefs.getString(storage.namespace!), before);
  });

  test(
      'unowned legacy values remain quarantined and unchanged on repeated reads',
      () async {
    SharedPreferences.setMockInitialValues({
      'studydeck_favorite_word_ids_v1': ['999'],
      'writing_trans_progress_lesson': ['2'],
    });
    final service = FlashcardProgressService();
    expect(await service.getFavoriteWordIds(), isEmpty);
    expect(await service.getFavoriteWordIds(), isEmpty);
    expect(
        await WritingTranslationRepository.instance
            .getCompletedSentenceIndices('lesson'),
        isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('studydeck_favorite_word_ids_v1'), ['999']);
    expect(prefs.getStringList('writing_trans_progress_lesson'), ['2']);
  });

  test('corrupt or wrong-owner envelopes fail closed without replacement',
      () async {
    final prefs = await SharedPreferences.getInstance();
    final invalid =
        jsonEncode({'schemaVersion': 1, 'ownerId': 'b', 'values': {}});
    await prefs.setString('user:a:private:v1', invalid);
    await expectLater(FlashcardProgressService().toggleFavoriteWordId(1),
        throwsFormatException);
    expect(prefs.getString('user:a:private:v1'), invalid);
  });

  test(
      'malformed private data never appears in decoder errors and remains preserved',
      () async {
    final prefs = await SharedPreferences.getInstance();
    const raw = '{"private": "PRIVATE_PROFILE_SENTINEL", broken';
    await prefs.setString('user:a:private:v1', raw);
    final logs = <String>[];
    await runZoned(() async {
      try {
        await FlashcardProgressService().getFavoriteWordIds();
        fail('Malformed data must fail closed');
      } on FormatException catch (error) {
        expect(error.toString(), isNot(contains('PRIVATE_PROFILE_SENTINEL')));
      }
    },
        zoneSpecification:
            ZoneSpecification(print: (_, __, ___, line) => logs.add(line)));
    expect(logs, isEmpty);
    expect(prefs.getString('user:a:private:v1'), raw);
  });

  test('guest reads no private history and cannot write progress', () async {
    UserScope.instance.selectForTesting(null);
    final service = FlashcardProgressService();
    expect(await service.getFavoriteWordIds(), isEmpty);
    expect(await service.getCustomDecks(), isEmpty);
    await expectLater(
        service.toggleFavoriteWordId(1), throwsA(isA<UserScopeException>()));
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
  });

  test('new account has no invented personal word, progress or streak',
      () async {
    final service = FlashcardProgressService();
    expect(await service.getCustomWords(), isEmpty);
    expect(await service.getOverallLearningProgress(), 0);
    expect(await service.getStreakDays(), 0);
  });
}
