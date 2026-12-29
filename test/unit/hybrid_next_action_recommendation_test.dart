import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_forecast_repository.dart';
import 'package:studydeck_ai/features/skills/speaking/services/speaking_completion_store.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_catalog_repository.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_task2_completion.dart';
import 'package:studydeck_ai/services/entry_check_recommendation.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/services/hybrid_next_action_ranker.dart';
import 'package:studydeck_ai/services/hybrid_next_action_recommendation.dart';
import 'package:studydeck_ai/services/learning_choice_service.dart';
import 'package:studydeck_ai/services/hybrid_review_ranker.dart';
import 'package:studydeck_ai/services/practice_review_deadline.dart';
import 'package:studydeck_ai/services/recommendation_service.dart';
import 'package:studydeck_ai/services/reference_practice_timebox_service.dart';

import '../features/speaking_cloud_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  useSpeakingFixture();
  late UserScope scope;
  late SupabaseClient client;
  late WritingCatalogRepository catalog;
  late WritingTask2CompletionRepository writing;
  late SpeakingCompletionStore speaking;
  late ReferencePracticeTimeboxService source;
  late HybridNextActionRecommendation service;
  late List<String> texts;
  late bool contextCurrent;
  late int catalogueReads;
  final essay = List.filled(250, 'English').join(' ');

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    scope = UserScope.forTesting()..selectForTesting('next-action-a');
    texts = ['Exact first source.', 'Exact second source.'];
    contextCurrent = true;
    catalogueReads = 0;
    client = SupabaseClient('https://next-action-fixture.invalid', 'test-public',
      httpClient: MockClient((request) async {
        catalogueReads++;
        final Object body = request.url.path.endsWith('/courses') ? [{
          'id': 'fixture',
          'description': jsonEncode({
            'format': 'studydeck.catalog.release.v1', 'state': 'ready',
            'usage': 'reference_study', 'lesson_count': texts.length,
          }),
        }] : [
          for (final (index, prompt) in texts.indexed) {
            'id': 'row-$index',
            'order_index': index,
            'content': jsonEncode({
              'format': 'studydeck.catalog.lesson.v1',
              'kind': 'writing_prompts',
              'external_id': 'task2-fixture-$index',
              'payload': {
                'id': 'task2-fixture-$index', 'taskType': 'task2',
                'category': 'opinion', 'categoryLabel': 'Opinion',
                'title': 'Exact Task 2 $index', 'promptText': prompt,
                'minWords': 250, 'timeMinutes': 40,
                'sampleEssayBand8': '', 'usefulVocab': [],
              },
            }),
          },
        ];
        return http.Response(jsonEncode(body), 200, request: request,
            headers: {'content-type': 'application/json'});
      }));
    catalog = WritingCatalogRepository(client: client);
    writing = WritingTask2CompletionRepository(lease: scope.capture(),
        catalogue: catalog);
    speaking = SpeakingCompletionStore(expectedLease: scope.capture());
    await SpeakingForecastRepository.ensureLoaded();
    source = ReferencePracticeTimeboxService.fixture(scope.capture(),
        routeSpeaking: () async => SpeakingForecastRepository.getAllTopics(),
        freshSpeaking: () async => SpeakingForecastRepository.getAllTopics(),
        routeWriting: catalog.getPrompts, freshWriting: catalog.getFreshPrompts);
    service = HybridNextActionRecommendation(scope.capture(), source: source,
        readSpeaking: () => speaking.readVerifiedForecastTopicCoverage(
            notAfterUtc: DateTime.now().toUtc()),
        readWriting: writing.read,
        validateContext: () async => contextCurrent);
  });
  tearDown(() async {
    scope.dispose();
    await client.dispose();
  });

  Future<EntryCheckRecommendation?> suggest(Set<String> skills) =>
      service.suggest(HybridReviewPreferences(goal: 'Luyện thi IELTS',
          skills: skills), PracticeReviewDeadline(const Duration(seconds: 12)));

  test('new-action score uses confirmation gap, not a score or time estimate',
      () {
    final prefs = HybridReviewPreferences(goal: 'Luyện thi IELTS',
        skills: {'speaking', 'writing'});
    const part = HybridNextActionInput(id: 'speaking', skill: 'speaking',
        completed: 1, total: 2, order: 0);
    const next = HybridNextActionInput(id: 'writing', skill: 'writing',
        completed: 0, total: 1, order: 1);
    expect(HybridNextActionRanker.score(next, prefs),
        greaterThan(HybridNextActionRanker.score(part, prefs)!));
    expect(HybridNextActionRanker.choose([part, next], prefs), 'writing');
    expect(HybridNextActionRanker.choose([next], prefs), isNull);
    expect(HybridNextActionRanker.score(const HybridNextActionInput(
        id: 'complete', skill: 'writing', completed: 1, total: 1, order: 0), prefs),
        isNull);
  });

  test('real exact Task2 receipts advance to next prompt without recording a score',
      () async {
    final first = (await suggest({'writing'}))!;
    expect(first.lesson.id, 'task2-fixture-0');
    expect(first.reason, startsWith('Hybrid'));
    expect(first.reason, contains('0/1'));
    expect(await writing.read(), isEmpty);
    expect(await first.revalidateHybrid!(), isTrue);
    final prompts = await catalog.getPrompts();
    await writing.confirm(prompts.first, essay: essay);
    expect(await first.revalidateHybrid!(), isFalse);
    final second = (await suggest({'writing'}))!;
    expect(second.lesson.id, 'task2-fixture-1');
    expect(second.reason, startsWith('Bài luyện'));
    expect(second.reason, isNot(contains('Hybrid')));
    await writing.confirm(prompts.last, essay: essay);
    expect(await second.revalidateHybrid!(), isFalse);
    expect(await suggest({'writing'}), isNull);
    expect(await writing.read(), hasLength(2));
  });

  test('online alternative is source-bound, no provider on tap, completion changes pin', () async {
    var calls = 0;
    final selector = LearningChoiceService(scope.capture(), enabled: true,
        transport: (input) async {
          calls++;
          expect(input['purpose'], 'recommendation');
          expect(input['candidates'], hasLength(2));
          expect(input.toString(), isNot(contains('task2-fixture')));
          return {'slot': 's1'};
        });
    final prefs = HybridReviewPreferences(goal: 'Luyện thi IELTS', skills: {'writing'});
    final alternate = (await service.suggest(prefs,
        PracticeReviewDeadline(const Duration(seconds: 12)),
        selector: selector, modelConsent: true))!;
    expect(alternate.lesson.id, 'task2-fixture-1');
    expect(alternate.modelChoiceKey, 'writing:task2-fixture-1');
    expect(calls, 1);
    expect(await alternate.revalidateHybrid!(), isTrue);
    final pinned = await service.suggest(prefs,
        PracticeReviewDeadline(const Duration(seconds: 12)),
        pinnedModelChoice: alternate.modelChoiceKey);
    expect(pinned?.lesson.id, alternate.lesson.id);
    expect(calls, 1);
    final prompts = await catalog.getPrompts();
    await writing.confirm(prompts.last, essay: essay);
    expect(await alternate.revalidateHybrid!(), isFalse);
    expect((await suggest({'writing'}))?.lesson.id, 'task2-fixture-0');
    expect(calls, 1);
  });

  test('invalid provider output preserves deterministic recommendation and one candidate bypasses', () async {
    var calls = 0;
    final selector = LearningChoiceService(scope.capture(), enabled: true,
        transport: (_) async { calls++; return {'slot':'forged-id'}; });
    final prefs = HybridReviewPreferences(goal: 'Luyện thi IELTS', skills: {'writing'});
    Future<EntryCheckRecommendation?> online() => service.suggest(prefs,
        PracticeReviewDeadline(const Duration(seconds: 12)),
        selector: selector, modelConsent: true);
    final fallback = await online();
    expect(fallback?.lesson.id, 'task2-fixture-0');
    expect(fallback?.modelChoiceKey, isNull);
    expect(calls, 1);
    final prompts = await catalog.getPrompts();
    await writing.confirm(prompts.first, essay: essay);
    expect((await online())?.lesson.id, 'task2-fixture-1');
    expect(calls, 1);
  });

  test('receipt change during provider call never publishes stale AI choice', () async {
    var calls = 0;
    final prompts = await catalog.getPrompts();
    final selector = LearningChoiceService(scope.capture(), enabled:true,
        transport: (_) async {
          calls++;
          await writing.confirm(prompts.last, essay: essay);
          return {'slot':'s1'};
        });
    final prefs = HybridReviewPreferences(goal: 'Luyện thi IELTS', skills: {'writing'});
    final choice = await service.suggest(prefs,
        PracticeReviewDeadline(const Duration(seconds:12)),
        selector: selector, modelConsent:true);
    expect(choice?.modelChoiceKey, isNull);
    expect(choice?.lesson.id, isNot('task2-fixture-1'));
    expect(calls, 1);
  });

  test('Agent online optional timebox chooses exact second reference, no invented duration', () async {
    var calls = 0;
    final selector = LearningChoiceService(scope.capture(), enabled: true,
        transport: (input) async {
          calls++;
          expect(input['purpose'], 'agent');
          expect(input['remaining_minutes'], 7);
          expect(input.toString(), isNot(contains('task2-fixture')));
          return {'slot':'s1'};
        });
    final choice = (await service.suggestAgentReference(
        explicitSkills: {'writing'}, goal: 'Luyện thi IELTS',
        remainingMinutes: 7, selector: selector, modelConsent: true))!;
    expect(choice.target.id, 'task2-fixture-1');
    expect(choice.target.route, '/writing/practice');
    expect(await choice.revalidate(), isTrue);
    expect(calls, 1);
    contextCurrent = false;
    expect(await choice.revalidate(), isFalse);
    expect(calls, 1);
  });

  test('current Speaking coverage comes from actual confirmed source prompts',
      () async {
    final first = (await suggest({'speaking', 'writing'}))!;
    expect(first.lesson.route, '/speaking/practice');
    expect(first.reason, startsWith('Hybrid'));
    final topic = SpeakingForecastRepository.getTopicById(first.lesson.id)!;
    final before = (await speaking.read()).length;
    expect(await first.revalidateHybrid!(), isTrue);
    for (final question in topic.questions) {
      expect(await speaking.record(topic: topic, question: question,
          typed: true, recorded: false, confirmedAt: DateTime.now().toUtc()),
          SpeakingCompletionWrite.saved);
    }
    expect(await first.revalidateHybrid!(), isFalse);
    final next = (await suggest({'speaking', 'writing'}))!;
    expect(next.lesson.id, isNot(first.lesson.id));
    expect(next.reason, startsWith('Hybrid'));
    expect((await speaking.read()).length, before + topic.questions.length);
    expect(await writing.read(), isEmpty);
  });

  test('future Speaking confirmation never becomes measured current progress',
      () async {
    final topic = SpeakingForecastRepository.getAllTopics().first;
    await speaking.record(topic: topic, question: topic.questions.first,
        typed: true, recorded: false,
        confirmedAt: DateTime.now().toUtc().add(const Duration(days: 1)));
    final next = (await suggest({'speaking', 'writing'}))!;
    expect(next.lesson.route, '/writing/practice');
    expect(next.reason, startsWith('Hybrid'));
    final cold = (await suggest({'speaking'}))!;
    expect(cold.lesson.route, '/speaking/practice');
    expect(cold.reason, contains('khởi đầu'));
    expect(cold.reason, contains('chưa xác định'));
    expect(cold.reason, isNot(contains('0/')));
  });

  test('source changes, preference/priority changes and old owner fail closed',
      () async {
    final first = (await suggest({'writing'}))!;
    texts[0] = 'Changed same-ID current source.';
    expect(await first.revalidateHybrid!(), isFalse);
    // A stale destination cache cannot promote the changed prompt.
    final current = (await suggest({'writing'}))!;
    expect(current.lesson.id, 'task2-fixture-1');
    contextCurrent = false;
    expect(await current.revalidateHybrid!(), isFalse);
    expect(await suggest({'writing'}), isNull);
    contextCurrent = true;
    scope.selectForTesting('next-action-b');
    scope.selectForTesting('next-action-a');
    expect(await current.revalidateHybrid!(), isFalse);
    expect(await suggest({'writing'}), isNull);
  });

  test('unknown history is not zero; hard review and resume retain precedence',
      () async {
    final missing = HybridNextActionRecommendation(scope.capture(),
        source: source, readWriting: () async => throw StateError('missing'),
        validateContext: () async => true);
    final cold = (await missing.suggest(
        HybridReviewPreferences(skills: {'writing'}),
        PracticeReviewDeadline(const Duration(seconds: 12))))!;
    expect(cold.lesson.route, '/writing/practice');
    expect(cold.reason, startsWith('Hybrid theo ưu tiên (khởi đầu)'));
    expect(cold.reason, contains('chưa xác định'));
    expect(cold.reason, isNot(contains('0/')));
    expect(await cold.revalidateHybrid!(), isTrue);
    const review = EntryCheckRecommendation(FirstLessonSuggestion(
        id: 'review', title: 'Review fixture', route: '/learning'), 'Review');
    var ranks = 0;
    final recommendation = RecommendationService(
      practiceReview: (_, __, ___) async => review,
      rankNewAction: (_) async { ranks++; return null; },
    );
    expect(await recommendation.suggest(hasContinuing: true,
        roadmapSkills: {'speaking', 'writing'}), isNull);
    expect(await recommendation.suggest(dueCount: 2,
        roadmapSkills: {'speaking', 'writing'}), isNull);
    expect(await recommendation.suggest(roadmapSkills: {'cefr', 'writing'}),
        same(review));
    expect(ranks, 0);
    final before = catalogueReads;
    final next = await RecommendationService(rankNewAction: (deadline) =>
        service.suggest(HybridReviewPreferences(skills: {'writing'}), deadline))
        .suggest(roadmapSkills: {'writing'});
    expect(next?.lesson.id, 'task2-fixture-0');
    expect(catalogueReads, greaterThan(before));
  });
}
