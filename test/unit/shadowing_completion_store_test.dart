import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_shadowing_data.dart';
import 'package:studydeck_ai/features/skills/speaking/models/speaking_shadowing_model.dart';
import 'package:studydeck_ai/features/skills/speaking/services/shadowing_completion_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late UserScope scope;
  const exercises = SpeakingShadowingData.allExercises;
  final first = exercises.first;
  final time = DateTime.utc(2026, 12, 27, 12);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    scope = UserScope.forTesting()..selectForTesting('A');
  });
  tearDown(() => scope.dispose());

  Future<int> record(ShadowingCompletionStore store, Set<String> ids,
          {ShadowingExercise? exercise, DateTime? confirmedAt}) =>
      store.recordExercise(exercise: exercise ?? first,
          recordedSentenceIds: ids, confirmedAt: confirmedAt ?? time);

  test('exact source sentence metadata only, first confirmation retained', () async {
    final store = ShadowingCompletionStore(scope: scope);
    final ids = first.sentences.take(2).map((sentence) => sentence.id).toSet();
    expect(await record(store, ids), 2);
    expect(await record(store, ids, confirmedAt: time.add(const Duration(days: 1))), 2);
    final receipts = await store.read();
    expect(receipts.length, 2);
    expect(receipts.map((item) => item.sentenceId).toSet(), ids);
    expect(receipts.every((item) => item.exerciseId == first.id &&
        item.confirmedAtUtc == time), isTrue);
    expect(receipts.first.sourceRelease,
        matches(r'^studydeck\.speaking\.shadowing\.local\.v1@[a-f0-9]{64}$'));
    expect(await store.readCompletedSentenceCount(), 2);
    final coverage = (await store.readVerifiedCurrentCoverage())!;
    expect(coverage.completed, 2);
    final byExercise = (await store.readVerifiedExerciseCoverage())!;
    expect(byExercise[first.id]!.completed, 2);
    expect(byExercise[first.id]!.total, first.sentences.length);
    for (final item in exercises.skip(1)) {
      expect(byExercise[item.id]!.completed, 0);
      expect(byExercise[item.id]!.total, item.sentences.length);
    }
    expect(() => byExercise.clear(), throwsUnsupportedError);
    expect(coverage.total, exercises.fold<int>(0, (sum, item) => sum + item.sentences.length));
    expect(coverage.sourceRelease, receipts.singleWhere((item) => item.sentenceId == first.sentences.first.id).sourceRelease);
    final storage = UserScopedStorage(scope: scope);
    final raw = await storage.run(() async =>
        (await storage.open()).getString(ShadowingCompletionStore.storageKey));
    final value = jsonDecode(raw!) as Map;
    expect((value['receipts'] as List).first.keys, unorderedEquals([
      'sourceRelease', 'exerciseId', 'sentenceId', 'confirmedAtUtc',
    ]));
    expect(raw, isNot(contains(first.sentences.first.englishText)));
  });

  test('unknown sentence, altered actual source and empty set cannot become progress', () async {
    final store = ShadowingCompletionStore(scope: scope);
    final canonical = first.sentences.first;
    final altered = ShadowingExercise(
      id: first.id, title: first.title, topic: first.topic,
      category: first.category, bandTarget: '', description: '',
      sentences: [
        ShadowingSentence(
          id: canonical.id, englishText: 'Substitute text.',
          vietnameseTranslation: '', phonetic: '',
          stressWords: canonical.stressWords,
        ),
        ...first.sentences.skip(1),
      ],
    );
    expect(await record(store, {canonical.id}, exercise: altered), 0);
    expect(await record(store, {'shd_unknown'}), 0);
    expect(await record(store, <String>{}), 0);
    expect(await store.readCompletedSentenceCount(), 0);
    scope.selectForTesting(null);
    final guest = ShadowingCompletionStore(scope: scope);
    expect(await record(guest, {canonical.id}), 0);
    expect(await guest.read(), isEmpty);
    expect(await guest.readVerifiedExerciseCoverage(), isNull);
  });

  test('old owner generation denied, only original owner sees prior progress', () async {
    final old = ShadowingCompletionStore(expectedLease: scope.capture());
    expect(await record(old, {first.sentences.first.id}), 1);
    scope.selectForTesting('B');
    expect(await ShadowingCompletionStore(scope: scope).read(), isEmpty);
    await expectLater(record(old, {first.sentences.last.id}),
        throwsA(isA<UserScopeException>()));
    scope.selectForTesting('A');
    await expectLater(old.read(), throwsA(isA<UserScopeException>()));
    expect(await ShadowingCompletionStore(scope: scope).readCompletedSentenceCount(), 1);
  });

  test('concurrent overlapping recording completion is deduplicated', () async {
    final one = first.sentences.first.id;
    final two = first.sentences.last.id;
    final store = ShadowingCompletionStore(scope: scope);
    final results = await Future.wait([
      record(store, {one}),
      record(store, {one, two}),
    ]);
    expect(results, [1, 2]);
    expect(await store.readCompletedSentenceCount(), 2);
  });

  test('verified zero only for exact current manifest; historical release mismatch is count-only', () async {
    final store = ShadowingCompletionStore(scope: scope);
    final zero = (await store.readVerifiedCurrentCoverage())!;
    expect(zero.completed, 0);
    expect(zero.total, greaterThan(0));
    expect((await store.readVerifiedExerciseCoverage())![first.id]!.completed, 0);
    await record(store, {first.sentences.first.id});
    final storage = UserScopedStorage(scope: scope);
    await storage.run(() async {
      final prefs = await storage.open();
      final value = jsonDecode(prefs.getString(ShadowingCompletionStore.storageKey)!) as Map;
      value['receipts'][0]['sourceRelease'] = 'studydeck.speaking.shadowing.local.v1@${'a' * 64}';
      await prefs.setString(ShadowingCompletionStore.storageKey, jsonEncode(value));
    });
    expect(await store.readCompletedSentenceCount(), 1);
    expect(await store.readVerifiedCurrentCoverage(), isNull);
    expect(await store.readVerifiedExerciseCoverage(), isNull);
  });

  test('malformed/duplicate source receipts fail closed without overwrite', () async {
    final store = ShadowingCompletionStore(scope: scope);
    await record(store, {first.sentences.first.id});
    final storage = UserScopedStorage(scope: scope);
    final raw = await storage.run(() async =>
        (await storage.open()).getString(ShadowingCompletionStore.storageKey));
    final duplicate = jsonEncode({
      'version': 1,
      'receipts': List.filled(2, (jsonDecode(raw!)['receipts'] as List).single),
    });
    await storage.run(() async =>
        (await storage.open()).setString(ShadowingCompletionStore.storageKey, duplicate));
    await expectLater(store.read(), throwsFormatException);
    await expectLater(record(store, {first.sentences.last.id}), throwsFormatException);
    expect(await storage.run(() async =>
        (await storage.open()).getString(ShadowingCompletionStore.storageKey)), duplicate);
  });
}
