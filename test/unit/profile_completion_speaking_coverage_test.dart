import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_forecast_repository.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_mock_data.dart';
import 'package:studydeck_ai/features/skills/speaking/models/speaking_model.dart';
import 'package:studydeck_ai/features/skills/speaking/services/speaking_completion_store.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/services/completion_profile_repository.dart';

import '../features/speaking_cloud_fixture.dart';

void main() {
  useSpeakingFixture();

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

}
