import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/study_time_tracking.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/grammar/data/grammar_original_practice.dart';
import 'package:studydeck_ai/features/grammar/screens/grammar_original_practice_screen.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/features/home/screens/home_screen.dart';
import 'package:studydeck_ai/features/home/widgets/home_needs_review_card.dart';
import 'package:studydeck_ai/models/material_progress.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/services/grammar_original_receipts.dart';
import 'package:studydeck_ai/services/grammar_study_checkpoint_repository.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';
import 'package:studydeck_ai/services/original_grammar_review_recommendation.dart';
import 'package:studydeck_ai/services/practice_review_deadline.dart';
import 'package:studydeck_ai/services/roadmap_preferences_service.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';
import 'package:studydeck_ai/services/study_plan_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';

const lesson = 'grm_01_word_forms';
const section = 'grm-word-forms_sub_1';
const another = 'grm-word-forms_sub_2';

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

GrammarOriginalReceipt result(DateTime time, {bool clean = false, String sid = section}) {
  final q = GrammarOriginalPractice.questionsFor(lesson, sid).first;
  return GrammarOriginalReceipt.fromAnswers(
    attemptId: GrammarOriginalReceipt.newAttemptId(), lessonId: lesson,
    sectionId: sid, receivedAt: time,
    answers: {0: clean ? q.correctIndex : (q.correctIndex + 1) % q.options.length},
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('grammar-agent-owner');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  GoRoute exactRoute() => userRoutes.whereType<GoRoute>().singleWhere(
      (r) => r.path == '/grammar/studydeck-practice');

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<GoRouter> mountPlan(WidgetTester tester, double width, bool dark,
      {int due = 0, GrammarStudyCheckpoint? checkpoint,
      List<StudyPlanLesson> catalog = const []}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
    addTearDown(tester.view.reset);
    final router = GoRouter(initialLocation: '/ai/tools/agent', routes: [
      GoRoute(path: '/ai/tools/agent', builder: (_, __) => MaterialRoadmapScreen(
        agentFocused: true, repository: _PlanRepo(due: due),
        grammarCheckpointLoader: () async => checkpoint,
        planGrammarLoader: () async => catalog,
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
        testWidgets('Agent explicit Grammar preference and exact local section at $width dark=$dark stale=$stale',
            (tester) async {
          await RoadmapPreferencesService().save(minutes: 30, skills: {'grammar'});
          final repository = GrammarOriginalReceipts();
          final weak = result(DateTime.now().toUtc().subtract(const Duration(minutes: 4)));
          await repository.record(weak);
          final ledger = StudyTimeLedger();
          await ledger.add({ledger.currentDateKey: 28 * Duration.millisecondsPerMinute});
          final router = await mountPlan(tester, width, dark);
          await tap(tester, find.text('Xem gợi ý hôm nay'));
          expect(find.text('2/2 phút đề xuất'), findsOneWidget);
          final action = find.text('Dành 2 phút luyện lại ngữ pháp');
          expect(action, findsOneWidget);
          expect(find.textContaining(GrammarOriginalPractice.labelFor(lesson, section)!), findsOneWidget);
          expect(find.textContaining('đã trả lời 1/2 và sai 1'), findsOneWidget);
          expect(find.textContaining('không phải ước tính làm xong bài'), findsOneWidget);
          if (stale) await repository.record(result(DateTime.now().toUtc(), clean: true));
          await tap(tester, action);
          if (stale) {
            expect(find.byType(GrammarOriginalPracticeScreen), findsNothing);
            expect(find.textContaining('Chưa mở được bài ngữ pháp'), findsOneWidget);
          } else {
            final actual = tester.widget<GrammarOriginalPracticeScreen>(find.byType(GrammarOriginalPracticeScreen));
            expect(actual.lessonId, lesson);
            expect(actual.sectionId, section);
            expect(router.canPop(), isTrue);
            expect(find.text('Câu 1/2 • Đã chọn 0/2'), findsOneWidget);
            expect((await repository.read()).single.toJson(), weak.toJson());
            router.pop();
            await tester.pumpAndSettle();
          }
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  for (final skills in [<String>{}, {'listening'}, {'reading'}]) {
    testWidgets('Agent does not infer exact Grammar review intent from $skills', (tester) async {
      await RoadmapPreferencesService().save(minutes: 30, skills: skills);
      await GrammarOriginalReceipts().record(
          result(DateTime.now().toUtc().subtract(const Duration(minutes: 4))));
      await mountPlan(tester, 390, false);
      await tap(tester, find.text('Xem gợi ý hôm nay'));
      expect(find.textContaining('phút luyện lại ngữ pháp'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final priority in ['due', 'checkpoint', 'whole lesson']) {
    testWidgets('Grammar exact review preserves existing $priority priority', (tester) async {
      await RoadmapPreferencesService().save(minutes: 5, skills: {'grammar'});
      await GrammarOriginalReceipts().record(
          result(DateTime.now().toUtc().subtract(const Duration(minutes: 4))));
      await mountPlan(tester, 390, false, due: priority == 'due' ? 1 : 0,
        checkpoint: priority == 'checkpoint' ? const GrammarStudyCheckpoint(
          lessonId: 'saved-lesson', subtopicId: 'saved-section', title: 'Saved grammar checkpoint',
        ) : null,
        catalog: priority == 'whole lesson' ? const [
          StudyPlanLesson(id: 'whole-lesson', title: 'Published grammar lesson', skill: 'grammar', minutes: 5),
        ] : [],
      );
      await tap(tester, find.text('Xem gợi ý hôm nay'));
      expect(find.textContaining('phút luyện lại ngữ pháp'), findsNothing);
      expect(find.textContaining(switch (priority) {
        'due' => 'thẻ đến hạn đã lưu', 'checkpoint' => 'Saved grammar checkpoint', _ => 'Published grammar lesson',
      }), findsWidgets);
    });
  }


  testWidgets('An approved whole lesson remains first; exact Grammar review uses only leftover minutes',
      (tester) async {
    await RoadmapPreferencesService().save(minutes: 10, skills: {'grammar'});
    await GrammarOriginalReceipts().record(result(DateTime.now().toUtc().subtract(const Duration(minutes: 4))));
    await mountPlan(tester, 390, false, catalog: const [
      StudyPlanLesson(id: 'whole-lesson', title: 'Published grammar lesson', skill: 'grammar', minutes: 5),
    ]);
    await tap(tester, find.text('Xem gợi ý hôm nay'));
    expect(find.text('Published grammar lesson'), findsOneWidget);
    expect(find.text('Dành 5 phút luyện lại ngữ pháp'), findsOneWidget);
    expect(find.text('10/10 phút đề xuất'), findsOneWidget);
  });

  testWidgets('A newer blank or clean latest source cannot revive older Grammar wrong evidence',
      (tester) async {
    await RoadmapPreferencesService().save(minutes: 10, skills: {'grammar'});
    final repo = GrammarOriginalReceipts();
    final stamp = DateTime.now().toUtc();
    await repo.record(result(stamp.subtract(const Duration(minutes: 4))));
    await repo.record(GrammarOriginalReceipt.fromAnswers(
      attemptId: GrammarOriginalReceipt.newAttemptId(),
      lessonId: lesson, sectionId: section,
      receivedAt: stamp, answers: {},
    ));
    await mountPlan(tester, 390, false);
    await tap(tester, find.text('Xem gợi ý hôm nay'));
    expect(find.textContaining('phút luyện lại ngữ pháp'), findsNothing);
  });

  test('Equal latest wrong timestamps across distinct exact Grammar sections abstain', () async {
    final now = DateTime.utc(2026, 12, 28, 4);
    final service = OriginalGrammarReviewRecommendation(now: () => now,
        readHistory: () async => [result(now), result(now, sid: another)]);
    expect(await service.readCandidate(PracticeReviewDeadline(const Duration(seconds: 3)), now), isNull);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('Home exact primary Grammar review opens with source title at $width', (tester) async {
      await GrammarOriginalReceipts().record(result(DateTime.now().toUtc().subtract(const Duration(minutes: 4))));
      final service = OriginalGrammarReviewRecommendation();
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
      await tap(tester, find.text('Luyện lại ngữ pháp'));
      expect(tester.widget<GrammarOriginalPracticeScreen>(find.byType(GrammarOriginalPracticeScreen)).sectionId, section);
      expect(tester.takeException(), isNull);
    });
  }

  for (final state in ['valid', 'denied', 'stale']) {
    testWidgets('exact Grammar route credits only validated active practice: $state', (tester) async {
      final scope = UserScope.instance;
      var now = DateTime.utc(2026, 12, 28, 4);
      final weak = result(now.subtract(const Duration(minutes: 4)));
      var rows = [weak];
      Completer<List<GrammarOriginalReceipt>>? held;
      final service = OriginalGrammarReviewRecommendation(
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
        final release = Completer<List<GrammarOriginalReceipt>>();
        held = release;
        router.push<void>(suggestion.lesson.route, extra: suggestion.lesson.extra);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(observer.active.value, isFalse);
        await advance(1);
        if (state == 'denied') rows = [weak, result(now, clean: true)];
        if (state == 'stale') scope.selectForTesting('other-grammar-owner');
        held = null;
        release.complete(rows);
        await tester.pumpAndSettle();
        expect(observer.active.value, state == 'valid');
        expect(find.byType(GrammarOriginalPracticeScreen), state == 'valid' ? findsOneWidget : findsNothing);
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
