import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/routes/study_time_tracking.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/home/screens/home_screen.dart';
import 'package:studydeck_ai/features/home/widgets/home_needs_review_card.dart';
import 'package:studydeck_ai/features/onboarding/domain/practice_priority.dart';
import 'package:studydeck_ai/features/skills/listening/data/listening_original_practice.dart';
import 'package:studydeck_ai/features/skills/listening/data/dictation_original_practice.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_test_screen.dart';
import 'package:studydeck_ai/services/entry_check_recommendation.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/services/original_listening_review_recommendation.dart';
import 'package:studydeck_ai/services/original_dictation_review_recommendation.dart';
import 'package:studydeck_ai/services/dictation_score_repository.dart';
import 'package:studydeck_ai/services/practice_review_deadline.dart';
import 'package:studydeck_ai/services/recommendation_service.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';
import 'package:studydeck_ai/services/vocabulary_review_recommendation.dart';
import 'package:studydeck_ai/shared/widgets/learn_hub.dart';

const first = ListeningOriginalPractice.id;
const second = ListeningOriginalPractice.secondId;
final now = DateTime.utc(2026, 12, 28);
final yesterday = now.subtract(const Duration(days: 1));
final newer = now.subtract(const Duration(hours: 1));

ListeningOriginalReceipt receipt(String id, DateTime timestamp, {
    bool clean = false, bool blank = false}) {
  final q = ListeningOriginalPractice.requireSource(id).sections.first.questions.first;
  final answers = <String, String>{
    if (!blank) '0:0': clean ? q.correctAnswer : 'deliberatelyincorrect',
  };
  return ListeningOriginalReceipt.fromItems(
    ListeningOriginalPractice.grade(answers, sourceId: id),
    sourceId: id, now: () => timestamp);
}

PracticeReviewDeadline deadline() =>
    PracticeReviewDeadline(const Duration(seconds: 3));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('listening-review-owner');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('flutter_tts'), (_) async => 1);
    messenger.setMockMethodCallHandler(const MethodChannel('xyz.luan/audioplayers.global'), (_) async => null);
    messenger.setMockMethodCallHandler(const MethodChannel('xyz.luan/audioplayers.global/events'), (_) async => null);
    messenger.setMockMethodCallHandler(const MethodChannel('xyz.luan/audioplayers'), (call) async {
      if (call.method == 'create') {
        final id = (call.arguments as Map)['playerId'];
        messenger.setMockMethodCallHandler(
          MethodChannel('xyz.luan/audioplayers/events/$id'), (_) async => null);
      }
      return null;
    });
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  final scope = UserScope.instance;
  OriginalListeningReviewRecommendation resolver() =>
      OriginalListeningReviewRecommendation(now: () => now);
  Future<void> submit(ListeningOriginalReceipt value) async {
    expect(await value.saveSubmission(scope.capture()), isTrue);
  }
  Future<EntryCheckRecommendation> recommendation(
      OriginalListeningReviewRecommendation service) async {
    final candidate = (await service.readCandidate(deadline(), now))!;
    return (await service.resolve(candidate, deadline()))!;
  }

  test('legacy first only never automatically becomes recent review', () async {
    final legacy = receipt(first, yesterday);
    expect(await legacy.saveFirst(scope.capture()), isTrue);
    expect(await ListeningOriginalReceipt.loadFirst(scope), isNotNull);
    expect(await ListeningOriginalReceipt.loadLatestAll(scope), isEmpty);
    expect(await resolver().readCandidate(deadline(), now), isNull);
  });

  test('real latest and immutable first are different owner scoped keys', () async {
    final original = receipt(first, yesterday);
    final clean = receipt(first, newer, clean: true);
    await submit(original);
    await submit(clean);
    final earliest = (await ListeningOriginalReceipt.loadFirst(scope))!;
    final latest = (await ListeningOriginalReceipt.loadLatest(scope))!;
    expect(ListeningOriginalReceipt.same(earliest, original), isTrue);
    expect(ListeningOriginalReceipt.same(latest, clean), isTrue);
    expect(await resolver().readCandidate(deadline(), now), isNull);
    await submit(original); // delayed retry must not resurrect stale wrong
    expect(ListeningOriginalReceipt.same(await ListeningOriginalReceipt.loadLatest(scope), clean), isTrue);
  });

  test('two exact sources retained, latest wrong set two and honest reason', () async {
    await submit(receipt(first, yesterday));
    final newerWrong = receipt(second, newer);
    await submit(newerWrong);
    final service = resolver();
    final selected = await service.readCandidate(deadline(), now);
    expect(ListeningOriginalReceipt.same(selected, newerWrong), isTrue);
    final suggestion = await recommendation(service);
    expect(suggestion.lesson.id, second);
    expect(suggestion.lesson.title, 'Luyện nghe StudyDeck 2');
    expect(suggestion.lesson.route, '/listening/studydeck-practice');
    expect(suggestion.reason, contains('0/1 câu đã trả lời'));
    expect(suggestion.reason, contains('1 câu sai'));
    expect(suggestion.reason, contains('39 câu bỏ trống'));
    expect(suggestion.reason, isNot(contains('Band')));
    final launch = suggestion.lesson.extra as OriginalListeningReviewLaunch;
    expect(await launch.revalidate(), isTrue);
    await submit(receipt(second, now, blank: true));
    expect(await launch.revalidate(), isFalse);
    expect((await service.readCandidate(deadline(), now))?.sourceId, first);
    expect((await ListeningOriginalReceipt.loadFirst(scope, sourceId: second))!.wrong, 1);
  });

  test('latest blanks and future/old scores do not justify review', () async {
    await submit(receipt(first, yesterday));
    await submit(receipt(first, newer, blank: true));
    await submit(receipt(second, now.subtract(const Duration(days: 15))));
    expect(await resolver().readCandidate(deadline(), now), isNull);
    await submit(receipt(second, now.add(const Duration(seconds: 1))));
    expect(await resolver().readCandidate(deadline(), now), isNull);
  });

  test('same timestamp conflicting receipts cannot re-expose old wrong', () async {
    final wrong = receipt(first, yesterday);
    await submit(wrong);
    await submit(receipt(first, yesterday, clean: true));
    expect(await ListeningOriginalReceipt.loadLatest(scope), isNull);
    await submit(wrong); // exact retry of ambiguous timestamp remains blocked
    expect(await resolver().readCandidate(deadline(), now), isNull);
    expect((await ListeningOriginalReceipt.loadFirst(scope))!.wrong, 1);
    await submit(receipt(first, newer));
    expect((await resolver().readCandidate(deadline(), now))!.wrong, 1);
  });

  test('equal-time wrong across independent sources abstains', () async {
    await submit(receipt(first, yesterday));
    await submit(receipt(second, yesterday));
    expect(await resolver().readCandidate(deadline(), now), isNull);
  });

  test('malformed latest source version or counts fail closed', () async {
    final storage = UserScopedStorage(scope: scope);
    const key = 'listening:$first:latest:v1';
    await submit(receipt(first, yesterday));
    final fingerprint = ListeningOriginalPractice.contentFingerprint(first);
    for (final corrupt in [
      {'kind': 'legacy-first', 'source': first, 'total': 40, 'correct': 0,
        'wrong': 1, 'blank': 39, 'submittedAt': newer.toIso8601String()},
      {'kind': 'studydeck-listening-latest-v1', 'source': second, 'total': 40,
        'correct': 0, 'wrong': 1, 'blank': 39, 'submittedAt': newer.toIso8601String()},
      {'kind': 'studydeck-listening-latest-v1', 'source': first, 'total': 40,
        'correct': 0, 'wrong': 1, 'blank': 40, 'submittedAt': newer.toIso8601String()},
    ]) {
      await storage.run(() async => (await storage.open()).setString(key, jsonEncode({...corrupt, 'fingerprint': fingerprint})));
      await expectLater(ListeningOriginalReceipt.loadLatestAll(scope), throwsA(isA<FormatException>()));
      expect(await VocabularyReviewRecommendation(decks: {}, now: () => now)
          .suggest({}, listening: resolver()), isNull);
    }
  });

  test('changed canonical fingerprint refuses old recommendation and real new submission replaces it', () async {
    await submit(receipt(first, yesterday));
    final service = resolver();
    final launch = (await recommendation(service)).lesson.extra as OriginalListeningReviewLaunch;
    final original = ListeningOriginalPractice.contentFingerprint(first);
    final other = ListeningOriginalPractice.contentFingerprint(second);
    expect(original, matches(r'^[0-9a-f]{64}$'));
    expect(original, isNot(other));
    final storage = UserScopedStorage(scope: scope);
    const key = 'listening:$first:latest:v1';
    await storage.run(() async {
      final prefs = await storage.open();
      final row = jsonDecode(prefs.getString(key)!) as Map<String, dynamic>;
      expect(row['fingerprint'], original);
      row['fingerprint'] = other;
      await prefs.setString(key, jsonEncode(row));
    });
    expect(await ListeningOriginalReceipt.loadLatest(scope), isNull);
    expect(await service.readCandidate(deadline(), now), isNull);
    expect(await launch.revalidate(), isFalse);
    expect((await ListeningOriginalReceipt.loadFirst(scope))!.wrong, 1);
    await submit(receipt(first, newer));
    expect((await service.readCandidate(deadline(), now))!.wrong, 1);
  });

  test('guest, different owner, old A-B-A lease cannot save or resolve', () async {
    await submit(receipt(second, yesterday));
    final lease = scope.capture();
    final launch = (await recommendation(resolver())).lesson.extra as OriginalListeningReviewLaunch;
    scope.selectForTesting('another-owner');
    expect(await ListeningOriginalReceipt.loadLatestAll(scope), isEmpty);
    expect(await launch.revalidate(), isFalse);
    scope.selectForTesting('listening-review-owner');
    expect(await launch.revalidate(), isFalse);
    await expectLater(receipt(second, newer).saveSubmission(lease), throwsA(isA<UserScopeException>()));
    scope.selectForTesting(null);
    expect(await receipt(second, newer).saveSubmission(scope.capture()), isFalse);
    expect(await ListeningOriginalReceipt.loadLatestAll(scope), isEmpty);
  });

  test('shared selector excludes original Listening owner and foreign scope', () async {
    await submit(receipt(second, yesterday));
    final shared = VocabularyReviewRecommendation(decks: {}, now: () => now);
    expect(await shared.suggest({}), isNull);
    final suggest = await shared.suggest({}, listening: resolver());
    expect(suggest, isNull);
    final other = UserScope.forTesting()..selectForTesting('foreign-scope');
    addTearDown(other.dispose);
    final foreign = OriginalListeningReviewRecommendation(scope: other,
        now: () => now, readLatest: () async => [receipt(second, yesterday)]);
    expect(await shared.suggest({}, listening: foreign), isNull);
  });

  test('shared selector ignores both retired Listening and Dictation sources', () async {
    await submit(receipt(second, yesterday));
    final exercise = DictationOriginalPractice.exercises.first;
    var dictationDate = newer;
    final dictation = OriginalDictationReviewRecommendation(now: () => now,
      readHistory: () async => [
        DictationPracticeScore(attemptId: 'review-fixture',
          exerciseId: exercise.id, exactCount: 1, checkedCount: 2,
          totalCount: exercise.sentences.length, wordMatchRatio: .5,
          completedAt: dictationDate,
          contentFingerprint: dictationExerciseFingerprint(exercise)),
      ]);
    final shared = VocabularyReviewRecommendation(decks: {}, now: () => now);
    final dictationFirst = await shared.suggest({}, listening: resolver(), dictation: dictation);
    expect(dictationFirst, isNull);
    dictationDate = yesterday.subtract(const Duration(hours: 1));
    final listeningFirst = await shared.suggest({}, listening: resolver(), dictation: dictation);
    expect(listeningFirst, isNull);
  });

  test('pending read cannot cross account changes or exceed shared deadline', () async {
    final pending = Completer<List<ListeningOriginalReceipt>>();
    final service = OriginalListeningReviewRecommendation(now: () => now,
        readLatest: () => pending.future);
    final result = service.readCandidate(deadline(), now);
    final expectation = expectLater(result, throwsA(isA<UserScopeException>()));
    scope.selectForTesting('other-owner');
    pending.complete([receipt(second, yesterday)]);
    await expectation;
    scope.selectForTesting('listening-review-owner');

    final never = Completer<List<ListeningOriginalReceipt>>();
    final timed = OriginalListeningReviewRecommendation(now: () => now,
        readLatest: () => never.future);
    final shared = VocabularyReviewRecommendation(decks: {}, now: () => now,
        maxWait: const Duration(milliseconds: 20));
    expect(await shared.suggest({}, listening: timed), isNull);
    never.complete([]);
  });

  test('Listening filter separate from Dictation and old callbacks, due/resume first', () async {
    final calls = <(bool, bool)>[];
    const selected = EntryCheckRecommendation(
      FirstLessonSuggestion(id: second, title: 'Listening fixture',
        route: '/listening/studydeck-practice'), 'Fixture');
    final service = RecommendationService(
      recommender: EntryCheckRecommender(catalog: (_) async => [], firstLesson: FirstLessonService(load: (_) async => null)),
      practiceReviewWithListening: (_, grammar, reading, dictation, listening) async {
        calls.add((dictation, listening));
        return selected;
      },
    );
    expect(await service.suggest(roadmapSkills: {'listening'}), isNull);
    expect(await service.suggest(priority: PracticePriority.listening), isNull);
    expect(await service.suggest(roadmapSkills: {'dictation'}), isNull);
    expect(await service.suggest(priority: PracticePriority.reading), isNull);
    expect(await service.suggest(), isNull);
    expect(await service.suggest(roadmapSkills: {'listening'}, hasContinuing: true), isNull);
    expect(await service.suggest(roadmapSkills: {'listening'}, dueCount: 2), isNull);
    expect(calls, [(false,true),(false,true),(true,false),(false,false),(true,true)]);

    var legacyCalls = 0;
    final old = RecommendationService(
      recommender: EntryCheckRecommender(catalog: (_) async => [], firstLesson: FirstLessonService(load: (_) async => null)),
      practiceReviewWithDictation: (_, __, ___, ____) async {
        legacyCalls++;
        return selected;
      });
    final fallback = await old.suggest(roadmapSkills: {'listening'});
    expect(legacyCalls, 0);
    expect(fallback, isNull);
  });

  GoRoute reviewRoute() => userRoutes.whereType<GoRoute>().singleWhere(
      (route) => route.path == '/listening/studydeck-practice');

  Future<void> mount(WidgetTester tester, GoRouter router, double width, Brightness brightness) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 844);
    addTearDown(tester.view.reset);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: brightness == Brightness.light ? AppTheme.lightTheme : AppTheme.darkTheme,
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
        child: child!,
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<EntryCheckRecommendation> realSuggestion(WidgetTester tester) async =>
      (await tester.runAsync(() async {
        await submit(receipt(second, yesterday));
        return recommendation(resolver());
      }))!;

  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
      testWidgets('Home hides original Listening review and score $width $brightness', (tester) async {
        final suggest = await realSuggestion(tester);
        final router = GoRouter(routes: [
          GoRoute(path: '/', builder: (_, __) => Scaffold(
            body: HomeNeedsReviewCard(state: HomeReviewState.available,
              ownerLease: scope.capture(), recommendation: suggest))),
          reviewRoute(),
      GoRoute(path: '/listening', builder: (_, __) => const Scaffold(body: Text('Published listening catalog'))),
          GoRoute(path: '/learning', builder: (_, __) => const Text('Learning')),
        ]);
        await mount(tester, router, width, brightness);
        expect(find.textContaining('1 câu sai'), findsNothing);
        await tester.tap(find.text('Bài cần ôn lại'));
        await tester.pumpAndSettle();
        expect(router.canPop(), isFalse);
        expect(find.byType(ListeningTestScreen), findsNothing);
        expect(find.text('Luyện nghe StudyDeck 2'), findsNothing);
        expect(find.byKey(const ValueKey('original-listening-score')), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('new clean receipt before route makes old review unavailable $width $brightness', (tester) async {
        final suggest = await realSuggestion(tester);
        await tester.runAsync(() => submit(receipt(second, newer, clean: true)));
        final router = GoRouter(routes: [
          GoRoute(path: '/', builder: (context, _) => Scaffold(body:
            TextButton(onPressed: () => context.push(suggest.lesson.route, extra: suggest.lesson.extra),
                child: const Text('Open old')))),
          reviewRoute(),
      GoRoute(path: '/listening', builder: (_, __) => const Scaffold(body: Text('Published listening catalog'))),
          GoRoute(path: '/learning', builder: (_, __) => const Text('Learning')),
        ]);
        await mount(tester, router, width, brightness);
        await tester.tap(find.text('Open old'));
        await tester.pumpAndSettle();
        expect(find.byType(ListeningTestScreen), findsNothing);
        expect(find.text('Published listening catalog'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }


  for (final source in [first, second]) {
    for (final state in ['valid', 'denied', 'stale']) {
      for (final width in [320.0, 390.0]) {
        testWidgets('retired Listening review $source never credits practice at $width: $state',
            (tester) async {
          var wall = now;
          final wrong = receipt(source, wall.subtract(const Duration(minutes: 4)));
          var rows = [wrong];
          Completer<List<ListeningOriginalReceipt>>? held;
          final service = OriginalListeningReviewRecommendation(
            scope: scope, now: () => wall,
            readLatest: () => held?.future ?? Future.value(rows),
          );
          final selected = (await service.readCandidate(deadline(), wall))!;
          final suggestion = (await service.resolve(selected, deadline()))!;
          final observer = StudyTimeNavigatorObserver();
          var elapsed = 0;
          final ledger = StudyTimeLedger(scope: scope, now: () => wall);
          final meter = StudyTimeMeter(elapsedMilliseconds: () => elapsed, wallNow: () => wall);
          tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
          tester.view.devicePixelRatio = 1;
          // Match the existing route's 844dp fixture height to isolate time readiness.
          // The separately reproduced 320×640 compact overflow belongs to
          // the Listening screen layout, not this route-phase correction.
          tester.view.physicalSize = Size(width, 844);
          addTearDown(tester.view.reset);
          final router = GoRouter(observers: [observer], routes: [
            GoRoute(path: '/', builder: (_, __) => Scaffold(
              body: HomeNeedsReviewCard(state: HomeReviewState.available,
                ownerLease: scope.capture(), recommendation: suggestion),
            )),
            reviewRoute(),
      GoRoute(path: '/listening', builder: (_, __) => const Scaffold(body: Text('Published listening catalog'))),
          ]);
          Future<void> advance(int seconds) async {
            elapsed += seconds * 1000;
            wall = wall.add(Duration(seconds: seconds));
            await tester.pump(Duration(seconds: seconds));
            await tester.pump();
          }
          try {
            await tester.pumpWidget(MaterialApp.router(
              routerConfig: router,
              theme: width == 320 ? AppTheme.lightTheme : AppTheme.darkTheme,
              builder: (_, child) => MediaQuery(
                data: MediaQueryData.fromView(tester.view).copyWith(textScaler: const TextScaler.linear(1.5)),
                child: StudyTimeTracking(observer: observer, active: observer.active,
                  ledger: ledger, meter: meter, child: child!),
              ),
            ));
            await tester.pumpAndSettle();
            expect(observer.active.value, isFalse);
            await advance(10);
            final release = Completer<List<ListeningOriginalReceipt>>();
            held = release;
            await tester.tap(find.text('Bài cần ôn lại'));
            await tester.pumpAndSettle();
            expect(router.canPop(), isFalse);
            router.push<void>(suggestion.lesson.route, extra: suggestion.lesson.extra);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            expect(observer.active.value, isFalse, reason: 'Held review validation is not learning');
            await advance(1);
            if (state == 'denied') rows = [receipt(source, wall, clean: true)];
            if (state == 'stale') scope.selectForTesting('other-listening-owner');
            held = null;
            release.complete(rows);
            await tester.pumpAndSettle();
            expect(observer.active.value, isFalse);
            expect(find.byType(ListeningTestScreen), findsNothing);
            expect(find.text('Published listening catalog'), findsOneWidget);
            await advance(10);
            router.pop();
            await tester.pumpAndSettle();
            expect(observer.active.value, isFalse);
            await advance(10);
            final checked = state == 'stale' ? StudyTimeLedger(scope: scope, now: () => wall) : ledger;
            final actual = await tester.runAsync(() => checked.today());
            expect(actual?.milliseconds ?? 0, 0);
            expect(tester.takeException(), isNull);
          } finally {
            await tester.pumpWidget(const SizedBox.shrink());
            router.dispose();
            observer.active.dispose();
            observer.revision.dispose();
          }
        });
      }
    }
  }

  testWidgets('old A-B-A typed launch cannot enter review route', (tester) async {
    final suggest = await realSuggestion(tester);
    scope.selectForTesting('other');
    scope.selectForTesting('listening-review-owner');
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (context, _) => Scaffold(body:
        TextButton(onPressed: () => context.push(suggest.lesson.route, extra: suggest.lesson.extra),
          child: const Text('Open stale')))),
      reviewRoute(),
      GoRoute(path: '/listening', builder: (_, __) => const Scaffold(body: Text('Published listening catalog'))),
      GoRoute(path: '/learning', builder: (_, __) => const Text('Learning')),
    ]);
    await mount(tester, router, 320, Brightness.dark);
    await tester.tap(find.text('Open stale'));
    await tester.pumpAndSettle();
    expect(find.byType(ListeningTestScreen), findsNothing);
    expect(find.text('Published listening catalog'), findsOneWidget);
  });

  testWidgets('Home fallback cannot outrank due cards or expose retired listening', (tester) async {
    final suggest = await realSuggestion(tester);
    final lease = scope.capture();
    HomeSnapshot snapshot(int due) => HomeSnapshot(
      streak: 0, dueCount: due, ownerLease: lease,
      firstLesson: suggest.lesson, reviewRecommendation: suggest,
      reviewState: HomeReviewState.available,
      roadmap: const RoadmapDailyGoalSummary(
        studyTime: DailyStudyTime(goalMinutes: 15), completedLessons: 0,
        subtitle: '', nextLessonId: '', nextLessonTitle: '', nextLessonRoute: '/learning'));
    final current = ValueNotifier(snapshot(0));
    addTearDown(current.dispose);
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => Scaffold(body: SingleChildScrollView(
        child: ValueListenableBuilder<HomeSnapshot>(valueListenable: current,
          builder: (_, data, __) => HomeFoundation(data: data))))),
      reviewRoute(),
      GoRoute(path: '/listening', builder: (_, __) => const Scaffold(body: Text('Published listening catalog'))),
      GoRoute(path: '/learning', builder: (_, __) => const Text('Learning')),
      GoRoute(path: '/flashcard-review', builder: (_, __) => const Text('Due cards')),
    ]);
    await mount(tester, router, 390, Brightness.light);
    expect(find.text('Chọn bài'), findsOneWidget);
    final action = tester.widget<HubAction>(find.byWidgetPredicate(
      (w) => w is HubAction && w.label == 'Chọn bài'));
    current.value = snapshot(3);
    await tester.pumpAndSettle();
    action.onPressed();
    await tester.pumpAndSettle();
    expect(router.canPop(), isFalse);
    expect(find.text('Ôn ngay'), findsOneWidget);
    current.value = snapshot(0);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Chọn bài'));
    await tester.tap(find.text('Chọn bài'));
    await tester.pumpAndSettle();
    expect(find.text('Learning'), findsOneWidget);
    expect(find.byType(ListeningTestScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
