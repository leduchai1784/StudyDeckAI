import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_forecast_repository.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_mock_data.dart';
import 'package:studydeck_ai/features/skills/speaking/data/studydeck_speaking_starter_data.dart';
import 'package:studydeck_ai/features/skills/speaking/models/speaking_model.dart';
import 'package:studydeck_ai/features/skills/speaking/services/speaking_completion_store.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/services/completion_profile_repository.dart';

import '../features/speaking_cloud_fixture.dart';

class _SnapshotCountingStore extends SpeakingCompletionStore {
  _SnapshotCountingStore({required UserLease expectedLease, this.afterRead})
      : super(expectedLease: expectedLease);
  final Future<void> Function()? afterRead;
  int reads = 0;

  @override
  Future<List<SpeakingCompletionReceipt>> read() async {
    reads++;
    final snapshot = await super.read();
    await afterRead?.call();
    return snapshot;
  }
}

void main() {
  var sourceFault = 'none';
  void Function()? onSourceResponse;
  useSpeakingFixture(fault: () {
    final hook = onSourceResponse;
    onSourceResponse = null;
    hook?.call();
    return sourceFault;
  });
  setUp(() {
    sourceFault = 'none';
    onSourceResponse = null;
  });

  test('Fresh Profile reference progress is exact on cold app and survives revocation safely', () async {
    SharedPreferences.setMockInitialValues({});
    SpeakingForecastRepository.clearCache();
    final scope = UserScope.forTesting()..selectForTesting('fresh-speaking');
    addTearDown(scope.dispose);
    final lease = scope.capture();
    final repo = CompletionProfileRepository(lease: lease);
    final empty = await repo.readCurrentSpeaking(refreshCatalog: true);
    expect(empty.state, RoadmapProgressState.measured);
    expect(empty.completed, 0);
    expect(empty.total, 576);
    expect(SpeakingForecastRepository.getAllTopics(), isEmpty);
    final store = SpeakingCompletionStore(expectedLease: lease);
    await SpeakingForecastRepository.ensureLoaded();
    final topic = SpeakingForecastRepository.getAllTopics().first;
    expect(await store.record(topic: topic, question: topic.questions.first,
        typed: true, recorded: false,
        confirmedAt: DateTime.now().toUtc().subtract(const Duration(minutes: 1))),
        SpeakingCompletionWrite.saved);
    final storage = UserScopedStorage(scope: scope);
    Future<String?> receiptBytes() => storage.run(() async =>
        (await storage.open()).getString(SpeakingCompletionStore.storageKey));
    final receipts = await receiptBytes();
    expect(receipts, isNotNull);
    // Do not clear the already populated Learning cache: current Profile
    // must not use its former ready source when publication is withdrawn.
    sourceFault = 'unready';
    final revoked = await repo.readCurrentSpeaking(refreshCatalog: true);
    expect(revoked.state, RoadmapProgressState.countOnly);
    expect(revoked.completed, 1);
    expect(revoked.total, isNull);
    expect(SpeakingForecastRepository.getAllTopics(), isNotEmpty);
    expect(await receiptBytes(), receipts);
    sourceFault = 'changed-prompt';
    final revised = await repo.readCurrentSpeaking(refreshCatalog: true);
    expect(revised.state, RoadmapProgressState.countOnly);
    expect(revised.completed, 1);
    expect(revised.total, isNull);
    expect(await receiptBytes(), receipts);
    sourceFault = 'none';
    SpeakingForecastRepository.clearCache();
    final current = await repo.readCurrentSpeaking(refreshCatalog: true);
    expect(current.state, RoadmapProgressState.measured);
    expect(current.completed, 1);
    expect(current.total, 576);
    expect(SpeakingForecastRepository.getAllTopics(), isEmpty);
    onSourceResponse = () {
      scope.selectForTesting('fresh-speaking-other');
      scope.selectForTesting('fresh-speaking');
    };
    await expectLater(repo.readCurrentSpeaking(refreshCatalog: true),
        throwsA(isA<UserScopeException>()));
    expect(onSourceResponse, isNull);
  });

  test('Combined Speaking measured only for two exact current source cohorts',
      () async {
    SharedPreferences.setMockInitialValues({});
    final scope = UserScope.forTesting()..selectForTesting('aggregate-speaking');
    addTearDown(scope.dispose);
    final lease = scope.capture();
    final store = SpeakingCompletionStore(expectedLease: lease);
    await SpeakingForecastRepository.ensureLoaded();
    final forecast = SpeakingForecastRepository.getAllTopics().first;
    final card = SpeakingMockData.rouletteCards.first;
    final roulette = SpeakingTopic(
      id: 'roulette_${card.id}', quarter: '', title: card.topicName,
      titleVi: card.topicName, categoryTag: 'daily_life', bandTarget: '',
      questions: [
        SpeakingQuestion(
          id: card.id, part: card.part, questionText: card.question,
          ideaHints: card.cuePoints, usefulVocab: card.contextualVocab,
          sampleAnswerBand8: card.sampleAnswer,
        ),
      ],
    );
    for (final topic in [forecast, roulette]) {
      expect(await store.record(topic: topic, question: topic.questions.first,
        typed: true, recorded: false, confirmedAt: DateTime.utc(2026, 12, 27)),
        SpeakingCompletionWrite.saved);
    }
    final repo = CompletionProfileRepository(lease: lease);
    final current = await repo.readSpeaking();
    expect(current.overall.state, RoadmapProgressState.measured);
    expect(current.overall.completed, 2);
    expect(current.overall.total, 576 + SpeakingMockData.rouletteCards.length);
    expect(current.forecast, isNull);
    expect(current.roulette, isNull);
    SpeakingForecastRepository.clearCache();
    final unloaded = await repo.readSpeaking();
    expect(unloaded.overall.state, RoadmapProgressState.countOnly);
    expect(unloaded.overall.completed, 2);
    expect(unloaded.overall.total, isNull);
    expect(unloaded.forecast, isNull);
    expect(unloaded.roulette?.completed, 1);
    expect(unloaded.roulette?.total, SpeakingMockData.rouletteCards.length);
  });

  test('Future exact Forecast receipt suppresses only that cohort, valid Roulette remains measured',
      () async {
    SharedPreferences.setMockInitialValues({});
    final scope = UserScope.forTesting()..selectForTesting('future-speaking');
    addTearDown(scope.dispose);
    final lease = scope.capture();
    final store = SpeakingCompletionStore(expectedLease: lease);
    await SpeakingForecastRepository.ensureLoaded();
    final forecast = SpeakingForecastRepository.getAllTopics().first;
    final card = SpeakingMockData.rouletteCards.first;
    final roulette = SpeakingTopic(
      id: 'roulette_${card.id}', quarter: '', title: card.topicName,
      titleVi: card.topicName, categoryTag: 'daily_life', bandTarget: '',
      questions: [
        SpeakingQuestion(
          id: card.id, part: card.part, questionText: card.question,
          ideaHints: card.cuePoints, usefulVocab: card.contextualVocab,
          sampleAnswerBand8: card.sampleAnswer,
        ),
      ],
    );
    expect(await store.record(topic: forecast, question: forecast.questions.first,
      typed: true, recorded: false,
      confirmedAt: DateTime.now().toUtc().add(const Duration(days: 7))),
      SpeakingCompletionWrite.saved);
    expect(await store.record(topic: roulette, question: roulette.questions.first,
      typed: true, recorded: false, confirmedAt: DateTime.utc(2026, 12, 27)),
      SpeakingCompletionWrite.saved);
    final storage = UserScopedStorage(scope: scope);
    Future<String?> raw() => storage.run(() async =>
        (await storage.open()).getString(SpeakingCompletionStore.storageKey));
    final before = await raw();
    final result = await CompletionProfileRepository(lease: lease).readSpeaking();
    expect(result.overall.state, RoadmapProgressState.readFailed);
    expect(result.overall.completed, isNull);
    expect(result.forecast?.state, RoadmapProgressState.readFailed);
    expect(result.forecast?.completed, isNull);
    expect(result.roulette?.state, RoadmapProgressState.measured);
    expect(result.roulette?.completed, 1);
    expect(result.roulette?.total, SpeakingMockData.rouletteCards.length);
    expect(await raw(), before);
  });


  test('Profile cohort projection reads exactly one immutable owner snapshot',
      () async {
    SharedPreferences.setMockInitialValues({});
    final scope = UserScope.forTesting()..selectForTesting('one-speaking-snapshot');
    addTearDown(scope.dispose);
    final lease = scope.capture();
    final writer = SpeakingCompletionStore(expectedLease: lease);
    const starter = StudyDeckSpeakingStarterData.topic;
    final card = SpeakingMockData.rouletteCards.first;
    final roulette = SpeakingTopic(
      id: 'roulette_${card.id}', quarter: '', title: card.topicName,
      titleVi: card.topicName, categoryTag: 'daily_life', bandTarget: '',
      questions: [
        SpeakingQuestion(
          id: card.id, part: card.part, questionText: card.question,
          ideaHints: card.cuePoints, usefulVocab: card.contextualVocab,
          sampleAnswerBand8: card.sampleAnswer,
        ),
      ],
    );
    expect(await writer.record(topic: roulette, question: roulette.questions.first,
      typed: true, recorded: false, confirmedAt: DateTime.utc(2026, 12, 27)),
      SpeakingCompletionWrite.saved);
    final reader = _SnapshotCountingStore(expectedLease: lease, afterRead: () async {
      // A genuine write after the read must not appear only in a second
      // Starter/fallback ledger read of the same Profile projection.
      await writer.record(topic: starter, question: starter.questions.first,
        typed: true, recorded: false, confirmedAt: DateTime.utc(2026, 12, 27));
    });
    final snapshot = await reader.readProfileCoverage();
    expect(reader.reads, 1);
    expect(snapshot.roulette.retainedCount, 1);
    expect(snapshot.roulette.current?.completed, 1);
    expect(snapshot.starter.retainedCount, 0);
    expect(snapshot.starter.current?.completed, 0);
    final next = await writer.readProfileCoverage();
    expect(next.roulette.retainedCount, 1);
    expect(next.starter.retainedCount, 1);
    expect(next.starter.current?.completed, 1);
  });

  test('Profile snapshot invalidated after in-flight account switch and relogin',
      () async {
    SharedPreferences.setMockInitialValues({});
    final scope = UserScope.forTesting()..selectForTesting('snapshot-a');
    addTearDown(scope.dispose);
    final lease = scope.capture();
    final reader = _SnapshotCountingStore(expectedLease: lease, afterRead: () async {
      scope.selectForTesting('snapshot-b');
      scope.selectForTesting('snapshot-a');
    });
    await expectLater(reader.readProfileCoverage(), throwsA(isA<UserScopeException>()));
    expect(reader.reads, 1);
  });

}
