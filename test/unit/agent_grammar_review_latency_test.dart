import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/grammar/models/grammar_lesson_model.dart';
import 'package:studydeck_ai/services/agent_grammar_review_service.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/grammar_nouns_assessment_service.dart';
import 'package:studydeck_ai/services/grammar_review_recommendation.dart';
import 'package:studydeck_ai/services/grammar_score_repository.dart';
import 'package:studydeck_ai/services/practice_review_deadline.dart';

const lessonId = GrammarNounsAssessmentService.lessonId;
const sectionId = 'grm-nouns_sub_3';

Map<String, dynamic> source({bool drift = false}) => {
  'id': lessonId,
  'title': 'Current Nouns fixture',
  'category': 'reference',
  'review_status': 'pending',
  'subtopics': [
    for (final section in GrammarNounsAssessmentService.sectionCounts.entries)
      {
        'id': section.key,
        'title': section.key == sectionId ? 'Collective Nouns' : section.key,
        'review_status': 'pending',
        'questions': [
          for (var i = 0; i < section.value; i++)
            {
              'id': '${section.key}-q$i',
              'questionText': drift && section.key == sectionId && i == 0
                  ? 'Changed question' : 'Question fixture $i',
              'options': ['Option A', 'Option B'],
            },
        ],
      },
  ],
};

GrammarPracticeScore acknowledged(GrammarLessonModel model) {
  final section = model.subtopics.singleWhere((s) => s.id == sectionId);
  const attempt = '00000000-0000-4000-8000-000000000001';
  return GrammarPracticeScore.fromOutcome(
    attemptId: attempt,
    expectedTotal: 45,
    receivedAt: DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
    lessonId: lessonId,
    subtopicId: sectionId,
    contentFingerprint: grammarSectionFingerprint(section),
    outcome: {
      'result_id': attempt,
      'score': 43,
      'total_questions': 45,
      'band_score': null,
      'score_origin': 'server_exact_v1',
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late UserScope scope;
  late GrammarScoreRepository store;
  late Map<String, dynamic> row;
  late GrammarLessonModel model;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    scope = UserScope.forTesting()..selectForTesting('agent-exact-latency');
    store = GrammarScoreRepository(storage: UserScopedStorage(scope: scope));
    row = source();
    model = GrammarLessonModel.fromJson(row);
    await store.record(acknowledged(model));
  });
  tearDown(() => scope.dispose());

  test('Agent proposal matches Recommendation without slow fresh catalog',
      () async {
    var elapsed = Duration.zero;
    var cachedReads = 0;
    var freshReads = 0;
    var checks = 0;
    final freshEntered = Completer<void>();
    final freshResult = Completer<List<Map<String, dynamic>>>();
    Future<void> check(String lesson, GrammarSubTopic section) async {
      expect(lesson, lessonId);
      expect(section.id, sectionId);
      checks++;
    }
    final rec = GrammarReviewRecommendation(
      scope: scope,
      readCatalog: () async => [row],
      readModels: () async => [model],
      checkSection: check,
    );
    final deadline = PracticeReviewDeadline(const Duration(seconds: 3));
    final score = (await rec.readCandidate(deadline, DateTime.now().toUtc()))!;
    final existing = (await rec.resolve(score, deadline))!;

    final service = AgentGrammarReviewService.forTesting(scope.capture(),
      readCachedCatalog: () async {
        cachedReads++;
        return [row];
      },
      readFreshCatalog: () {
        freshReads++;
        freshEntered.complete();
        return freshResult.future;
      },
      readModels: () async => [model],
      checkSection: check,
      monotonicNow: () => elapsed,
    );
    final proposal = (await service.suggest())!;
    expect(proposal.title, existing.lesson.title);
    expect(proposal.reason, existing.reason);
    expect(proposal.reason, contains('43/45 câu'));
    expect(cachedReads, 1);
    expect(freshReads, 0);
    expect(checks, 2); // both proposals still validate current exact capability

    var finished = false;
    final pending = proposal.revalidate().then((target) {
      finished = true;
      return target;
    });
    await freshEntered.future;
    expect(freshReads, 1);
    expect(finished, isFalse);
    // Advance the injected monotonic clock while the actual read is pending,
    // then resolve explicitly. No FakeAsync timer ordering or wall-clock wait.
    elapsed = const Duration(seconds: 4);
    freshResult.complete([row]);
    final selected = (await pending)!;
    expect(finished, isTrue);
    expect(selected.lesson.subtopics[selected.index].id, sectionId);
    expect(checks, 3);
    expect((await store.readHistory()).length, 1);
  }, skip: !CloudLearningCatalog.enabled);

  testWidgets('fresh launch deadline rejects timeout and never publishes late',
      (tester) async {
    var elapsed = Duration.zero;
    final delayed = Completer<List<Map<String, dynamic>>>();
    var freshReads = 0;
    var checks = 0;
    final service = AgentGrammarReviewService.forTesting(scope.capture(),
      readCachedCatalog: () async => [row],
      readFreshCatalog: () {
        freshReads++;
        return delayed.future;
      },
      readModels: () async => [model],
      checkSection: (_, __) async { checks++; },
      monotonicNow: () => elapsed,
    );
    final proposal = (await service.suggest())!;
    var finished = false;
    Object? target;
    unawaited(proposal.revalidate().then((value) {
      target = value;
      finished = true;
    }));
    await tester.pump();
    expect(freshReads, 1);
    elapsed = AgentGrammarReviewService.launchWait;
    await tester.pump(elapsed);
    await tester.pump();
    expect(finished, isTrue);
    expect(target, isNull);
    delayed.complete([row]);
    await tester.pump();
    expect(target, isNull);
    expect(checks, 1); // no later exact RPC after the deadline
    expect((await store.readHistory()).length, 1);
  }, skip: !CloudLearningCatalog.enabled);

  test('cached source still requires current server release; fresh drift denied',
      () async {
    var available = false;
    var freshReads = 0;
    final service = AgentGrammarReviewService.forTesting(scope.capture(),
      readCachedCatalog: () async => [row],
      readFreshCatalog: () async {
        freshReads++;
        return [source(drift: true)];
      },
      readModels: () async => [model],
      checkSection: (_, __) async {
        if (!available) throw StateError('Release revoked');
      },
    );
    expect(await service.suggest(), isNull);
    expect(freshReads, 0);
    available = true;
    final proposal = (await service.suggest())!;
    expect(await proposal.revalidate(), isNull);
    expect(freshReads, 1);
    expect((await store.readHistory()).length, 1);
  }, skip: !CloudLearningCatalog.enabled);
}
