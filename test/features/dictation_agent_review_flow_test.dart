import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/study_time_tracking.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/features/home/screens/home_screen.dart';
import 'package:studydeck_ai/features/home/widgets/home_needs_review_card.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';
import 'package:studydeck_ai/features/skills/listening/data/dictation_original_practice.dart';
import 'package:studydeck_ai/features/skills/listening/data/listening_original_practice.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_dictation_screen.dart';
import 'package:studydeck_ai/models/material_progress.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/services/dictation_score_repository.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';
import 'package:studydeck_ai/services/original_dictation_review_recommendation.dart';
import 'package:studydeck_ai/services/practice_review_deadline.dart';
import 'package:studydeck_ai/services/roadmap_preferences_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';

class _PlanRepo extends MaterialProgressRepository {
  _PlanRepo({this.due = 0}) : super(loadIpa: false);
  final int due;
  @override
  Future<MaterialProgressSnapshot> load() async => MaterialProgressSnapshot(
    modules: [for (final module in MaterialModule.values) MaterialModuleProgress(module, [])],
    dueCards: due, reviewedToday: 0, completedDecks: 0,
  );
  @override
  Future<RoadmapProgressSnapshot> loadRoadmapProgress() async => RoadmapProgressSnapshot({});
}

final exercise = DictationOriginalPractice.exercises[1];

DictationPracticeScore result(String attempt, DateTime time, {bool clean = false}) =>
    DictationPracticeScore(
      attemptId: attempt, exerciseId: exercise.id,
      exactCount: clean ? 2 : 1, checkedCount: 2,
      totalCount: exercise.sentences.length, wordMatchRatio: clean ? 1 : .5,
      completedAt: time, contentFingerprint: dictationExerciseFingerprint(exercise),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('dictation-agent-owner');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('flutter_tts'), (_) async => 1);
    messenger.setMockMethodCallHandler(const MethodChannel('xyz.luan/audioplayers.global'), (_) async => null);
    messenger.setMockMethodCallHandler(const MethodChannel('xyz.luan/audioplayers.global/events'), (_) async => null);
    messenger.setMockMethodCallHandler(const MethodChannel('xyz.luan/audioplayers'), (call) async {
      if (call.method == 'create') {
        final id = (call.arguments as Map)['playerId'];
        messenger.setMockMethodCallHandler(MethodChannel('xyz.luan/audioplayers/events/$id'), (_) async => null);
      }
      return null;
    });
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  GoRoute exactRoute() => userRoutes.whereType<GoRoute>().singleWhere(
      (r) => r.path == '/dictation/studydeck-practice');

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<GoRouter> mountPlan(WidgetTester tester, double width, bool dark,
      {int due = 0}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
    addTearDown(tester.view.reset);
    final router = GoRouter(initialLocation: '/ai/tools/agent', routes: [
      GoRoute(path: '/ai/tools/agent', builder: (_, __) => MaterialRoadmapScreen(
        agentFocused: true, repository: _PlanRepo(due: due),
        grammarCheckpointLoader: () async => null,
        planGrammarLoader: () async => [],
      )),
      exactRoute(),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      routerConfig: router,
      builder: (_, child) => MediaQuery(
        data: MediaQueryData.fromView(tester.view).copyWith(textScaler: const TextScaler.linear(1.5)),
        child: child!,
      ),
    ));
    await tester.pumpAndSettle();
    return router;
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      for (final stale in [false, true]) {
        testWidgets('Agent explicit Dictation preference and exact route at $width dark=$dark stale=$stale',
            (tester) async {
          await RoadmapPreferencesService().save(minutes: 30, skills: {});
          final repository = DictationScoreRepository();
          final weak = result('weak', DateTime.now().toUtc().subtract(const Duration(minutes: 4)));
          await repository.record(weak);
          final ledger = StudyTimeLedger();
          await ledger.add({ledger.currentDateKey: 28 * Duration.millisecondsPerMinute});
          final router = await mountPlan(tester, width, dark);
          await tap(tester, find.byTooltip('Chỉnh kế hoạch'));
          final chip = find.widgetWithText(FilterChip, 'Chép chính tả');
          expect(chip, findsOneWidget);
          await tap(tester, chip);
          await tap(tester, find.text('Lưu kế hoạch'));
          expect((await RoadmapPreferencesService().load()).skills, {'dictation'});
          await tap(tester, find.text('Xem gợi ý hôm nay'));
          expect(find.text('2/2 phút đề xuất'), findsOneWidget);
          final action = find.text('Dành 2 phút chép chính tả lại');
          expect(action, findsOneWidget);
          expect(find.textContaining(exercise.title), findsWidgets);
          expect(find.textContaining('1/2 câu đã kiểm tra'), findsOneWidget);
          expect(find.textContaining('1 câu chưa đúng'), findsOneWidget);
          expect(find.textContaining('không phải ước tính làm xong bài'), findsOneWidget);
          if (stale) {
            await repository.record(result('clean', DateTime.now().toUtc(), clean: true));
          }
          await tap(tester, action);
          if (stale) {
            expect(find.byType(ListeningDictationScreen), findsNothing);
            expect(find.textContaining('Chưa mở được bài chép chính tả'), findsOneWidget);
          } else {
            final actual = tester.widget<ListeningDictationScreen>(find.byType(ListeningDictationScreen));
            expect(actual.exercise?.id, exercise.id);
            expect(router.canPop(), isTrue);
            expect(find.text('Câu 1/5'), findsOneWidget);
            expect((await repository.readHistory()).single.toJson(), weak.toJson());
            router.pop();
            await tester.pumpAndSettle();
          }
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  for (final skills in [<String>{}, {'listening'}, {'reading'}]) {
    testWidgets('Agent does not infer Dictation preference from $skills', (tester) async {
      await RoadmapPreferencesService().save(minutes: 30, skills: skills);
      await DictationScoreRepository().record(
          result('weak', DateTime.now().toUtc().subtract(const Duration(minutes: 4))));
      await mountPlan(tester, 390, false);
      await tap(tester, find.text('Xem gợi ý hôm nay'));
      expect(find.textContaining('phút chép chính tả lại'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }



  testWidgets('Existing exact Listening review remains ahead of explicitly selected Dictation',
      (tester) async {
    await RoadmapPreferencesService().save(minutes: 30, skills: {'listening', 'dictation'});
    final now = DateTime.now().toUtc();
    await DictationScoreRepository().record(result('weak', now));
    const source = ListeningOriginalPractice.secondId;
    final listening = ListeningOriginalReceipt.fromItems(
      ListeningOriginalPractice.grade({'0:0':'deliberatelyincorrect'}, sourceId: source),
      sourceId: source, now: () => now.subtract(const Duration(minutes: 4)),
    );
    expect(await listening.saveSubmission(UserScope.instance.capture()), isTrue);
    await mountPlan(tester, 390, false);
    await tap(tester, find.text('Xem gợi ý hôm nay'));
    expect(find.textContaining('phút luyện nghe lại'), findsOneWidget);
    expect(find.textContaining('phút chép chính tả lại'), findsNothing);
  });

  testWidgets('Due cards consuming the entire allowance precede Dictation', (tester) async {
    await RoadmapPreferencesService().save(minutes: 5, skills: {'dictation'});
    await DictationScoreRepository().record(
      result('weak', DateTime.now().toUtc().subtract(const Duration(minutes: 4))));
    await mountPlan(tester, 390, false, due: 1);
    await tap(tester, find.text('Xem gợi ý hôm nay'));
    expect(find.textContaining('thẻ đến hạn đã lưu'), findsWidgets);
    expect(find.textContaining('phút chép chính tả lại'), findsNothing);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('Home exact primary Dictation review opens, preserving warmup title at $width', (tester) async {
      final repo = DictationScoreRepository();
      await repo.record(result('weak', DateTime.now().toUtc().subtract(const Duration(minutes: 4))));
      final service = OriginalDictationReviewRecommendation();
      final deadline = PracticeReviewDeadline(const Duration(seconds: 3));
      final candidate = (await service.readCandidate(deadline, DateTime.now().toUtc()))!;
      final suggestion = (await service.resolve(candidate, deadline))!;
      final owner = UserScope.instance.capture();
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => Scaffold(
          body: SingleChildScrollView(child: HomeFoundation(data: HomeSnapshot(
            streak: 0, dueCount: 0, warmup: true, ownerLease: owner,
            firstLesson: suggestion.lesson, entryCheckReason: suggestion.reason,
            reviewRecommendation: suggestion, reviewState: HomeReviewState.available,
            roadmap: const RoadmapDailyGoalSummary(
              studyTime: DailyStudyTime(), completedLessons: 0, subtitle: '',
              nextLessonId: '', nextLessonTitle: '', nextLessonRoute: '/learning',
            ),
          ))),
        )),
        exactRoute(),
      ]);
      addTearDown(router.dispose);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router,
        theme: width == 320 ? AppTheme.lightTheme : AppTheme.darkTheme,
        builder: (_, child) => MediaQuery(
          data: MediaQueryData.fromView(tester.view).copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text(suggestion.lesson.title), findsOneWidget);
      expect(find.text('Thử một bài khởi động'), findsNothing);
      await tap(tester, find.text('Chép chính tả lại'));
      expect(tester.widget<ListeningDictationScreen>(find.byType(ListeningDictationScreen)).exercise?.id, exercise.id);
      expect(tester.takeException(), isNull);
    });
  }

  for (final state in ['valid', 'denied', 'stale']) {
    testWidgets('exact Dictation route credits only validated loaded practice: $state', (tester) async {
      final scope = UserScope.instance;
      var now = DateTime.utc(2026, 12, 28, 1);
      final weak = result('weak', now.subtract(const Duration(minutes: 4)));
      var rows = [weak];
      Completer<List<DictationPracticeScore>>? held;
      final service = OriginalDictationReviewRecommendation(
        scope: scope, now: () => now,
        readHistory: () => held?.future ?? Future.value(rows),
      );
      final candidate = (await service.readCandidate(PracticeReviewDeadline(const Duration(seconds: 3)), now))!;
      final suggestion = (await service.resolve(candidate, PracticeReviewDeadline(const Duration(seconds: 3))))!;
      final observer = StudyTimeNavigatorObserver();
      var elapsed = 0;
      final ledger = StudyTimeLedger(scope: scope, now: () => now);
      final meter = StudyTimeMeter(elapsedMilliseconds: () => elapsed, wallNow: () => now);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final router = GoRouter(observers: [observer], routes: [
        GoRoute(path: '/', builder: (_, __) => const Scaffold(body: Text('Home'))),
        exactRoute(),
      ]);
      Future<void> advance(int seconds) async {
        elapsed += seconds * 1000;
        now = now.add(Duration(seconds: seconds));
        await tester.pump(Duration(seconds: seconds));
        await tester.pump();
      }
      try {
        await tester.pumpWidget(MaterialApp.router(
          routerConfig: router,
          builder: (_, child) => StudyTimeTracking(observer: observer, active: observer.active,
            ledger: ledger, meter: meter, child: child!),
        ));
        await tester.pumpAndSettle();
        expect(observer.active.value, isFalse);
        await advance(10);
        final release = Completer<List<DictationPracticeScore>>();
        held = release;
        router.push<void>(suggestion.lesson.route, extra: suggestion.lesson.extra);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(observer.active.value, isFalse);
        await advance(1);
        if (state == 'denied') rows = [weak, result('clean', now, clean: true)];
        if (state == 'stale') scope.selectForTesting('other-dictation-owner');
        held = null;
        release.complete(rows);
        await tester.pumpAndSettle();
        expect(observer.active.value, state == 'valid');
        expect(find.byType(ListeningDictationScreen), state == 'valid' ? findsOneWidget : findsNothing);
        await advance(10);
        router.pop();
        await tester.pumpAndSettle();
        expect(observer.active.value, isFalse);
        await advance(10);
        final checked = state == 'stale' ? StudyTimeLedger(scope: scope, now: () => now) : ledger;
        final actual = await tester.runAsync(() => checked.today());
        expect(actual?.milliseconds ?? 0, state == 'valid' ? 10000 : 0);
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
