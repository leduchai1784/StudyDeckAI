// Synthetic local transport: exact Reading receipts and production route,
// never a live exam answer key, user account or scoring request.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/features/skills/reading/screens/cloud_reading_screen.dart';
import 'package:studydeck_ai/features/skills/reading/screens/reading_full_exam_screen.dart';
import 'package:studydeck_ai/features/skills/reading/screens/reading_typed_original_screen.dart';
import 'package:studydeck_ai/services/reading_typed_original_receipts.dart';
import 'package:studydeck_ai/services/reading_original_receipts.dart';
import 'package:studydeck_ai/models/material_progress.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/services/grammar_study_checkpoint_repository.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';
import 'package:studydeck_ai/services/reading_full_score_repository.dart';
import 'package:studydeck_ai/services/roadmap_preferences_service.dart';
import 'package:studydeck_ai/services/study_plan_service.dart';
import 'package:studydeck_ai/services/survey_service.dart';

class _PlanRepo extends MaterialProgressRepository {
  _PlanRepo(this.due) : super(loadIpa: false);
  final int? due;

  @override
  Future<MaterialProgressSnapshot> load() async => MaterialProgressSnapshot(
    modules: [
      for (final module in MaterialModule.values) MaterialModuleProgress(module, []),
    ],
    dueCards: due, reviewedToday: 0, completedDecks: 0,
  );

  @override
  Future<RoadmapProgressSnapshot> loadRoadmapProgress() async =>
      RoadmapProgressSnapshot({});
}

const exam = 'cam-15-4';
const recentId = '00000000-0000-4000-8000-000000000001';
const newId = '00000000-0000-4000-8000-000000000002';
String qid(int n) => '${exam}_q$n';
int partOf(int n) => n <= 13 ? 1 : n <= 26 ? 2 : 3;
String section(int n) => 'section-$n';
String passageTitle(int n) => 'Synthetic public passage $n';
String passageBody(int n) => '<p>Fixture passage $n.</p>';

ReadingFullPracticeScore receipt({
  int score = 3,
  int answered = 5,
  String attemptId = recentId,
  Duration ago = const Duration(minutes: 10),
}) => ReadingFullPracticeScore.fromOutcome(
    examId: exam, attemptId: attemptId, answeredCount: answered,
    receivedAt: DateTime.now().toUtc().subtract(ago),
    outcome: {
      'result_id': attemptId,
      'score': score,
      'total_questions': 40,
      'band_score': null,
      'score_origin': 'server_exact_v1',
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <String>[];
  var ready = true;
  Completer<void>? heldReady;
  var holdNext = false;
  const owner = 'reading-timebox-owner';

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await SurveyService().loadSurveyData();
    await Supabase.initialize(
      url: 'https://reading-timebox.invalid',
      publishableKey: 'test-public',
      authOptions: const FlutterAuthClientOptions(
          autoRefreshToken: false, detectSessionInUri: false),
      httpClient: MockClient((request) async {
        final name = request.url.pathSegments.last;
        calls.add(name);
        Object result;
        if (name == 'reading_tests') {
          expect(request.method, 'GET');
          expect(request.url.queryParameters['category'], 'eq.owner_reading_preview_v1');
          result = [
            if (request.url.queryParameters['select'] == 'id')
              {'id': exam}
            else
              {
                'id': exam,
                'title': 'Synthetic Reading fixture',
                'book_series': 15,
                'test_number': 4,
                'total_questions': 40,
              },
          ];
        } else if (name == 'reading_passages') {
          expect(request.method, 'GET');
          expect(request.url.queryParameters['test_id'], 'eq.$exam');
          result = [
            for (var n = 1; n <= 3; n++)
              {'id': section(n), 'title': passageTitle(n),
                'part_number': n, 'content_html': passageBody(n)},
          ];
        } else if (name == 'reading_questions') {
          expect(request.method, 'GET');
          result = [
            for (var n = 1; n <= 40; n++)
              {
                'id': qid(n), 'passage_id': section(partOf(n)),
                'question_number': n,
                'question_type': n == 1 ? 'tfng' : 'fill-blank',
                'question_text': 'Fixture prompt $n',
                'group_html': '<p>Fixture instructions</p>',
              },
          ];
        } else if (name == 'get_reading_full_exam') {
          expect(request.method, 'POST');
          expect(jsonDecode(request.body), {'p_test_id': exam});
          final allowed = ready;
          if (holdNext) {
            holdNext = false;
            await heldReady!.future;
          }
          if (!allowed) {
            return http.Response('{"code":"42501","message":"Unavailable"}', 403,
                request: request, headers: {'content-type': 'application/json'});
          }
          result = {
            'resource_id': exam, 'kind': 'reading',
            'sections': [
              for (var n = 1; n <= 3; n++)
                {'id': section(n), 'title': passageTitle(n), 'body': passageBody(n)},
            ],
            'questions': [
              for (var n = 1; n <= 40; n++)
                {'id': qid(n), 'number': n, 'prompt': 'Fixture prompt $n',
                  'type': n == 1 ? 'tfng' : 'fill-blank', 'options': null},
            ],
          };
        } else {
          // Beginning/submitting/reviewing an exam is not permitted in the
          // planner or its detail preview, even if the learner has a receipt.
          throw StateError('Unexpected read-only fixture request: $name');
        }
        return http.Response(jsonEncode(result), 200,
            request: request, headers: {'content-type': 'application/json'});
      }),
    );
  });
  tearDownAll(() => Supabase.instance.dispose());

  setUp(() async {
    ready = true;
    holdNext = false;
    heldReady = null;
    calls.clear();
    SharedPreferences.setMockInitialValues({});
    await SharedPreferences.getInstance();
    UserScope.instance.selectForTesting(owner);
  });
  tearDown(() {
    if (heldReady != null && !heldReady!.isCompleted) heldReady!.complete();
    UserScope.instance.selectForTesting(null);
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 100; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 35));
      if (i >= 8 && find.byType(CircularProgressIndicator).evaluate().isEmpty &&
          !tester.binding.hasScheduledFrame) {
        break;
      }
    }
    await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 3));
  }

  Future<void> waitFor(WidgetTester tester, bool Function() condition) async {
    for (var i = 0; i < 150 && !condition(); i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 25));
    }
    expect(condition(), isTrue);
  }

  Future<void> preferences(Set<String> skills, int minutes) async {
    await RoadmapPreferencesService().save(minutes: minutes, skills: skills);
  }

  Future<GoRouter> openPlan(WidgetTester tester, double width, {
    int? due = 0,
    Future<List<StudyPlanLesson>> Function()? grammarLoader,
    GrammarStudyCheckpoint? checkpoint,
  }) async {
    await tester.runAsync(() async {
      final font = FontLoader('BeVietnamPro');
      for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        font.addFont(rootBundle.load(
            'assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
      }
      await font.load();
    });
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _PlanRepo(due);
    final router = GoRouter(initialLocation: '/profile/roadmap', routes: [
      GoRoute(path: '/profile/roadmap', builder: (_, __) => MaterialRoadmapScreen(
        repository: repo,
        planGrammarLoader: grammarLoader ?? (() async => []),
        grammarCheckpointLoader: () async => checkpoint,
      )),
      userRoutes.whereType<GoRoute>().singleWhere((r) => r.path == '/reading'),
      userRoutes.whereType<GoRoute>().singleWhere((r) => r.path == '/reading/studydeck-typed-practice'),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: AppTheme.lightTheme, routerConfig: router,
    ));
    await settle(tester);
    return router;
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final target = find.text(label);
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pump();
  }

  int readyCount() => calls.where((name) => name == 'get_reading_full_exam').length;

  Future<List<Map<String,Object>>> saved() async =>
      (await ReadingFullScoreRepository().readReceipts())
          .map((receipt) => receipt.toJson()).toList();


  ReadingTypedOriginalReceipt typedReceipt(Map<String, String> answers,
      {Duration ago = const Duration(minutes: 4)}) =>
      ReadingTypedOriginalReceipt.fromAnswers(
        attemptId: ReadingTypedOriginalReceipt.newAttemptId(),
        receivedAt: DateTime.now().toUtc().subtract(ago),
        answers: answers,
      );

  for (final width in [320.0, 390.0]) {
    testWidgets('Agent chooses newest exact local typed Reading and opens 15 questions at $width',
        (tester) async {
      await preferences({'reading'}, 10);
      final typed = typedReceipt({'head-a':'h1','head-b':'h1','head-c':'h1'});
      await ReadingTypedOriginalReceipts().record(typed);
      await ReadingOriginalReceipts().record(ReadingOriginalReceipt.fromAnswers(
        attemptId: ReadingOriginalReceipt.newAttemptId(),
        receivedAt: DateTime.now().toUtc().subtract(const Duration(minutes: 10)),
        answers: {0: 0, 1: 0, 2: 0},
      ));
      final router = await openPlan(tester, width);
      await tap(tester, 'Xem gợi ý hôm nay');
      await waitFor(tester, () => find.text('Dành 10 phút đọc/luyện lại').evaluate().isNotEmpty);
      await settle(tester);
      expect(find.textContaining('đúng 1/15 câu'), findsOneWidget);
      expect(find.textContaining('The community seed library'), findsOneWidget);
      expect(calls, isEmpty);
      await tap(tester, 'Dành 10 phút đọc/luyện lại');
      await waitFor(tester, () => find.byType(ReadingTypedOriginalScreen).evaluate().isNotEmpty);
      await settle(tester);
      // Imperative push preserves the declarative URL; the actual mounted
      // typed practice and pop stack prove the destination instead.
      expect(router.canPop(), isTrue);
      expect(find.text('Luyện đọc 15 câu'), findsOneWidget);
      expect(calls, isEmpty);
      expect((await ReadingTypedOriginalReceipts().read()).single.toJson(), typed.toJson());
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Agent stale typed evidence at tap does not re-open', (tester) async {
    await preferences({'reading'}, 10);
    await ReadingTypedOriginalReceipts().record(typedReceipt({'head-a':'h2','head-b':'h2'}));
    await openPlan(tester, 390);
    await tap(tester, 'Xem gợi ý hôm nay');
    await waitFor(tester, () => find.text('Dành 10 phút đọc/luyện lại').evaluate().isNotEmpty);
    await ReadingTypedOriginalReceipts().record(typedReceipt(
        {'head-a':'h1','head-b':'h4'}, ago: Duration.zero));
    await tap(tester, 'Dành 10 phút đọc/luyện lại');
    await waitFor(tester, () => find.textContaining('Chưa mở được đề Reading').evaluate().isNotEmpty);
    expect(find.byType(ReadingTypedOriginalScreen), findsNothing);
    expect(find.text('Dành 10 phút đọc/luyện lại'), findsNothing);
    expect(calls, isEmpty);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('Reading allocation opens only exact detail at $width', (tester) async {
      await preferences({'reading'}, 10);
      await ReadingFullScoreRepository().record(receipt());
      final before = await saved();
      await openPlan(tester, width, due: 1);
      expect(calls, isEmpty);
      await tap(tester, 'Xem gợi ý hôm nay');
      await waitFor(tester, () => find.text('Dành 5 phút đọc/luyện lại').evaluate().isNotEmpty);
      await settle(tester);
      expect(find.textContaining('5 phút · 1 thẻ đến hạn đã lưu'), findsOneWidget);
      expect(find.text('10/10 phút đề xuất'), findsOneWidget);
      expect(find.textContaining('đúng 3/40 câu, đã trả lời 5/40'), findsOneWidget);
      expect(find.textContaining('không cần bắt đầu hay nộp đủ 40 câu'), findsOneWidget);
      expect(readyCount(), 1);
      expect(find.byType(CloudReadingScreen), findsNothing);
      expect(await saved(), before);

      await tap(tester, 'Dành 5 phút đọc/luyện lại');
      await waitFor(tester, () => find.byType(CloudReadingScreen).evaluate().isNotEmpty);
      await waitFor(tester, () => find.text('Làm đề 40 câu').evaluate().isNotEmpty);
      await settle(tester);
      final screen = tester.widget<CloudReadingScreen>(find.byType(CloudReadingScreen));
      expect(screen.initialTestId, exam);
      expect(find.byType(ReadingFullExamScreen), findsNothing);
      expect(find.text('Làm đề 40 câu'), findsOneWidget);
      expect(readyCount(), 3);
      expect(await saved(), before);
      expect(tester.takeException(), isNull);
    });
  }

  for (final (skills, minutes, due) in [
    (<String>{}, 10, 0),
    ({'listening'}, 10, 0),
    ({'reading'}, 5, 1),
  ]) {
    testWidgets('no Reading proposal outside explicit skill or remaining allocation: $skills/$minutes',
        (tester) async {
      await preferences(skills, minutes);
      await ReadingFullScoreRepository().record(receipt());
      await openPlan(tester, 390, due: due);
      await tap(tester, 'Xem gợi ý hôm nay');
      await settle(tester);
      expect(find.textContaining('phút đọc/luyện lại'), findsNothing);
      expect(calls, isEmpty);
    });
  }

  testWidgets('Grammar checkpoint retains priority over Reading', (tester) async {
    await preferences({'grammar', 'reading'}, 10);
    await ReadingFullScoreRepository().record(receipt());
    await openPlan(tester, 390, checkpoint: const GrammarStudyCheckpoint(
        lessonId: 'fixture-grammar', subtopicId: 'fixture-section', title: 'Saved grammar'));
    await tap(tester, 'Xem gợi ý hôm nay');
    await settle(tester);
    expect(find.text('Dành 10 phút học tiếp'), findsOneWidget);
    expect(find.textContaining('phút đọc/luyện lại'), findsNothing);
    expect(calls, isEmpty);
  });

  testWidgets('completed whole eligible Grammar allocation remains before Reading', (tester) async {
    await preferences({'grammar', 'reading'}, 10);
    await ReadingFullScoreRepository().record(receipt());
    await openPlan(tester, 390, grammarLoader: () async => const [
      StudyPlanLesson(id: 'fixture-grammar', title: 'Published fixture grammar',
          skill: 'grammar', minutes: 10),
    ]);
    await tap(tester, 'Xem gợi ý hôm nay');
    await settle(tester);
    expect(find.text('Published fixture grammar'), findsOneWidget);
    expect(find.textContaining('phút đọc/luyện lại'), findsNothing);
    expect(calls, isEmpty);
  });

  testWidgets('preference alone or latest blank receipt cannot fetch Reading',
      (tester) async {
    await preferences({'reading'}, 10);
    // Strict original receipt only: currently no history.
    final router = await openPlan(tester, 390);
    await tap(tester, 'Xem gợi ý hôm nay');
    await settle(tester);
    expect(calls, isEmpty);
    expect(find.textContaining('phút đọc/luyện lại'), findsNothing);
    await ReadingFullScoreRepository().record(receipt());
    await ReadingFullScoreRepository().record(receipt(
        score: 0, answered: 0, attemptId: newId, ago: Duration.zero));
    await tap(tester, 'Làm mới gợi ý');
    await settle(tester);
    expect(calls, isEmpty);
    expect(find.byType(CloudReadingScreen), findsNothing);
    expect(find.textContaining('phút đọc/luyện lại'), findsNothing);
    expect(router.routeInformationProvider.value.uri.path, '/profile/roadmap');
  });

  testWidgets('revoked tap does not navigate or write history', (tester) async {
    await preferences({'reading'}, 10);
    await ReadingFullScoreRepository().record(receipt());
    final before = await saved();
    await openPlan(tester, 390);
    await tap(tester, 'Xem gợi ý hôm nay');
    await waitFor(tester, () => find.text('Dành 10 phút đọc/luyện lại').evaluate().isNotEmpty);
    ready = false;
    await tap(tester, 'Dành 10 phút đọc/luyện lại');
    await waitFor(tester, () => find.textContaining('Chưa mở được đề Reading').evaluate().isNotEmpty);
    expect(find.byType(CloudReadingScreen), findsNothing);
    expect(find.textContaining('phút đọc/luyện lại'), findsNothing);
    expect(readyCount(), 2);
    expect(await saved(), before);
  });

  testWidgets('newest receipt at tap suppresses old Reading CTA without network',
      (tester) async {
    await preferences({'reading'}, 10);
    await ReadingFullScoreRepository().record(receipt());
    await openPlan(tester, 390);
    await tap(tester, 'Xem gợi ý hôm nay');
    await waitFor(tester, () => find.text('Dành 10 phút đọc/luyện lại').evaluate().isNotEmpty);
    await ReadingFullScoreRepository().record(receipt(
        score: 40, answered: 40, attemptId: newId, ago: Duration.zero));
    final before = await saved();
    await tap(tester, 'Dành 10 phút đọc/luyện lại');
    await waitFor(tester, () => find.textContaining('Chưa mở được đề Reading').evaluate().isNotEmpty);
    expect(find.byType(CloudReadingScreen), findsNothing);
    expect(readyCount(), 1);
    expect(await saved(), before);
  });

  testWidgets('late old proposal after terminal deadline cannot appear', (tester) async {
    await preferences({'reading'}, 10);
    await ReadingFullScoreRepository().record(receipt());
    await openPlan(tester, 390);
    heldReady = Completer<void>();
    holdNext = true;
    await tap(tester, 'Xem gợi ý hôm nay');
    await waitFor(tester, () => readyCount() == 1);
    await tester.pump(const Duration(seconds: 4));
    heldReady!.complete();
    await settle(tester);
    expect(find.textContaining('phút đọc/luyện lại'), findsNothing);
    expect(find.byType(CloudReadingScreen), findsNothing);
  });

  testWidgets('refresh invalidates held tap even if old access response is ready', (tester) async {
    await preferences({'reading'}, 10);
    await ReadingFullScoreRepository().record(receipt());
    await openPlan(tester, 390);
    await tap(tester, 'Xem gợi ý hôm nay');
    await waitFor(tester, () => find.text('Dành 10 phút đọc/luyện lại').evaluate().isNotEmpty);
    heldReady = Completer<void>();
    holdNext = true;
    await tap(tester, 'Dành 10 phút đọc/luyện lại');
    await waitFor(tester, () => readyCount() == 2);
    // A new version gets a different result before the old tap completes.
    ready = false;
    await tap(tester, 'Làm mới gợi ý');
    await waitFor(tester, () => readyCount() == 3);
    heldReady!.complete();
    await settle(tester);
    expect(find.byType(CloudReadingScreen), findsNothing);
    expect(find.textContaining('phút đọc/luyện lại'), findsNothing);
  });

  testWidgets('account change while ready check is held never navigates', (tester) async {
    await preferences({'reading'}, 10);
    await ReadingFullScoreRepository().record(receipt());
    await openPlan(tester, 390);
    await tap(tester, 'Xem gợi ý hôm nay');
    await waitFor(tester, () => find.text('Dành 10 phút đọc/luyện lại').evaluate().isNotEmpty);
    heldReady = Completer<void>();
    holdNext = true;
    await tap(tester, 'Dành 10 phút đọc/luyện lại');
    await waitFor(tester, () => readyCount() == 2);
    UserScope.instance.selectForTesting('another-learner');
    heldReady!.complete();
    await settle(tester);
    expect(find.byType(CloudReadingScreen), findsNothing);
    expect(find.textContaining('phút đọc/luyện lại'), findsNothing);
    expect(await saved(), isEmpty);
    final prefs = SharedPreferences.getInstance();
    expect((await prefs).getString('user:$owner:private:v1'), isNotNull);
  });
}
