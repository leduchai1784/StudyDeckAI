import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/home/screens/home_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_rule_suggestion.dart';
import 'package:studydeck_ai/features/ai_tutor/widgets/ai_rule_suggestion_panel.dart';
import 'package:studydeck_ai/features/grammar/models/grammar_lesson_model.dart';
import 'package:studydeck_ai/services/grammar_review_recommendation.dart';
import 'package:studydeck_ai/services/grammar_score_repository.dart';
import 'package:studydeck_ai/services/hybrid_review_ranker.dart';
import '../features/catalog_fixture.dart' show publicCatalogContent;
import 'package:studydeck_ai/features/onboarding/domain/practice_priority.dart';
import 'package:studydeck_ai/features/skills/reading/models/cloud_reading_models.dart';
import 'package:studydeck_ai/features/skills/reading/screens/cloud_reading_screen.dart';
import 'package:studydeck_ai/models/vocabulary_catalog.dart';
import 'package:studydeck_ai/services/assessment_service.dart';
import 'package:studydeck_ai/services/entry_check_recommendation.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/services/reading_catalog_service.dart';
import 'package:studydeck_ai/services/reading_full_score_repository.dart';
import 'package:studydeck_ai/services/reading_review_recommendation.dart';
import 'package:studydeck_ai/services/recommendation_service.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';
import 'package:studydeck_ai/services/vocabulary_practice_score_repository.dart';
import 'package:studydeck_ai/services/vocabulary_review_recommendation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _item = ReadingCatalogItem(
    id: 'cam-15-4', title: 'Synthetic Reading fixture',
    book: 15, number: 4, questionCount: 40);
final _now = DateTime.utc(2026, 12, 24);
String _id(int n) => '${_item.id}_q$n';

ReadingFullPracticeScore _receipt(int score, int day, int id,
    {int? answered}) {
  final attempt = '00000000-0000-4000-8000-${id.toString().padLeft(12, '0')}';
  return ReadingFullPracticeScore.fromOutcome(
    examId: _item.id,
    attemptId: attempt,
    answeredCount: answered ?? (score >= 39 ? 40 : score + 2),
    receivedAt: DateTime.utc(2026, 12, day),
    outcome: {
      'result_id': attempt,
      'score': score,
      'total_questions': 40,
      'band_score': null,
      'score_origin': 'server_exact_v1',
    },
  );
}

ReadingFullPracticeScore _legacy(int score, int day, int id) =>
    ReadingFullPracticeScore.fromJson(
        _receipt(score, day, id).toJson()..remove('answeredCount'));

// Synthetic catalog, no actual exam text/key or traffic.
final _parts = [
  for (var part = 1; part <= 3; part++)
    ReadingCatalogPassage(
      id: 'section-$part',
      title: 'Public fixture passage $part',
      part: part,
      html: '<p>Fixture passage $part.</p>',
      questions: [
        for (var n = (part - 1) * 13 + 1;
            n <= (part == 3 ? 40 : part * 13); n++)
          {
            'id': _id(n),
            'question_number': n,
            'question_type': n == 1 ? 'tfng' : 'fill-blank',
            'question_text': 'Fixture prompt $n',
            'group_html': '<p>Fixture instructions</p>',
          },
      ],
    ),
];

class _Catalog extends ReadingCatalogService {
  final calls = <String>[];
  List<ReadingCatalogItem> rows = [_item];
  List<ReadingCatalogPassage> parts = _parts;
  @override
  Future<List<ReadingCatalogItem>> listTests({int offset = 0}) async {
    calls.add('list');
    return rows;
  }
  @override
  Future<List<ReadingCatalogPassage>> loadTest(ReadingCatalogItem test) async {
    calls.add('detail');
    expect(test.id, _item.id);
    return parts;
  }
}

class _SlowCatalog extends _Catalog {
  final response = Completer<List<ReadingCatalogItem>>();
  @override
  Future<List<ReadingCatalogItem>> listTests({int offset = 0}) {
    calls.add('list');
    return response.future;
  }
}

class _Fixture {
  _Fixture(this.scope) {
    client = SupabaseClient('https://reading-review.invalid', 'fixture-public-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient(_handle));
    assessment = AssessmentService(client, scope: scope);
  }

  final UserScope scope;
  final catalog = _Catalog();
  late final SupabaseClient client;
  late final AssessmentService assessment;
  final calls = <String>[];
  List<ReadingFullPracticeScore> history = [_receipt(3, 23, 1)];
  var historyReads = 0;
  String mode = 'ready';
  int? denyAfter;
  Completer<void>? gate, started;

  Future<http.Response> _handle(http.Request request) async {
    final method = request.url.pathSegments.last;
    calls.add(method);
    expect(method, 'get_reading_full_exam');
    expect(jsonDecode(request.body), {'p_test_id': _item.id});
    if (started != null && !started!.isCompleted) started!.complete();
    await gate?.future;
    final denied = mode == 'denied' ||
        (denyAfter != null && calls.length > denyAfter!);
    return http.Response(jsonEncode(denied
        ? {'code': '42501', 'message': 'Unavailable'}
        : {
            'resource_id': _item.id,
            'kind': 'reading',
            if (mode == 'extra') 'extra': true,
            'sections': [
              for (final part in _parts)
                {'id': part.id, 'title': part.title, 'body': part.html}
            ],
            'questions': [
              for (var n = 1; n <= (mode == 'partial' ? 39 : 40); n++)
                {
                  'id': _id(n),
                  'number': n,
                  'prompt': mode == 'mismatch' && n == 1
                      ? 'Different prompt' : 'Fixture prompt $n',
                  'type': n == 1 ? 'tfng' : 'fill-blank',
                  'options': mode == 'changed-option' && n == 1
                      ? ['TRUE', 'FALSE', 'NOT GIVEN', 'OTHER'] : null,
                  if (mode == 'leak' && n == 1) 'answer': 'Synthetic',
                }
            ],
          }), denied ? 403 : 200, request: request,
        headers: {'content-type': 'application/json'});
  }

  ReadingReviewRecommendation resolver({
    ReadingCatalogService? overrideCatalog,
    ReadingReviewHistoryReader? readHistory,
  }) =>
      ReadingReviewRecommendation(
        scope: scope, now: () => _now,
        catalog: overrideCatalog ?? catalog, assessment: assessment,
        readHistory: readHistory ?? () async {
          historyReads++;
          return history;
        },
      );

  Future<EntryCheckRecommendation?> suggest() =>
      combined().suggest({}, reading: resolver());

  VocabularyReviewRecommendation combined({
    VocabularyReviewHistoryReader? readVocab,
    Duration maxWait = VocabularyReviewRecommendation.defaultMaxWait,
    Duration Function()? monotonicNow,
  }) =>
      VocabularyReviewRecommendation(
        decks: {}, scope: scope, now: () => _now,
        maxWait: maxWait, monotonicNow: monotonicNow,
        readHistory: readVocab ?? (_) async => [],
        readCefrPage: (_) async => VocabularyCatalogPage(
          items: const [
            VocabularyTopicSummary(
                collection: VocabularyCollection.cefr,
                courseId: 'combined-cefr', lessonId: 'combined-cefr-A1',
                title: 'CEFR A1', cefrLevel: 'A1', orderIndex: 0,
                releaseDescription: 'fixture'),
          ],
          totalTopics: 1, nextOffset: null, releaseDescription: 'fixture',
        ),
        readTopic: (_) async => {
          'id': 'A1', 'title': 'CEFR A1', 'catalog_preview': false,
          'words': [{'id': 1, 'title': 'word', 'viword': 'từ'}],
        },
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Fixture f;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('fixture-review-reader');
    f = _Fixture(UserScope.instance);
  });
  tearDown(() async {
    await f.client.dispose();
    UserScope.instance.selectForTesting(null);
  });

  test('Hybrid compares current exact Reading and CEFR route; changed receipt reranks',
      () async {
    // Exact route/access and receipt contracts, synthetic test results only.
    // 20 answered, zero correct -> miss 1.0; 20 blank are not scored as misses.
    f.history = [_receipt(0, 22, 201, answered: 20)];
    final vocabularyRepo = VocabularyPracticeScoreRepository();
    final vocab = VocabularyPracticeScore(
        attemptId: 'hybrid-vocab', deckId: 'A1', kind: VocabularyPracticeKind.cefr,
        correct: 1, total: 5, completedAt: DateTime.utc(2026, 12, 23));
    await vocabularyRepo.record(vocab);
    final resolver = f.combined(readVocab: vocabularyRepo.readHistory);
    final preferences = HybridReviewPreferences(skills: {'cefr', 'reading'});
    Future<EntryCheckRecommendation?> ranked() => resolver.suggest(
        {VocabularyPracticeKind.cefr}, reading: f.resolver(), hybrid: preferences);
    final shown = (await ranked())!;
    expect(shown.lesson.id, _item.id);
    expect(shown.reason, startsWith('Hybrid theo dữ liệu học hiện có.'));
    expect(await shown.revalidateHybrid!(), isTrue);
    expect(f.calls.every((call) => call == 'get_reading_full_exam'), isTrue);
    expect((await vocabularyRepo.readHistory(VocabularyPracticeKind.cefr)).length, 1);

    f.history = [_receipt(18, 23, 202, answered: 20)];
    expect(await shown.revalidateHybrid!(), isFalse);
    final current = (await ranked())!;
    expect(current.lesson.id, 'A1');
    expect(current.reason, startsWith('Hybrid theo dữ liệu học hiện có.'));
    // Current Reading denial reduces the pool to a truthful rule fallback.
    f.mode = 'denied';
    expect(await current.revalidateHybrid!(), isFalse);
    final rule = (await ranked())!;
    expect(rule.lesson.id, 'A1');
    expect(rule.revalidateHybrid, isNull);
    expect(rule.reason, isNot(contains('Hybrid')));
    f.mode = 'ready';
    final live = (await ranked())!;
    final calls = f.calls.length;
    UserScope.instance.selectForTesting('other-owner');
    expect(await live.revalidateHybrid!(), isFalse);
    expect(f.calls.length, calls);
    expect((await VocabularyPracticeScoreRepository()
        .readHistory(VocabularyPracticeKind.cefr)), isEmpty);
  });

  test('same vocabulary deck ID source drift invalidates tap, no historical miss weight',
      () async {
    f.history = [_receipt(18, 23, 201, answered: 20)];
    var correct = 0, wordId = 1;
    const summary = VocabularyTopicSummary(collection: VocabularyCollection.cefr,
      courseId: 'combined-cefr', lessonId: 'combined-cefr-A1', title: 'CEFR A1',
      cefrLevel: 'A1', orderIndex: 0, releaseDescription: 'fixture');
    final review = VocabularyReviewRecommendation(decks: {}, scope: f.scope,
      now: () => _now, readCefrPage: (_) async => VocabularyCatalogPage(
        items: [summary], totalTopics: 1, nextOffset: null, releaseDescription: 'fixture'),
      readTopic: (_) async => {'id': 'A1', 'title': 'CEFR A1',
        'catalog_preview': false, 'words': [{'id': wordId, 'title': 'fixture', 'viword': 'từ'}]},
      readHistory: (kind) async => [
        VocabularyPracticeScore(attemptId: 'vocab-$correct', deckId: 'A1',
          kind: kind, correct: correct, total: 5, completedAt: _now.subtract(
            const Duration(days: 1))),
      ],
    );
    final preferences = HybridReviewPreferences(skills: {'reading', 'cefr'});
    Future<EntryCheckRecommendation?> ranked() => review.suggest(
        {VocabularyPracticeKind.cefr}, reading: f.resolver(), hybrid: preferences);
    // Vocabulary does not bind the attempt to exact membership, so its miss
    // ratio is omitted. Current source and preference remain valid inputs.
    final first = (await ranked())!;
    expect(first.lesson.id, 'A1');
    expect(first.reason, startsWith('Hybrid'));
    correct = 3;
    expect(await first.revalidateHybrid!(), isFalse);
    final current = (await ranked())!;
    expect(current.lesson.id, 'A1');
    expect(await current.revalidateHybrid!(), isTrue);
    wordId = 2;
    expect(await current.revalidateHybrid!(), isFalse);
    final changedSource = (await ranked())!;
    expect(changedSource.lesson.id, 'A1');
    expect(changedSource.reason, startsWith('Hybrid'));
  });

  test('actual Nouns source with numeric route remains rule until stable binding',
      () async {
    final source = (jsonDecode(File('assets/data/grammar_lessons.json')
        .readAsStringSync()) as List).cast<Map<String, dynamic>>();
    final row = jsonDecode(jsonEncode(publicCatalogContent(source.singleWhere(
        (r) => r['id'] == 'grm_02_nouns')))) as Map<String, dynamic>;
    final model = GrammarLessonModel.fromJson(row);
    final section = model.subtopics.first;
    expect(section.id, 'grm-nouns_sub_1');
    expect(section.questions.length, 49);
    const attempt = '00000000-0000-4000-8000-000000000501';
    final actual = GrammarPracticeScore.fromOutcome(
      attemptId: attempt, expectedTotal: section.questions.length,
      receivedAt: _now.subtract(const Duration(hours: 1)), lessonId: model.id,
      subtopicId: section.id, contentFingerprint: grammarSectionFingerprint(section),
      outcome: const {'result_id': attempt, 'score': 10, 'total_questions': 49,
        'band_score': null, 'score_origin': 'server_exact_v1'},
    );
    final grammar = GrammarReviewRecommendation(scope: f.scope, cloudEnabled: true,
      readHistory: () async => [actual], readCatalog: () async => [row],
      readModels: () async => [model], checkSection: (_, __) async {});
    f.history = [_receipt(18, 23, 201, answered: 20)];
    final result = (await f.combined().suggest({}, grammar: grammar,
        reading: f.resolver(), hybrid: HybridReviewPreferences(
            skills: {'grammar', 'reading'})))!;
    expect(result.lesson.id, model.id);
    expect(result.lesson.extra, {'lessonId': model.id, 'initialSubtopicIndex': 0});
    expect(result.revalidateHybrid, isNull);
    expect(result.reason, isNot(contains('Hybrid')));
  });

  test('acknowledged result + current access gives exact Reading review', () async {
    final result = (await f.suggest())!;
    expect(result.lesson.id, 'cam-15-4');
    expect(result.lesson.title, 'Cambridge 15 · Test 4');
    expect(result.lesson.route, '/reading?test=cam-15-4');
    expect(result.reason, contains('3/40'));
    expect(result.reason, contains('đã trả lời 5/40'));
    expect(result.reason, isNot(contains('sai')));
    expect(result.reason, isNot(contains('Band')));
    expect(f.calls, ['get_reading_full_exam']);
    expect(f.catalog.calls, ['list', 'detail']);
    final launch = result.lesson.extra as ReadingReviewLaunch;
    expect(launch.isCurrent, isTrue);
    expect(await launch.revalidate(), isTrue);
    expect(f.calls, ['get_reading_full_exam', 'get_reading_full_exam']);
    expect(f.catalog.calls, ['list', 'detail', 'list', 'detail']);
    expect(f.historyReads, 4);
  });

  test('latest good/blank/legacy, stale/future, ties, duplicate and guest never read catalog',
      () async {
    for (final rows in <List<ReadingFullPracticeScore>>[
      [],
      [_receipt(2, 22, 1), _receipt(40, 23, 2)],
      [_receipt(2, 22, 1), _receipt(39, 23, 2)],
      [_receipt(2, 22, 1), _receipt(0, 23, 2, answered: 0)],
      [_receipt(2, 22, 1), _receipt(0, 23, 2, answered: 1)],
      [_receipt(2, 22, 1), _receipt(1, 23, 2, answered: 2)],
      [_receipt(2, 22, 1), _legacy(0, 23, 2)],
      [_legacy(0, 23, 1)],
      [_receipt(2, 9, 1)],
      [_receipt(2, 22, 1), _receipt(2, 25, 2)],
      [_receipt(2, 23, 1), _receipt(40, 23, 2)],
      [_receipt(2, 23, 1), _receipt(2, 23, 2, answered: 10)],
      [_receipt(2, 23, 1), _receipt(2, 23, 1)],
    ]) {
      f.history = rows;
      expect(await f.suggest(), isNull);
    }
    f.history = [_receipt(2, 23, 1)];
    UserScope.instance.selectForTesting(null);
    expect(await f.suggest(), isNull);
    expect(f.catalog.calls, isEmpty);
    expect(f.calls, isEmpty);
  });

  test('zero score with two explicit answered questions qualifies, not blanks',
      () async {
    f.history = [_receipt(0, 23, 1, answered: 2)];
    final result = await f.suggest();
    expect(result?.lesson.id, _item.id);
    expect(result?.reason, contains('đúng 0/40'));
    expect(result?.reason, contains('đã trả lời 2/40'));
    expect(f.calls, ['get_reading_full_exam']);
  });

  test('denied, incomplete, leaked, malformed or mismatched current DTO fails closed',
      () async {
    for (final mode in ['denied', 'partial', 'leak', 'extra', 'mismatch']) {
      f.mode = mode;
      expect(await f.suggest(), isNull);
    }
    expect(f.calls, List.filled(5, 'get_reading_full_exam'));
    f.mode = 'ready';
    f.catalog.rows = [_item, _item];
    expect(await f.suggest(), isNull);
    f.catalog.rows = const [ReadingCatalogItem(
      id: 'cam-15-4', title: 'Wrong number',
      book: 15, number: 3, questionCount: 40,
    )];
    expect(await f.suggest(), isNull);
    expect(f.calls, hasLength(5));
  });

  test('tap checks current release/view, latest result and originating lease',
      () async {
    final launch = (await f.suggest())!.lesson.extra as ReadingReviewLaunch;
    f.mode = 'changed-option';
    expect(await launch.revalidate(), isFalse);
    f.mode = 'denied';
    expect(await launch.revalidate(), isFalse);
    f.mode = 'ready';
    f.history = [_receipt(3, 23, 1), _receipt(40, 24, 2)];
    final before = f.calls.length;
    expect(await launch.revalidate(), isFalse);
    expect(f.calls.length, before);
    UserScope.instance.selectForTesting('different-reader');
    expect(launch.isCurrent, isFalse);
    expect(await launch.revalidate(), isFalse);
    UserScope.instance.selectForTesting('fixture-review-reader');
    expect(await launch.revalidate(), isFalse);
    expect(f.calls.length, before);
  });

  test('a newer result during tap ready response cancels the old CTA', () async {
    final launch = (await f.suggest())!.lesson.extra as ReadingReviewLaunch;
    f.started = Completer<void>();
    f.gate = Completer<void>();
    final pending = launch.revalidate();
    await f.started!.future;
    f.history = [_receipt(3, 23, 1), _receipt(40, 24, 2)];
    f.gate!.complete();
    expect(await pending, isFalse);
    expect(f.calls, List.filled(2, 'get_reading_full_exam'));
  });

  test('account switch during ready response never publishes a suggestion',
      () async {
    f.started = Completer<void>();
    f.gate = Completer<void>();
    final pending = f.suggest();
    await f.started!.future;
    UserScope.instance.selectForTesting('different-reader');
    f.gate!.complete();
    expect(await pending, isNull);
    expect(f.calls, ['get_reading_full_exam']);
  });

  test('existing CTA precedence and explicit filters keep Reading separate',
      () async {
    const fallback = FirstLessonSuggestion(
        id: 'fallback', title: 'Fallback', route: '/learning');
    final service = RecommendationService(
      recommender: EntryCheckRecommender(
        catalog: (_) async => [],
        firstLesson: FirstLessonService(load: (_) async => fallback),
      ),
      practiceReview: (allowed, grammar, reading) =>
          f.combined().suggest(allowed, reading: reading ? f.resolver() : null),
    );
    expect(await service.suggest(hasContinuing: true), isNull);
    expect(await service.suggest(dueCount: 2), isNull);
    expect((await service.suggest(priority: PracticePriority.listening))?.lesson,
        same(fallback));
    expect(f.historyReads, 0);
    final reading = await service.suggest(
        priority: PracticePriority.grammar, roadmapSkills: {'reading'});
    expect(reading?.lesson.id, _item.id);
    final before = f.historyReads;
    expect((await service.suggest(priority: PracticePriority.reading,
        roadmapSkills: {'grammar'}))?.lesson, same(fallback));
    expect(f.historyReads, before);
  });

  test('Reading competes by most recent receipt, not incorrect percentage',
      () async {
    VocabularyPracticeScore vocab(int day) => VocabularyPracticeScore(
      attemptId: 'vocab-fixture', deckId: 'A1', kind: VocabularyPracticeKind.cefr,
      correct: 0, total: 5, completedAt: DateTime.utc(2026, 12, day),
    );
    final vocabFirst = await f.combined(readVocab: (_) async => [vocab(24)])
        .suggest({VocabularyPracticeKind.cefr}, reading: f.resolver());
    expect(vocabFirst?.lesson.id, 'A1');
    expect(f.calls, isEmpty);
    final readingFirst = await f.combined(readVocab: (_) async => [vocab(22)])
        .suggest({VocabularyPracticeKind.cefr}, reading: f.resolver());
    expect(readingFirst?.lesson.id, _item.id);
    expect(f.calls, ['get_reading_full_exam']);
  });

  testWidgets('vocabulary and Reading share one terminal optional deadline',
      (tester) async {
    var elapsed = Duration.zero;
    final slow = _SlowCatalog();
    var finished = false;
    EntryCheckRecommendation? result;
    unawaited(f.combined(
      maxWait: const Duration(milliseconds: 100),
      monotonicNow: () => elapsed,
      readVocab: (_) async {
        elapsed = const Duration(milliseconds: 40);
        return [];
      },
    ).suggest({VocabularyPracticeKind.cefr}, reading: f.resolver(
      overrideCatalog: slow, readHistory: () async {
        elapsed = const Duration(milliseconds: 70);
        return f.history;
      },
    )).then((value) {
      result = value;
      finished = true;
    }));
    await tester.pump();
    expect(slow.calls, ['list']);
    await tester.pump(const Duration(milliseconds: 29));
    expect(finished, isFalse);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(finished, isTrue);
    expect(result, isNull);
    slow.response.complete([_item]);
    await tester.pump();
    expect(slow.calls, ['list']);
    expect(f.calls, isEmpty);
  });

  Future<void> waitFor(WidgetTester tester, Finder finder) async {
    final clock = Stopwatch()..start();
    while (finder.evaluate().isEmpty &&
        clock.elapsed < const Duration(seconds: 8)) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(finder, findsWidgets);
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Home primary rejects changed Hybrid winner at $width',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      final result = (await tester.runAsync(f.suggest))!;
      var checks = 0, returns = 0, routeCalls = 0;
      final shown = EntryCheckRecommendation(result.lesson,
          'Hybrid theo dữ liệu học hiện có. ${result.reason}',
          revalidateHybrid: () async { checks++; return false; });
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => Scaffold(
          body: SingleChildScrollView(child: HomeFoundation(
            onActivityReturned: () async { returns++; },
            data: HomeSnapshot(
              streak: 0, dueCount: 0, warmup: true,
              ownerLease: f.scope.capture(), firstLesson: shown.lesson,
              entryCheckReason: shown.reason, reviewRecommendation: shown,
              roadmap: const RoadmapDailyGoalSummary(
                studyTime: DailyStudyTime(), completedLessons: 0, subtitle: '',
                nextLessonId: '', nextLessonTitle: '', nextLessonRoute: '/learning',
              ),
            ),
          )),
        )),
        GoRoute(path: '/reading', builder: (_, __) {
          routeCalls++;
          return const Text('Reading destination');
        }),
        GoRoute(path: '/learning', builder: (_, __) => const Text('Catalog')),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
          theme: AppTheme.lightTheme, routerConfig: router));
      await tester.pumpAndSettle();
      final action = find.text('Luyện lại đề');
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(checks, 1);
      expect(returns, 1);
      expect(routeCalls, 0);
      expect(f.calls, ['get_reading_full_exam']);
      expect(find.textContaining('Gợi ý đã thay đổi'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('AI Reading tap rejects changed displayed view at $width',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      final shown = (await tester.runAsync(f.suggest))!;
      // The changed current DTO remains valid with the same exam identity
      // but a different public choice set and view fingerprint.
      f.mode = 'changed-option';
      final fresh = (await tester.runAsync(f.suggest))!;
      expect(fresh.lesson.id, shown.lesson.id);
      expect(fresh.reason, shown.reason);
      var reads = 0, opens = 0;
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => Scaffold(
          body: SingleChildScrollView(child: AiRuleSuggestionPanel(
            onCatalog: () {}, onHome: () {},
            loader: (_) async => AiRuleSuggestion(
                recommendation: ++reads == 1 ? shown : fresh),
          )),
        )),
        GoRoute(path: '/reading', builder: (_, state) {
          opens++;
          expect(state.extra, isNull);
          expect(state.uri.queryParameters['test'], _item.id);
          return const Scaffold(body: Text('Reading destination'));
        }),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
          theme: AppTheme.lightTheme, routerConfig: router));
      await tester.pumpAndSettle();
      final findAction = find.text('Tìm bài gợi ý');
      await tester.ensureVisible(findAction);
      await tester.tap(findAction);
      await tester.pumpAndSettle();
      final open = find.text('Mở bài gợi ý');
      await tester.ensureVisible(open);
      await tester.tap(open);
      await tester.pump();
      await waitFor(tester, find.textContaining('Đề Reading hiện không khả dụng'));
      expect(opens, 0);
      expect(router.canPop(), isFalse);
      // Explicit retry displays the now-current source, which may be opened.
      final retry = find.text('Kiểm tra gợi ý lại');
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      await tester.ensureVisible(open);
      await tester.tap(open);
      await tester.pump();
      await waitFor(tester, find.text('Reading destination'));
      expect(opens, 1);
      expect(reads, 4);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Home Reading review rechecks tap and destination at $width',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
      addTearDown(tester.view.reset);
      final result = (await tester.runAsync(f.suggest))!;
      var returns = 0;
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => Scaffold(
          body: SingleChildScrollView(child: HomeFoundation(
            onActivityReturned: () async { returns++; },
            data: HomeSnapshot(
              streak: 0, dueCount: 0, warmup: true,
              firstLesson: result.lesson, entryCheckReason: result.reason,
              roadmap: const RoadmapDailyGoalSummary(
                studyTime: DailyStudyTime(), completedLessons: 0, subtitle: '',
                nextLessonId: '', nextLessonTitle: '', nextLessonRoute: '/learning',
              ),
            ),
          )),
        )),
        GoRoute(path: '/reading', builder: (_, state) {
          expect(state.extra, isNull);
          expect(state.uri.queryParameters['test'], _item.id);
          return CloudReadingScreen(
            service: f.catalog, assessmentService: f.assessment,
            initialTestId: state.uri.queryParameters['test'],
          );
        }),
        GoRoute(path: '/learning', builder: (_, __) => const Text('Catalog')),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
          theme: AppTheme.lightTheme, routerConfig: router));
      await tester.pumpAndSettle();
      expect(find.text('Cambridge 15 · Test 4'), findsOneWidget);
      expect(find.text('Thử một bài khởi động'), findsNothing);
      expect(find.textContaining('3/40'), findsOneWidget);
      final action = find.text('Luyện lại đề');
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pump();
      await waitFor(tester, find.text('Làm đề 40 câu'));
      expect(f.calls, List.filled(3, 'get_reading_full_exam'));
      expect(router.canPop(), isTrue);
      router.pop();
      await tester.pumpAndSettle();
      expect(returns, 1);

      // Revocation on tap: no navigation to a stale suggestion.
      f.mode = 'denied';
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pump();
      await waitFor(tester, find.textContaining('Đề Reading hiện không khả dụng'));
      expect(router.canPop(), isFalse);
      expect(f.calls, hasLength(4));
      await waitFor(tester, action);

      // Revocation after tap but before destination: ordinary Reading screen
      // checks again and leaves it view-only; no auto-begin or attempt write.
      f.mode = 'ready';
      f.denyAfter = f.calls.length + 1;
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pump();
      await waitFor(tester, find.textContaining('Đề chỉ xem'));
      expect(find.text('Làm đề 40 câu'), findsNothing);
      expect(f.calls, List.filled(6, 'get_reading_full_exam'));
      expect(tester.takeException(), isNull);
    });
  }
}
