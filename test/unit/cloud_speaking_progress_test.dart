import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_forecast_repository.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_mock_data.dart';
import 'package:studydeck_ai/features/skills/speaking/models/speaking_model.dart';
import 'package:studydeck_ai/features/skills/speaking/services/speaking_completion_store.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/services/completion_profile_repository.dart';

import '../features/speaking_cloud_fixture.dart';

void main() {
  useSpeakingFixture();
  test('Current Forecast excludes retired Roulette', () async {
    SharedPreferences.setMockInitialValues({});
    final scope = UserScope.forTesting()
      ..selectForTesting('aggregate-speaking');
    addTearDown(scope.dispose);
    final lease = scope.capture();
    final store = SpeakingCompletionStore(expectedLease: lease);
    await SpeakingForecastRepository.ensureLoaded();
    final forecast = SpeakingForecastRepository.getAllTopics().first;
    final card = SpeakingMockData.rouletteCards.first;
    final roulette = SpeakingTopic(
      id: 'roulette_${card.id}',
      quarter: '',
      title: card.topicName,
      titleVi: card.topicName,
      categoryTag: 'daily_life',
      bandTarget: '',
      questions: [
        SpeakingQuestion(
          id: card.id,
          part: card.part,
          questionText: card.question,
          ideaHints: card.cuePoints,
          usefulVocab: card.contextualVocab,
          sampleAnswerBand8: card.sampleAnswer,
        ),
      ],
    );
    expect(
        (await CompletionProfileRepository(lease: lease).readCurrentSpeaking())
            .completed,
        0);
    expect(
        await store.record(
            topic: forecast,
            question: forecast.questions.first,
            typed: true,
            recorded: false,
            confirmedAt: DateTime.utc(2026, 12, 27)),
        SpeakingCompletionWrite.saved);
    final repo = CompletionProfileRepository(lease: lease);
    expect((await repo.readCurrentSpeaking()).total, 576);
    expect(
        await store.record(
            topic: roulette,
            question: roulette.questions.first,
            typed: true,
            recorded: false,
            confirmedAt: DateTime.utc(2026, 12, 27)),
        SpeakingCompletionWrite.saved);
    final current = await repo.readCurrentSpeaking();
    expect(current.completed, 1);
    expect(current.total, 576);
    expect((await store.read()).length, 2);
    SpeakingForecastRepository.clearCache();
    final withoutManifest = await repo.readCurrentSpeaking();
    expect(withoutManifest.state, RoadmapProgressState.countOnly);
    expect(withoutManifest.completed, 1);
    expect(withoutManifest.total, isNull);
    expect((await store.read()).length, 2);
    scope.selectForTesting('other-owner');
    await expectLater(
        repo.readCurrentSpeaking(), throwsA(isA<UserScopeException>()));
  });
}
