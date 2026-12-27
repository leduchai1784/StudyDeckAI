import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_forecast_repository.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_mock_data.dart';
import 'package:studydeck_ai/features/skills/speaking/data/studydeck_speaking_starter_data.dart';
import 'package:studydeck_ai/features/skills/speaking/models/speaking_model.dart';
import 'package:studydeck_ai/features/skills/speaking/services/speaking_completion_store.dart';

import '../features/speaking_cloud_fixture.dart';

SpeakingTopic rouletteTopic(int index, {bool altered = false}) {
  final card = SpeakingMockData.rouletteCards[index];
  return SpeakingTopic(
    id: 'roulette_${card.id}',
    quarter: '',
    title: card.topicName,
    titleVi: card.topicName,
    categoryTag: 'daily_life',
    bandTarget: 'Tham khảo',
    questions: [
      SpeakingQuestion(
        id: card.id,
        part: card.part,
        questionText: altered ? 'Untrusted substitute question.' : card.question,
        ideaHints: card.cuePoints,
        usefulVocab: card.contextualVocab,
        sampleAnswerBand8: card.sampleAnswer,
      ),
    ],
  );
}

void main() {
  useSpeakingFixture();
  late UserScope scope;
  final firstTime = DateTime.utc(2026, 12, 27, 12, 30);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    scope = UserScope.forTesting()..selectForTesting('A');
  });
  tearDown(() => scope.dispose());

  Future<SpeakingCompletionWrite> record(
    SpeakingCompletionStore store,
    SpeakingTopic topic, {
    bool typed = true,
    bool recorded = false,
    DateTime? confirmedAt,
  }) =>
      store.record(
        topic: topic,
        question: topic.questions.first,
        typed: typed,
        recorded: recorded,
        confirmedAt: confirmedAt ?? firstTime,
      );

  test('exact active Roulette prompt, immutable first receipt, no answer/media/score stored',
      () async {
    final store = SpeakingCompletionStore(scope: scope);
    final topic = rouletteTopic(0);
    expect(await record(store, topic), SpeakingCompletionWrite.saved);
    expect(await record(store, topic, typed: false, recorded: true,
        confirmedAt: firstTime.add(const Duration(days: 1))),
        SpeakingCompletionWrite.alreadySaved);
    final receipts = await store.read();
    expect(receipts.single.topicId, topic.id);
    expect(receipts.single.promptId, topic.questions.single.id);
    expect(receipts.single.part, SpeakingPart.part1);
    expect(receipts.single.confirmedAtUtc, firstTime);
    expect(receipts.single.kind, SpeakingCompletionKind.typed);
    expect(receipts.single.sourceRelease,
        matches(r'^studydeck\.speaking\.roulette\.local\.v1@[a-f0-9]{64}$'));
    expect(await store.readCompletedPromptCount(), 1);
    expect(() => receipts.clear(), throwsUnsupportedError);
    final storage = UserScopedStorage(scope: scope);
    final raw = await storage.run(() async =>
        (await storage.open()).getString(SpeakingCompletionStore.storageKey));
    final value = jsonDecode(raw!) as Map;
    expect(value.keys, unorderedEquals(['version', 'receipts']));
    expect((value['receipts'] as List).single.keys, unorderedEquals([
      'sourceRelease', 'topicId', 'promptId', 'part', 'confirmedAtUtc', 'kind',
    ]));
    expect(raw, isNot(contains(topic.questions.single.questionText)));
    expect(raw, isNot(contains(topic.questions.single.sampleAnswerBand8)));
  });

  test('actual forecast Part 2 and Part 3 have separate canonical prompt identities',
      () async {
    await SpeakingForecastRepository.ensureLoaded();
    final topic = SpeakingForecastRepository.getAllTopics()
        .firstWhere((topic) => topic.partNumber == 2 && topic.questions.length > 1);
    final store = SpeakingCompletionStore(scope: scope);
    final cue = topic.questions.first;
    final discussion = topic.questions[1];
    expect(cue.part, SpeakingPart.part2);
    expect(discussion.part, SpeakingPart.part3);
    for (final question in [cue, discussion]) {
      expect(await store.record(topic: topic, question: question,
          typed: true, recorded: true, confirmedAt: firstTime),
          SpeakingCompletionWrite.saved);
    }
    final receipts = await store.read();
    expect(receipts.map((receipt) => receipt.promptId), [cue.id, discussion.id]);
    expect(receipts.map((receipt) => receipt.part), [
      SpeakingPart.part2, SpeakingPart.part3,
    ]);
    expect(receipts.map((receipt) => receipt.sourceRelease).toSet(), hasLength(1));
    expect(receipts.first.sourceRelease,
        matches(r'^studydeck\.catalog\.v1\.speaking_forecast@[a-f0-9]{64}$'));
    expect(receipts.every((receipt) =>
        receipt.kind == SpeakingCompletionKind.typedAndRecorded), isTrue);
    final perTopic = (await store.readVerifiedForecastTopicCoverage())!;
    final measured = perTopic[topic.id]!;
    expect(measured.completed, 2);
    expect(measured.total, topic.questions.length);
    expect(measured.byPart[SpeakingPart.part2]!.completed, 1);
    expect(measured.byPart[SpeakingPart.part2]!.total, 1);
    expect(measured.byPart[SpeakingPart.part3]!.completed, 1);
    expect(measured.byPart[SpeakingPart.part3]!.total, topic.questions.length - 1);
    final other = SpeakingForecastRepository.getAllTopics().firstWhere((item) => item.id != topic.id);
    expect(perTopic[other.id]!.completed, 0);
    expect(perTopic[other.id]!.total, other.questions.length);
    expect(() => perTopic.clear(), throwsUnsupportedError);
  });

  test('verified source intersection: no Forecast fetch; exact Roulette and loaded Forecast denominators', () async {
    SpeakingForecastRepository.clearCache();
    final store = SpeakingCompletionStore(scope: scope);
    final initial = await store.readVerifiedCurrentCoverage();
    expect(initial.forecast, isNull);
    expect(initial.roulette!.completed, 0);
    expect(initial.roulette!.total, SpeakingMockData.rouletteCards.length);
    expect(await store.readVerifiedRoulettePromptIds(), isEmpty);
    expect(await record(store, rouletteTopic(0)), SpeakingCompletionWrite.saved);
    await SpeakingForecastRepository.ensureLoaded();
    final topic = SpeakingForecastRepository.getAllTopics().first;
    expect(await record(store, topic), SpeakingCompletionWrite.saved);
    final coverage = await store.readVerifiedCurrentCoverage();
    expect(coverage.forecast!.completed, 1);
    expect(coverage.forecast!.total, 576);
    expect(coverage.roulette!.completed, 1);
    expect(await store.readVerifiedRoulettePromptIds(), {rouletteTopic(0).questions.single.id});
    expect(coverage.roulette!.total, SpeakingMockData.rouletteCards.length);
    SpeakingForecastRepository.clearCache();
    final unloaded = await store.readVerifiedCurrentCoverage();
    expect(unloaded.forecast, isNull);
    expect(await store.readVerifiedForecastTopicCoverage(), isNull);
    expect(unloaded.roulette!.completed, 1);
    expect(await store.readCompletedPromptCount(), 2);
  });

  test('historical release or unknown current identity mismatch is count-only, not false current zero', () async {
    final store = SpeakingCompletionStore(scope: scope);
    await record(store, rouletteTopic(0));
    final storage = UserScopedStorage(scope: scope);
    final original = await storage.run(() async =>
        (await storage.open()).getString(SpeakingCompletionStore.storageKey));
    for (final tamper in [false, true]) {
      final data = jsonDecode(original!) as Map;
      final receipt = data['receipts'][0] as Map;
      if (tamper) {
        receipt['topicId'] = 'roulette_roulette_99';
        receipt['promptId'] = 'roulette_99';
      } else {
        receipt['sourceRelease'] = 'studydeck.speaking.roulette.local.v1@${'a' * 64}';
      }
      await storage.run(() async => (await storage.open()).setString(
          SpeakingCompletionStore.storageKey, jsonEncode(data)));
      expect(await store.readCompletedPromptCount(), 1);
      expect((await store.readVerifiedCurrentCoverage()).roulette, isNull);
      expect(await store.readVerifiedRoulettePromptIds(), isNull);
    }
  });

  test('original StudyDeck starter receipt is separate from legacy coverage and count', () async {
    final store = SpeakingCompletionStore(scope: scope);
    final legacy = rouletteTopic(0);
    await record(store, legacy);
    final previous = (await store.read()).single;
    const starter = StudyDeckSpeakingStarterData.topic;
    expect((await store.readVerifiedStarterCoverage())!.total, 3);
    expect((await store.readVerifiedStarterCoverage())!.completed, 0);
    final prompt = starter.questions.first;
    expect(await store.record(topic: starter, question: prompt,
        typed: true, recorded: false, confirmedAt: firstTime),
        SpeakingCompletionWrite.saved);
    expect(await store.record(topic: starter, question: prompt,
        typed: true, recorded: false, confirmedAt: firstTime.add(const Duration(days: 1))),
        SpeakingCompletionWrite.alreadySaved);
    final receipts = await store.read();
    expect(receipts.length, 2);
    expect(receipts.first.sourceRelease, previous.sourceRelease);
    expect(receipts.last.sourceRelease,
        matches(r'^studydeck\.speaking\.starter\.authored_us\.v1@[a-f0-9]{64}$'));
    expect(receipts.last.confirmedAtUtc, firstTime);
    expect(await store.readCompletedPromptCount(), 1);
    expect(await store.readLegacyCompletedPromptCount(), 1);
    expect(await store.readStarterCompletedPromptCount(), 1);
    expect((await store.readVerifiedCurrentCoverage()).roulette!.completed, 1);
    expect((await store.readVerifiedCurrentCoverage()).roulette!.total, 4);
    expect((await store.readVerifiedStarterCoverage())!.completed, 1);
    final altered = SpeakingQuestion(id: prompt.id, part: prompt.part,
        questionText: 'Altered reference?', ideaHints: [], usefulVocab: [], sampleAnswerBand8: '');
    expect(await store.record(topic: starter, question: altered,
        typed: true, recorded: false, confirmedAt: firstTime),
        SpeakingCompletionWrite.untracked);
    scope.selectForTesting('B');
    final other = SpeakingCompletionStore(scope: scope);
    expect((await other.readVerifiedStarterCoverage())!.completed, 0);
    scope.selectForTesting(null);
    expect(await SpeakingCompletionStore(scope: scope).readVerifiedStarterCoverage(), isNull);
  });

  test('unknown or altered prompt, no response and guest cannot write', () async {
    final store = SpeakingCompletionStore(scope: scope);
    expect(await record(store, rouletteTopic(0, altered: true)),
        SpeakingCompletionWrite.untracked);
    expect(await record(store, rouletteTopic(0), typed: false),
        SpeakingCompletionWrite.untracked);
    expect(await store.readCompletedPromptCount(), 0);
    scope.selectForTesting(null);
    final guest = SpeakingCompletionStore(scope: scope);
    expect(await record(guest, rouletteTopic(0)), SpeakingCompletionWrite.guest);
    expect(await guest.read(), isEmpty);
    final coverage = await guest.readVerifiedCurrentCoverage();
    expect(coverage.forecast, isNull);
    expect(coverage.roulette, isNull);
    expect(await guest.readVerifiedRoulettePromptIds(), isNull);
    expect(await guest.readVerifiedForecastTopicCoverage(), isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys().where((key) => key.startsWith('user:')), isEmpty);
  });

  test('owner generation isolation, no old response can write to another owner or same-account relogin',
      () async {
    final oldLease = scope.capture();
    final old = SpeakingCompletionStore(expectedLease: oldLease);
    expect(await record(old, rouletteTopic(0)), SpeakingCompletionWrite.saved);
    scope.selectForTesting('B');
    expect(await SpeakingCompletionStore(scope: scope).read(), isEmpty);
    await expectLater(record(old, rouletteTopic(1)), throwsA(isA<UserScopeException>()));
    scope.selectForTesting('A');
    await expectLater(old.read(), throwsA(isA<UserScopeException>()));
    final fresh = SpeakingCompletionStore(scope: scope);
    expect(await fresh.readCompletedPromptCount(), 1);
    expect((await fresh.read()).single.promptId, rouletteTopic(0).questions.first.id);
  });

  test('concurrent entries serialize, repeated confirmation never inflates count',
      () async {
    final store = SpeakingCompletionStore(scope: scope);
    final results = await Future.wait([
      record(store, rouletteTopic(0)),
      record(store, rouletteTopic(0)),
      record(store, rouletteTopic(1), typed: false, recorded: true),
    ]);
    expect(results.where((outcome) => outcome == SpeakingCompletionWrite.saved), hasLength(2));
    expect(results.where((outcome) => outcome == SpeakingCompletionWrite.alreadySaved), hasLength(1));
    expect(await store.readCompletedPromptCount(), 2);
    expect((await store.read()).last.kind, SpeakingCompletionKind.recorded);
  });

  test('corrupt or duplicate receipt denies reads and writes instead of overwriting history',
      () async {
    final store = SpeakingCompletionStore(scope: scope);
    await record(store, rouletteTopic(0));
    final storage = UserScopedStorage(scope: scope);
    late String original;
    await storage.run(() async {
      final prefs = await storage.open();
      original = prefs.getString(SpeakingCompletionStore.storageKey)!;
    });
    final parsed = jsonDecode(original) as Map;
    final duplicate = jsonEncode({
      'version': 1,
      'receipts': List.filled(2, (parsed['receipts'] as List).single),
    });
    for (final invalid in ['not-json', duplicate]) {
      await storage.run(() async =>
          (await storage.open()).setString(SpeakingCompletionStore.storageKey, invalid));
      await expectLater(store.read(), throwsFormatException);
      await expectLater(record(store, rouletteTopic(1)), throwsFormatException);
      expect(await storage.run(() async =>
          (await storage.open()).getString(SpeakingCompletionStore.storageKey)), invalid);
    }
  });
}
