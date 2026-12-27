import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_original_completion.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_original_task1.dart';
import 'package:studydeck_ai/features/skills/writing/models/writing_model.dart';

const _key = 'writing.original_completion.v1';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late UserScope scope;
  late WritingOriginalCompletionRepository repository;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    scope = UserScope.forTesting()..selectForTesting('writing-owner-a');
    repository = WritingOriginalCompletionRepository(lease: scope.capture());
  });
  tearDown(() => scope.dispose());

  Future<void> setRaw(String raw) async {
    final storage = UserScopedStorage(scope: scope);
    await storage.run(() async {
      final prefs = await storage.open();
      await prefs.setString(_key, raw);
    });
  }

  Future<String?> readRaw() async {
    final storage = UserScopedStorage(scope: scope);
    return storage.run(() async {
      final prefs = await storage.open();
      return prefs.getString(_key);
    });
  }

  test('local original count excludes punctuation-only tokens', () {
    expect(countOriginalWritingPracticeWords(''), 0);
    expect(countOriginalWritingPracticeWords('... --- !!!'), 0);
    expect(countOriginalWritingPracticeWords("well-known don't 240 Hà"), 4);
  });

  test('manifest reflects every exact authored prompt and no remote image', () {
    expect(currentOriginalWritingPromptFingerprints.length,
        originalWritingTask1Prompts.length);
    expect(originalWritingTask1Prompts.map((p) => p.category).toSet().length, 7);
    expect(currentOriginalWritingPromptFingerprints.values.toSet().length,
        originalWritingTask1Prompts.length);
    for (final prompt in originalWritingTask1Prompts) {
      expect(isCurrentOriginalWritingPrompt(prompt), isTrue);
      expect(currentOriginalWritingPromptFingerprints[prompt.id],
          matches(r'^[a-f0-9]{64}$'));
      expect(isCurrentOriginalWritingPrompt(WritingPrompt.fromJson(prompt.toJson())),
          isFalse);
    }
  });

  test('reject insufficient words, remote and same-ID altered content', () async {
    const original = originalWritingTask1;
    final altered = WritingPrompt(
      id: original.id,
      taskType: original.taskType,
      category: original.category,
      categoryLabel: original.categoryLabel,
      title: original.title,
      promptText: 'An altered prompt.',
      minWords: original.minWords,
      timeMinutes: original.timeMinutes,
      sampleEssayBand8: '',
      originalChart: original.originalChart,
    );
    await expectLater(repository.confirm(original, achievedWords: 149),
        throwsArgumentError);
    await expectLater(repository.confirm(altered, achievedWords: 150),
        throwsArgumentError);
    await expectLater(repository.confirm(WritingPrompt.fromJson(original.toJson()),
        achievedWords: 150), throwsArgumentError);
    expect(await repository.read(), isEmpty);
    expect(await readRaw(), isNull);
  });

  test('explicit completion is atomic, first identity wins, no essay or score',
      () async {
    var now = DateTime.utc(2026, 12, 28, 1);
    final repo = WritingOriginalCompletionRepository(
        lease: scope.capture(), clock: () => now);
    final first = await repo.confirm(originalWritingTask1, achievedWords: 150);
    now = now.add(const Duration(hours: 1));
    final repeated = await repo.confirm(originalWritingTask1, achievedWords: 240);
    expect(repeated.confirmedAt, first.confirmedAt);
    final concurrent = await Future.wait([
      repo.confirm(originalWritingTask1Line, achievedWords: 150),
      repo.confirm(originalWritingTask1Line, achievedWords: 180),
    ]);
    expect(concurrent[0].confirmedAt, concurrent[1].confirmedAt);
    final receipts = await repo.read();
    expect(receipts.length, 2);
    expect(receipts.map((r) => r.promptId).toSet(),
        {originalWritingTask1.id, originalWritingTask1Line.id});
    for (final receipt in receipts) {
      expect(receipt.contentFingerprint,
          currentOriginalWritingPromptFingerprints[receipt.promptId]);
      expect(receipt.confirmedAt.isUtc, isTrue);
    }
    final stored = jsonDecode((await readRaw())!) as List;
    for (final item in stored.cast<Map<String, dynamic>>()) {
      expect(item.keys.toSet(),
          {'origin', 'promptId', 'contentFingerprint', 'confirmedAt'});
      expect(item['origin'], 'original_local_writing_completion_v1');
    }
  });

  test('account switch and logout invalidate old leases; owners stay separate',
      () async {
    final old = repository;
    await old.confirm(originalWritingTask1, achievedWords: 150);
    scope.selectForTesting('writing-owner-b');
    await expectLater(old.read(), throwsA(isA<UserScopeException>()));
    await expectLater(old.confirm(originalWritingTask1Line, achievedWords: 150),
        throwsA(isA<UserScopeException>()));
    final other = WritingOriginalCompletionRepository(lease: scope.capture());
    expect(await other.read(), isEmpty);
    await other.confirm(originalWritingTask1Line, achievedWords: 150);
    scope.selectForTesting('writing-owner-a');
    await expectLater(old.confirm(originalWritingTask1Line, achievedWords: 150),
        throwsA(isA<UserScopeException>()));
    final restored = WritingOriginalCompletionRepository(lease: scope.capture());
    expect((await restored.read()).single.promptId, originalWritingTask1.id);
    scope.selectForTesting(null);
    final guest = WritingOriginalCompletionRepository(lease: scope.capture());
    expect(await guest.read(), isEmpty);
    await expectLater(guest.confirm(originalWritingTask1, achievedWords: 150),
        throwsA(isA<UserScopeException>()));
    scope.selectForTesting('writing-owner-b');
    final restoredB = WritingOriginalCompletionRepository(lease: scope.capture());
    expect((await restoredB.read()).single.promptId, originalWritingTask1Line.id);
  });

  test('strict parsing rejects malformed, duplicate, and extra private fields',
      () async {
    final row = {
      'origin': 'original_local_writing_completion_v1',
      'promptId': originalWritingTask1.id,
      'contentFingerprint':
          currentOriginalWritingPromptFingerprints[originalWritingTask1.id],
      'confirmedAt': '2026-12-28T00:00:00.000Z',
    };
    for (final bad in [
      jsonEncode([row, row]),
      jsonEncode([{...row, 'confirmedAt': '2026-02-31T00:00:00.000Z'}]),
      jsonEncode([{...row, 'contentFingerprint': 'not-a-digest'}]),
      jsonEncode([{...row, 'essay': 'Do not retain essay text.'}]),
      '{}',
    ]) {
      await setRaw(bad);
      await expectLater(repository.read(), throwsFormatException);
      await expectLater(repository.confirm(originalWritingTask1, achievedWords: 150),
          throwsFormatException);
      expect(await readRaw(), bad);
    }
  });

  test('historical content remains distinct and not current', () async {
    final staleFingerprint = List.filled(64, 'a').join();
    final raw = jsonEncode([{
      'origin': 'original_local_writing_completion_v1',
      'promptId': originalWritingTask1.id,
      'contentFingerprint': staleFingerprint,
      'confirmedAt': '2026-12-28T00:00:00.000Z',
    }]);
    await setRaw(raw);
    final historical = (await repository.read()).single;
    expect(historical.contentFingerprint, staleFingerprint);
    expect(historical.contentFingerprint,
        isNot(currentOriginalWritingPromptFingerprints[historical.promptId]));
    await repository.confirm(originalWritingTask1, achievedWords: 150);
    final all = await repository.read();
    expect(all.length, 2);
    final current = all.where((receipt) =>
        currentOriginalWritingPromptFingerprints[receipt.promptId] ==
            receipt.contentFingerprint).toList();
    expect(current.single.promptId, originalWritingTask1.id);
  });
}
