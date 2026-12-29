import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/home/widgets/home_needs_review_card.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_model.dart';
import 'package:studydeck_ai/features/skills/listening/models/ipa_practice_attempt.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_ipa_screen.dart';
import 'package:studydeck_ai/services/ipa_exact_review_recommendation.dart';
import 'package:studydeck_ai/services/ipa_progress_service.dart';
import 'package:studydeck_ai/services/ipa_scoring_fingerprint.dart';
import 'package:studydeck_ai/services/practice_review_deadline.dart';
import 'package:studydeck_ai/services/tts_service.dart';
import 'package:studydeck_ai/services/vocabulary_review_recommendation.dart';
import 'package:studydeck_ai/services/vocabulary_practice_score_repository.dart';
import 'package:studydeck_ai/services/hybrid_review_ranker.dart';
import 'package:studydeck_ai/services/recommendation_service.dart';
import 'package:studydeck_ai/services/entry_check_recommendation.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';

import '../support/ipa_evidence_fixtures.dart';
import '../unit/vocabulary_source_bound_hybrid_test.dart' as vocab;

const pair = IpaMinimalPairCategory(
  id: 'pair', soundPairTitle: '/æ/ – /e/', wordPairLabel: 'bad / bed',
  description: '', declaredTotalQuestions: 2,
  questions: [
    IpaQuestion(id: 'q1', wordA: 'bad', ipaA: '/bæd/', wordB: 'bed', ipaB: '/bed/', targetWord: 'bad'),
    IpaQuestion(id: 'q2', wordA: 'bad', ipaA: '/bæd/', wordB: 'bed', ipaB: '/bed/', targetWord: 'bed'),
  ],
);
const settings = (locale: 'en-US', rate: 0.48, browserTts: false);
final now = DateTime.utc(2026, 12, 15);

class _NoRemote implements IpaProgressRemote {
  int calls = 0;
  @override
  Future<List<IpaRemoteRecord>> fetch({String? attemptId, String? categoryId, int offset = 0}) async {
    calls++;
    throw StateError('No sync');
  }
  @override
  Future<IpaRemoteRecord> save(IpaPracticeAttempt attempt,
      {required int expectedRevision, required String operationId}) async {
    calls++;
    throw StateError('No sync');
  }
}

Map<String, dynamic> bound(IpaPracticeAttempt a) => {
  ...entry(a),
  'content_fingerprint': ipaScoringContentFingerprint(
      pair, a, locale: settings.locale, rate: settings.rate, browserTts: settings.browserTts),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final requests = <http.Request>[];
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(url: 'http://localhost:54321', publishableKey: 'test-public',
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response('{}', 200);
      }));
  });
  tearDownAll(() => Supabase.instance.dispose());
  late UserScope scope;
  late _NoRemote remote;
  late IpaProgressService progress;
  late IpaMinimalPairCategory? currentPair;
  late IpaTtsSettings? currentSettings;
  late int reads;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    scope = UserScope.forTesting()..selectForTesting('A');
    remote = _NoRemote();
    progress = IpaProgressService(scope: scope, remote: remote);
    currentPair = pair;
    currentSettings = settings;
    reads = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'),
            (method) async => method.method == 'isLanguageAvailable' ? true : 1);
  });
  tearDown(() {
    progress.dispose();
    scope.dispose();
  });

  Future<String> seed(List<Map<String, dynamic>> entries) async {
    final raw = jsonEncode({'version': 1, 'attempts': entries});
    final storage = UserScopedStorage(scope: scope);
    await storage.run(() async => (await storage.open())
        .setString('ipa_practice_v1', raw));
    return raw;
  }
  Future<String?> raw() async {
    final storage = UserScopedStorage(scope: scope);
    return storage.run(() async => (await storage.open()).getString('ipa_practice_v1'));
  }
  PracticeReviewDeadline budget() => PracticeReviewDeadline(const Duration(seconds: 3));
  IpaExactReviewRecommendation service({IpaReviewPairReader? readPair}) =>
      IpaExactReviewRecommendation(scope: scope, now: () => now,
        readReceipt: progress.readLatestExactMissedReview,
        readPair: readPair ?? (_) async { reads++; return currentPair; },
        readSettings: () async => currentSettings);

  Future<IpaExactReviewLaunch> launch(IpaExactReviewRecommendation service) async {
    final receipt = (await service.readCandidate(budget(), now))!;
    expect(receipt.correct, 1);
    expect(receipt.total, 2);
    final suggestion = (await service.resolve(receipt, budget()))!;
    expect(suggestion.reason, contains('1/2'));
    expect(suggestion.lesson.route, '/listening/ipa');
    return suggestion.lesson.extra as IpaExactReviewLaunch;
  }

  test('exact local source resolves and rechecks without any read/write sync', () async {
    final before = await seed([bound(attempt('old', 10))]);
    final target = await launch(service());
    expect(await target.resolvePair(), same(pair));
    expect(reads, 2);
    expect(await raw(), before);
    expect(remote.calls, 0);
  });

  test('newer unbound, clean, tied or conflicted originals suppress older score', () async {
    final old = bound(attempt('old', 10));
    final clean = IpaPracticeAttempt(
      id: 'clean', categoryId: pair.id, questionIds: ['q1', 'q2'],
      answers: {'q1': 'bad', 'q2': 'bed'}, targetWords: {'q1': 'bad', 'q2': 'bed'},
      cursor: 1, startedAt: DateTime.utc(2026, 12, 11),
      completedAt: DateTime.utc(2026, 12, 11, 1));
    for (final extra in [
      [entry(attempt('unbound', 11))],
      [bound(clean)],
      [entry(attempt('conflict', 11), conflict: true)],
      [entry(attempt('tie1', 11)), entry(attempt('tie2', 11))],
      [entry(attempt('future', 16))],
    ]) {
      await seed([old, ...extra]);
      expect(await service().readCandidate(budget(), now), isNull);
    }
    expect(reads, 0);
    expect(remote.calls, 0);
  });

  test('child review does not supersede original; unbound alone cannot rank', () async {
    await seed([entry(attempt('unbound', 10))]);
    expect(await service().readCandidate(budget(), now), isNull);
    await seed([bound(attempt('original', 10)),
      entry(attempt('review-child', 11, parentId: 'original'))]);
    expect((await service().readCandidate(budget(), now))?.attemptId, 'original');
  });

  test('changed order, source, approval, locale, rate and platform fail closed', () async {
    await seed([bound(attempt('old', 10))]);
    final target = await launch(service());
    for (final replacement in [
      IpaMinimalPairCategory(id: 'pair', soundPairTitle: 'Changed',
          wordPairLabel: 'bad / bed', description: '', questions: pair.questions),
      IpaMinimalPairCategory(id: pair.id, soundPairTitle: pair.soundPairTitle,
          wordPairLabel: pair.wordPairLabel, description: '',
          questions: pair.questions.reversed.toList()),
      null,
    ]) {
      currentPair = replacement;
      expect(await target.resolvePair(), isNull);
    }
    currentPair = pair;
    for (final config in [
      (locale: 'en-GB', rate: .48, browserTts: false),
      (locale: 'en-US', rate: .5, browserTts: false),
      (locale: 'en-US', rate: .48, browserTts: true),
      null,
    ]) {
      currentSettings = config;
      expect(await target.resolvePair(), isNull);
    }
    currentSettings = settings;
    expect(await target.resolvePair(), same(pair));
  });

  test('newer receipt during approved read and owner switch invalidate', () async {
    await seed([bound(attempt('old', 10))]);
    var gate = Completer<IpaMinimalPairCategory?>();
    var started = Completer<void>();
    final resolver = service(readPair: (_) {
      started.complete();
      return gate.future;
    });
    final candidate = (await resolver.readCandidate(budget(), now))!;
    final first = resolver.resolve(candidate, budget());
    await started.future;
    await seed([bound(attempt('old', 10)), entry(attempt('new', 11))]);
    gate.complete(pair);
    expect(await first, isNull);
    await seed([bound(attempt('old', 10))]);
    gate = Completer<IpaMinimalPairCategory?>();
    started = Completer<void>();
    final second = resolver.resolve(candidate, budget());
    await started.future;
    scope.selectForTesting('B');
    gate.complete(pair);
    expect(await second, isNull);
    expect(remote.calls, 0);
  });

  test('Hybrid compares exact IPA and CEFR misses, not skill bands', () async {
    await seed([bound(attempt('old', 10))]);
    final ipa = service();
    final score = vocab.bound('cefr', VocabularyPracticeKind.cefr, 3,
        now.subtract(const Duration(days: 1)));
    final review = VocabularyReviewRecommendation(
      scope: scope, now: () => now, decks: vocab.checkpoints(),
      readHistory: (_) async => [score],
      readCefrPage: (_) async => vocab.page(vocab.ce),
      readTopic: (row) async => vocab.topic(row),
    );
    final prefs = HybridReviewPreferences(skills: {'cefr', 'ipa'});
    final selected = (await review.suggest({VocabularyPracticeKind.cefr},
        ipa: ipa, hybrid: prefs))!;
    expect(selected.lesson.route, '/listening/ipa');
    expect(isHomeCloudLesson(selected.lesson), isTrue);
    expect(isHomeCloudLesson(FirstLessonSuggestion(id: pair.id,
        title: pair.soundPairTitle, route: '/listening/ipa')), isFalse);
    expect(selected.reason, contains('Hybrid'));
    expect(await selected.revalidateHybrid!(), isTrue);
    final displayed = selected.lesson.extra as IpaExactReviewLaunch;
    final freshSame = await launch(ipa);
    expect(displayed.sameIdentity(freshSame), isTrue);
    await seed([bound(attempt('old', 10)), bound(attempt('new', 11))]);
    final changedIdentity = await launch(ipa);
    expect(displayed.sameIdentity(changedIdentity), isFalse);
    expect(await selected.revalidateHybrid!(), isFalse);
    await seed([bound(attempt('old', 10)), entry(attempt('unbound', 11))]);
    expect(await selected.revalidateHybrid!(), isFalse);
    final fresh = await review.suggest({VocabularyPracticeKind.cefr},
        ipa: ipa, hybrid: prefs);
    expect(fresh?.lesson.id, 'A1');
    expect(fresh?.revalidateHybrid, isNull);
  });

  test('IPA review respects explicit separate skill; resume/due skip all reads', () async {
    final selections = <(bool, bool)>[];
    final recommendation = RecommendationService(
      recommender: EntryCheckRecommender(
        catalog: (_) async => [],
        firstLesson: FirstLessonService(load: (_) async => null),
      ),
      practiceReviewWithIpa: (allowed, grammar, reading, dictation, listening, ipa) async {
        selections.add((listening, ipa));
        return null;
      },
    );
    expect(await recommendation.suggest(roadmapSkills: {'ipa'}, hasContinuing: true), isNull);
    expect(await recommendation.suggest(roadmapSkills: {'ipa'}, dueCount: 1), isNull);
    expect(selections, isEmpty);
    await recommendation.suggest(roadmapSkills: {'ipa'});
    expect(selections.last, (false, true));
    await recommendation.suggest(roadmapSkills: {'listening'});
    expect(selections.last, (true, false));
  });

  testWidgets('registered IPA route carries typed extra; no new learner requests',
      (tester) async {
    final owner = UserScope.instance..selectForTesting('route-owner');
    addTearDown(() => owner.selectForTesting(null));
    final storage = UserScopedStorage();
    final retained = jsonEncode({'version': 1, 'attempts': [bound(attempt('route-origin', 10))]});
    await storage.run(() async => (await storage.open())
        .setString('ipa_practice_v1', retained));
    final local = IpaProgressService(scope: owner, remote: remote);
    addTearDown(local.dispose);
    final resolver = IpaExactReviewRecommendation(scope: owner, now: () => now,
      readReceipt: local.readLatestExactMissedReview,
      readPair: (_) async => currentPair, readSettings: () async => settings);
    final target = await launch(resolver);
    final route = userRoutes.whereType<GoRoute>()
        .singleWhere((route) => route.path == '/listening/ipa');
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (context, _) => Scaffold(body: TextButton(
        onPressed: () => context.push('/listening/ipa', extra: target),
        child: const Text('Ôn IPA')))),
      route,
    ]);
    addTearDown(router.dispose);
    requests.clear();
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.text('Ôn IPA'));
    await tester.pumpAndSettle();
    expect(find.text(pair.wordPairLabel), findsOneWidget);
    expect(find.text('Bắt đầu luyện'), findsOneWidget);
    expect(requests, isEmpty);
    expect(await storage.run(() async =>
        (await storage.open()).getString('ipa_practice_v1')), retained);
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    currentPair = null;
    await tester.tap(find.text('Ôn IPA'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa tải được bài luyện'), findsOneWidget);
    expect(find.text('Bắt đầu luyện'), findsNothing);
    expect(requests, isEmpty);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('actual typed destination $width rechecks without new practice',
        (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final before = await seed([bound(attempt('old', 10))]);
      final target = await launch(service());
      await tester.pumpWidget(MaterialApp(home: ListeningIpaScreen.forExactReview(
          launch: target, progress: progress)));
      await tester.pumpAndSettle();
      expect(find.text(pair.wordPairLabel), findsOneWidget);
      expect(find.text('Bắt đầu luyện'), findsOneWidget);
      expect(progress.attempts.length, 1);
      expect(await raw(), before);
      expect(remote.calls, 0);
      await tester.pumpWidget(const SizedBox.shrink());
      currentPair = null;
      await tester.pumpWidget(MaterialApp(home: ListeningIpaScreen.forExactReview(
          launch: target, progress: progress)));
      await tester.pumpAndSettle();
      expect(find.text('Chưa tải được bài luyện'), findsOneWidget);
      expect(find.text('Bắt đầu luyện'), findsNothing);
      expect(await raw(), before);
      expect(remote.calls, 0);
    });
  }
}
