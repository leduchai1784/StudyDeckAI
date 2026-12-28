import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/home/widgets/home_needs_review_card.dart';
import 'package:studydeck_ai/features/skills/listening/data/dictation_original_practice.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_dictation_screen.dart';
import 'package:studydeck_ai/features/onboarding/domain/practice_priority.dart';
import 'package:studydeck_ai/services/dictation_score_repository.dart';
import 'package:studydeck_ai/services/entry_check_recommendation.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/services/original_dictation_review_recommendation.dart';
import 'package:studydeck_ai/services/practice_review_deadline.dart';
import 'package:studydeck_ai/services/recommendation_service.dart';
import 'package:studydeck_ai/services/vocabulary_review_recommendation.dart';

final now = DateTime.utc(2026, 12, 27);
final station = DictationOriginalPractice.exercises[0];
final campus = DictationOriginalPractice.exercises[1];
final market = DictationOriginalPractice.exercises[2];

DictationPracticeScore receipt(String id, {String? exerciseId,
    int checked = 2, int exact = 1, DateTime? date, String? fingerprint}) {
  final source = DictationOriginalPractice.exerciseById(exerciseId ?? station.id);
  return DictationPracticeScore(
    attemptId: id,
    exerciseId: exerciseId ?? station.id,
    exactCount: exact,
    checkedCount: checked,
    totalCount: 5,
    wordMatchRatio: .5,
    completedAt: date ?? now.subtract(const Duration(days: 1)),
    contentFingerprint: fingerprint ?? (source == null ? null : dictationExerciseFingerprint(source)),
  );
}

PracticeReviewDeadline deadline() => PracticeReviewDeadline(const Duration(seconds: 3));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('original-dictation-review-owner');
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

  OriginalDictationReviewRecommendation resolver(List<DictationPracticeScore> Function() rows) =>
      OriginalDictationReviewRecommendation(now: () => now, readHistory: () async => rows());

  test('latest genuine incorrect checked response, not unattempted blanks or external source', () async {
    final wrong = receipt('wrong');
    final source = resolver(() => [
      receipt('unrelated', exerciseId: 'remote-station',
          date: now.subtract(const Duration(hours: 1))),
      receipt('clean-partial', exerciseId: market.id, exact: 1, checked: 1,
          date: now.subtract(const Duration(hours: 2))),
      wrong,
    ]);
    final candidate = await source.readCandidate(deadline(), now);
    expect(candidate?.attemptId, wrong.attemptId);
    final recommendation = await source.resolve(candidate!, deadline());
    expect(recommendation?.lesson.id, station.id);
    expect(recommendation?.lesson.route, '/dictation/studydeck-practice');
    expect(recommendation?.reason, contains('1/2 câu đã kiểm tra'));
    expect(recommendation?.reason, contains('2/5 câu của bài'));
    expect(recommendation?.reason, contains('1 câu chưa đúng'));
    expect(recommendation?.lesson.extra, isA<OriginalDictationReviewLaunch>());
  });

  test('latest clean, changed fingerprint or equal-time conflicting evidence suppress old wrong', () async {
    final wrong = receipt('old');
    for (final later in [
      receipt('clean', exact: 2, date: now.subtract(const Duration(hours: 1))),
      receipt('changed', fingerprint: 'b' * 64,
          date: now.subtract(const Duration(hours: 1))),
      receipt('future', date: now.add(const Duration(minutes: 1))),
      receipt('tie', exact: 2, date: wrong.completedAt),
    ]) {
      final service = resolver(() => [wrong, later]);
      expect(await service.readCandidate(deadline(), now), isNull);
    }
    expect(await resolver(() => [
      receipt('stale', date: now.subtract(const Duration(days: 15))),
    ]).readCandidate(deadline(), now), isNull);
  });

  test('latest exact candidate recency across themes and launch revalidation', () async {
    var rows = [
      receipt('older-station'),
      receipt('newer-campus', exerciseId: campus.id,
          date: now.subtract(const Duration(hours: 1))),
    ];
    final service = resolver(() => rows);
    final candidate = (await service.readCandidate(deadline(), now))!;
    expect(candidate.exerciseId, campus.id);
    final suggestion = (await service.resolve(candidate, deadline()))!;
    final launch = suggestion.lesson.extra as OriginalDictationReviewLaunch;
    expect(await launch.revalidate(), isTrue);
    rows = [...rows, receipt('newest-clean', exerciseId: campus.id, exact: 2,
        date: now.subtract(const Duration(minutes: 1)))];
    expect(await launch.revalidate(), isFalse);
  });

  testWidgets('actual Home hides historical original Dictation review route',
      (tester) async {
    final source = resolver(() => [receipt('valid', exerciseId: campus.id)]);
    final recommendation = (await tester.runAsync(() async {
      final candidate = (await source.readCandidate(deadline(), now))!;
      return (await source.resolve(candidate, deadline()))!;
    }))!;
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => Scaffold(
        body: HomeNeedsReviewCard(state: HomeReviewState.available,
          ownerLease: UserScope.instance.capture(), recommendation: recommendation),
      )),
      ...userRoutes.whereType<GoRoute>().where(
        (route) => route.path == '/dictation/studydeck-practice'),
      GoRoute(path: '/learning', builder: (_, __) => const Scaffold(body: Text('Learning'))),
      GoRoute(path: '/dictation', builder: (_, __) => const Scaffold(body: Text('Published dictation catalog'))),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: AppTheme.lightTheme, routerConfig: router,
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('1/2 câu đã kiểm tra'), findsNothing);
    await tester.tap(find.text('Bài cần ôn lại'));
    await tester.pumpAndSettle();
    expect(find.byType(ListeningDictationScreen), findsNothing);
    expect(router.canPop(), isFalse);
  });

  test('same shared review deadline and source-specific optional gate', () async {
    final dictation = resolver(() => [receipt('valid')]);
    final service = VocabularyReviewRecommendation(decks: {}, now: () => now);
    expect(await service.suggest({}), isNull);
    final suggestion = await service.suggest({}, dictation: dictation);
    expect(suggestion, isNull);
    final other = UserScope.forTesting()..selectForTesting('other-scope');
    try {
      final foreign = OriginalDictationReviewRecommendation(scope: other,
        now: () => now, readHistory: () async => [receipt('foreign')]);
      expect(await service.suggest({}, dictation: foreign), isNull);
    } finally {
      other.dispose();
    }
  });

  test('Dictation filter is explicit or no preference, not IELTS Listening', () async {
    final calls = <bool>[];
    final service = RecommendationService(
      practiceReviewWithDictation: (_, grammar, reading, dictation) async {
        calls.add(dictation);
        return const EntryCheckRecommendation(
          FirstLessonSuggestion(id: 'fixture', title: 'Fixture', route: '/dictation'),
          'Fixture',
        );
      },
    );
    await service.suggest(roadmapSkills: {'dictation'});
    await service.suggest(roadmapSkills: {'listening'});
    await service.suggest(priority: PracticePriority.listening);
    await service.suggest(roadmapSkills: {'reading'});
    await service.suggest();
    expect(calls, [true, false, true]);
  });

  Future<void> mount(WidgetTester tester, GoRouter router,
      double width, Brightness brightness) async {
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

  GoRoute getRoute() => userRoutes.whereType<GoRoute>().singleWhere(
      (route) => route.path == '/dictation/studydeck-practice');

  Future<EntryCheckRecommendation> actualSuggestion(
      WidgetTester tester, OriginalDictationReviewRecommendation service) async =>
      (await tester.runAsync(() async {
        final candidate = (await service.readCandidate(deadline(), now))!;
        return (await service.resolve(candidate, deadline()))!;
      }))!;

  testWidgets('historical Dictation has no Home CTA', (tester) async {
    final recommendation = await actualSuggestion(tester, resolver(() => [receipt('same')]));
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => Scaffold(
        body: HomeNeedsReviewCard(state: HomeReviewState.available,
          ownerLease: UserScope.instance.capture(), recommendation: recommendation,
          primaryLesson: recommendation.lesson),
      )),
      getRoute(),
      GoRoute(path: '/learning', builder: (_, __) => const Scaffold(body: Text('Learning'))),
      GoRoute(path: '/dictation', builder: (_, __) => const Scaffold(body: Text('Published dictation catalog'))),
    ]);
    await mount(tester, router, 390, Brightness.light);
    expect(find.textContaining('Bài này đã được gợi ý ở trên'), findsNothing);
    expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
    await tester.tap(find.text('Bài cần ôn lại'));
    await tester.pumpAndSettle();
    expect(find.byType(ListeningDictationScreen), findsNothing);
  });

  testWidgets('same account A-B-A retired launch opens published catalog only',
      (tester) async {
    final recommendation = await actualSuggestion(tester, resolver(() => [receipt('stale-owner')]));
    UserScope.instance.selectForTesting('original-dictation-review-other');
    UserScope.instance.selectForTesting('original-dictation-review-owner');
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (context, state) => Scaffold(
        body: TextButton(onPressed: () => routerPush(context, recommendation),
          child: const Text('Open stale')),
      )),
      getRoute(),
      GoRoute(path: '/learning', builder: (_, __) => const Scaffold(body: Text('Learning'))),
      GoRoute(path: '/dictation', builder: (_, __) => const Scaffold(body: Text('Published dictation catalog'))),
    ]);
    await mount(tester, router, 320, Brightness.dark);
    await tester.tap(find.text('Open stale'));
    await tester.pumpAndSettle();
    expect(find.byType(ListeningDictationScreen), findsNothing);
    expect(find.text('Published dictation catalog'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
      testWidgets('Home hides exact original theme $width $brightness',
          (tester) async {
        final service = resolver(() => [receipt('valid', exerciseId: campus.id)]);
        final recommendation = await actualSuggestion(tester, service);
        final router = GoRouter(routes: [
          GoRoute(path: '/', builder: (_, __) => Scaffold(
            body: HomeNeedsReviewCard(state: HomeReviewState.available,
              ownerLease: UserScope.instance.capture(), recommendation: recommendation),
          )),
          getRoute(),
          GoRoute(path: '/learning', builder: (_, __) => const Scaffold(body: Text('Learning'))),
      GoRoute(path: '/dictation', builder: (_, __) => const Scaffold(body: Text('Published dictation catalog'))),
        ]);
        await mount(tester, router, width, brightness);
        expect(find.textContaining('1/2 câu đã kiểm tra'), findsOneWidget);
        await tester.tap(find.text('Bài cần ôn lại'));
        await tester.pumpAndSettle();
        expect(find.byType(ListeningDictationScreen), findsNothing);
        expect(find.text('StudyDeck · Trường học'), findsNothing);
        expect(router.canPop(), isFalse);
        expect(tester.takeException(), isNull);
      });

      testWidgets('new clean result before route prevents old Dictation review $width $brightness',
          (tester) async {
        var rows = [receipt('valid')];
        final recommendation = await actualSuggestion(tester, resolver(() => rows));
        rows = [...rows, receipt('clean', exact: 2,
            date: now.subtract(const Duration(minutes: 1)))];
        final router = GoRouter(routes: [
          GoRoute(path: '/', builder: (context, state) => Scaffold(
            body: TextButton(onPressed: () =>
              routerPush(context, recommendation), child: const Text('Open old')),
          )),
          getRoute(),
          GoRoute(path: '/learning', builder: (_, __) => const Scaffold(body: Text('Learning'))),
      GoRoute(path: '/dictation', builder: (_, __) => const Scaffold(body: Text('Published dictation catalog'))),
        ]);
        await mount(tester, router, width, brightness);
        await tester.tap(find.text('Open old'));
        await tester.pumpAndSettle();
        expect(find.byType(ListeningDictationScreen), findsNothing);
        expect(find.text('Published dictation catalog'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}

void routerPush(BuildContext context, EntryCheckRecommendation recommendation) =>
    context.push(recommendation.lesson.route, extra: recommendation.lesson.extra);
