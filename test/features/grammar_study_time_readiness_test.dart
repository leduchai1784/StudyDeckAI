import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/routes/study_time_tracking.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/grammar/data/grammar_lessons_repository.dart';
import 'package:studydeck_ai/features/grammar/screens/grammar_lesson_detail_screen.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/study_time_service.dart';
import 'package:studydeck_ai/shared/widgets/learning_ui.dart';

class _Clock {
  DateTime now = DateTime(2026, 12, 24, 9);
  int elapsed = 0;

  Future<void> advance(WidgetTester tester, int seconds) async {
    elapsed += seconds * 1000;
    now = now.add(Duration(seconds: seconds));
    await tester.pump(Duration(seconds: seconds));
    await tester.pump();
  }
}

Map<String, dynamic> _lesson(String id, {
  List<String> theory = const [],
  List<Map<String, dynamic>> questions = const [],
}) => {
  'id': id,
  'slug': '$id-slug',
  'title': 'Grammar fixture $id',
  'titleEn': 'Grammar fixture $id',
  'titleVi': 'Ngữ pháp $id',
  'category': 'reference',
  'questionCount': questions.length,
  'theorySections': [],
  'questions': [],
  'subtopics': [
    {
      'id': '$id-section',
      'title': 'Phần luyện tập',
      'orderIndex': 0,
      'theoryContent': theory,
      'questions': questions,
    },
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Completer<void>? catalogGate;
  var unavailable = true;
  var catalogCalls = 0;
  final lessons = [
    _lesson('practice', theory: ['A real fixture theory rule.'], questions: [
      {
        'id': 'q1',
        'questionText': 'Which fixture option?',
        'options': ['First', 'Second'],
      },
    ]),
    _lesson('empty'),
    _lesson('theory-only', theory: ['Theory without exercise.']),
  ];

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    // Local, key-free public catalog fixture: no production account or data.
    await Supabase.initialize(
      url: 'https://grammar-study-time.invalid',
      publishableKey: 'fixture-public',
      authOptions: const FlutterAuthClientOptions(
          autoRefreshToken: false, detectSessionInUri: false),
      httpClient: MockClient((request) async {
        Object result = [];
        if (request.url.path.endsWith('/courses')) {
          catalogCalls++;
          final gate = catalogGate;
          if (gate != null) await gate.future;
          if (unavailable) {
            return http.Response('{"message":"Fixture unavailable"}', 400,
                request: request,
                headers: {'content-type': 'application/json'});
          }
          result = [
            {
              'id': 'grammar-fixture-course',
              'description': jsonEncode({
                'format': 'studydeck.catalog.release.v1',
                'state': 'ready',
                'lesson_count': lessons.length,
              }),
            },
          ];
        } else if (request.url.path.endsWith('/rpc/get_catalog_lessons')) {
          result = [
            for (final (index, lesson) in lessons.indexed)
              {
                'id': 'fixture-$index',
                'order_index': index,
                'content': jsonEncode({
                  'format': 'studydeck.catalog.lesson.v1',
                  'kind': 'grammar_lesson',
                  'external_id': lesson['id'],
                  'payload': lesson,
                }),
              },
          ];
        }
        return http.Response(jsonEncode(result), 200, request: request,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }),
    );
  });
  tearDownAll(() => Supabase.instance.dispose());

  testWidgets('actual Grammar route excludes loading/error/empty and covered time',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('grammar-time-fixture');
    addTearDown(() => UserScope.instance.selectForTesting(null));
    GrammarLessonsRepository.instance.clearCache();
    addTearDown(GrammarLessonsRepository.instance.clearCache);
    catalogGate = Completer<void>();
    unavailable = true;
    catalogCalls = 0;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final clock = _Clock();
    final observer = StudyTimeNavigatorObserver();
    final ledger = StudyTimeLedger(now: () => clock.now);
    final meter = StudyTimeMeter(
        elapsedMilliseconds: () => clock.elapsed, wallNow: () => clock.now);

    // Use the actual production GoRoute, not a substitute marker or screen.
    final realGrammarRoute = userRoutes.whereType<GoRoute>().singleWhere(
        (route) => route.path == '/grammar/lesson');
    final router = GoRouter(
      initialLocation: '/',
      observers: [observer],
      routes: [
        GoRoute(path: '/', builder: (context, _) => Scaffold(
          body: Column(children: [
            for (final id in ['practice', 'empty', 'missing', 'theory-only'])
              TextButton(
                onPressed: () => context.push('/grammar/lesson',
                    extra: {'lessonId': id}),
                child: Text('Open $id'),
              ),
          ]),
        )),
        realGrammarRoute,
      ],
    );
    await tester.pumpWidget(MaterialApp.router(
      routerConfig: router,
      theme: AppTheme.lightTheme,
      builder: (_, child) => StudyTimeTracking(
        active: observer.active,
        observer: observer,
        ledger: ledger,
        meter: meter,
        child: child!,
      ),
    ));

    await tester.tap(find.text('Open practice'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byWidgetPredicate((widget) => widget is LearningStatePanel &&
        widget.kind == LearningStateKind.loading), findsOneWidget);
    expect(catalogCalls, 1);
    expect(observer.active.value, isFalse);
    await clock.advance(tester, 5); // Still waiting for Cloud; no learning.

    catalogGate!.complete();
    catalogGate = null;
    await tester.pumpAndSettle();
    expect(find.text('Chưa thể tải dữ liệu'), findsOneWidget);
    expect(observer.active.value, isFalse);
    await clock.advance(tester, 20);
    await tester.runAsync(() async {
      expect((await ledger.today()).milliseconds, 0);
    });

    unavailable = false;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Lý thuyết'), findsOneWidget);
    expect(observer.active.value, isTrue);
    await clock.advance(tester, 5);

    // Use the actual question-grid bottom sheet on the exercise tab.
    await tester.tap(find.text('Bài tập'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xem tất cả'));
    await tester.pumpAndSettle();
    expect(find.text('Danh sách câu hỏi (1 câu)'), findsOneWidget);
    expect(observer.active.value, isFalse);
    await clock.advance(tester, 10);
    Navigator.of(tester.element(find.text('Danh sách câu hỏi (1 câu)'))).pop();
    await tester.pumpAndSettle();
    expect(observer.active.value, isTrue);
    await clock.advance(tester, 5);
    router.pop();
    await tester.pumpAndSettle();

    // A loaded metadata-only lesson and a missing lesson both grant no time.
    for (final id in ['empty', 'missing']) {
      await tester.tap(find.text('Open $id'));
      await tester.pumpAndSettle();
      if (id == 'missing') {
        expect(find.text('Không tìm thấy bài học'), findsOneWidget);
      }
      expect(observer.active.value, isFalse);
      await clock.advance(tester, 15);
      router.pop();
      await tester.pumpAndSettle();
    }
    await tester.runAsync(() async {
      expect((await ledger.today()).milliseconds, 10000);
    });

    // Actual theory is usable even when no quiz questions exist.
    await tester.tap(find.text('Open theory-only'));
    await tester.pumpAndSettle();
    expect(observer.active.value, isTrue);
    expect(find.text('Theory without exercise.'), findsOneWidget);
    await clock.advance(tester, 2);
    router.pop();
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      expect((await ledger.today()).milliseconds, 12000);
    });

    await tester.pumpWidget(const SizedBox());
    router.dispose();
    observer.active.dispose();
    observer.revision.dispose();
  }, skip: !CloudLearningCatalog.enabled);
}
