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
import 'package:studydeck_ai/app/routes/study_time_tracking.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/widgets/custom_loading.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';

class _Clock {
  DateTime now = DateTime(2026, 12, 26, 1);
  int elapsed = 0;

  Future<void> advance(WidgetTester tester, int seconds) async {
    elapsed += seconds * 1000;
    now = now.add(Duration(seconds: seconds));
    await tester.pump(Duration(seconds: seconds));
    await tester.pump();
  }
}

const meaning = 'Nghĩa tổng hợp kiểm thử';
const secondMeaning = 'Nghĩa khác kiểm thử';
Map<String, dynamic> _topic(String namespace) => {
  'id': namespace == 'cefr' ? 'A1' : namespace,
  'title': 'Synthetic fixture',
  'words': [
    {
      'id': switch (namespace) {
        'cefr' => 81001,
        'ielts_legacy' => 81002,
        _ => 81003,
      },
      'title': 'synthetic $namespace',
      'viword': namespace == 'cefr' ? meaning : 'Nghĩa $namespace',
      'description': 'An invented test item.',
      'part_of_speech': 'noun',
      'transcription': '/tɛst/',
      'example': 'This is a synthetic example.',
      'level': 'A1',
    },
    if (namespace == 'cefr')
      {
        'id': 81004,
        'title': 'synthetic second',
        'viword': secondMeaning,
        'description': 'An invented second test item.',
        'part_of_speech': 'noun',
        'transcription': '/tɛst/',
        'example': 'A second synthetic example.',
        'level': 'A1',
      },
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Completer<void>? catalogGate;
  var cefrCalls = 0;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'),
            (_) async => 1);
    await Supabase.initialize(
      url: 'https://deck-quiz-time.invalid',
      publishableKey: 'fixture-public',
      authOptions: const FlutterAuthClientOptions(
          autoRefreshToken: false, detectSessionInUri: false),
      httpClient: MockClient((request) async {
        Object body = [];
        if (request.url.path.endsWith('/courses')) {
          final namespace = request.url.queryParameters['topic']!.split('.').last;
          if (namespace == 'cefr') {
            cefrCalls++;
            final gate = catalogGate;
            if (gate != null) {
              await gate.future;
              return http.Response('{"message":"Fixture unavailable"}', 400,
                  request: request, headers: {'content-type': 'application/json'});
            }
          }
          body = [
            {
              'id': namespace,
              'description': jsonEncode({
                'format': 'studydeck.catalog.release.v1',
                'state': 'ready',
                'lesson_count': 1,
              }),
            },
          ];
        } else if (request.url.path.endsWith('/lessons')) {
          final namespace = request.url.queryParameters['course_id']!
              .replaceFirst('eq.', '');
          final topic = _topic(namespace);
          body = [
            {
              'id': '$namespace-0',
              'course_id': namespace,
              'title': topic['title'],
              'order_index': 0,
              'content': jsonEncode({
                'format': 'studydeck.catalog.lesson.v1',
                'kind': 'vocabulary_topic',
                'external_id': topic['id'],
                'payload': topic,
              }),
            },
          ];
        }
        return http.Response(jsonEncode(body), 200, request: request,
            headers: {'content-type': 'application/json'});
      }),
    );
  });
  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), null);
    await Supabase.instance.dispose();
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('deck quiz readiness on production route at $width', (tester) async {
      SharedPreferences.setMockInitialValues({});
      UserScope.instance.selectForTesting('quiz-time-A');
      addTearDown(() => UserScope.instance.selectForTesting(null));
      CloudLearningCatalog.instance.clearCache();
      catalogGate = Completer<void>();
      addTearDown(() {
        final gate = catalogGate;
        if (gate != null && !gate.isCompleted) gate.complete();
        catalogGate = null;
        CloudLearningCatalog.instance.clearCache();
      });
      cefrCalls = 0;
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final clock = _Clock();
      final observer = StudyTimeNavigatorObserver();
      final ledger = StudyTimeLedger(now: () => clock.now);
      final meter = StudyTimeMeter(
          elapsedMilliseconds: () => clock.elapsed, wallNow: () => clock.now);
      final route = userRoutes.whereType<GoRoute>().singleWhere(
          (item) => item.path == '/deck-quiz');
      final router = GoRouter(
        initialLocation: '/',
        observers: [observer],
        routes: [
          GoRoute(path: '/', builder: (context, _) => Scaffold(
            body: Column(children: [
              TextButton(
                onPressed: () => context.push('/deck-quiz', extra: {
                  'deckId': 'A1',
                  'deckTitle': 'Fixture Quiz',
                }),
                child: const Text('Open quiz'),
              ),
              TextButton(
                onPressed: () => context.push('/deck-quiz', extra: {
                  'deckId': 'EMPTY',
                  'deckTitle': 'Empty Quiz',
                }),
                child: const Text('Open empty'),
              ),
            ]),
          )),
          route,
        ],
      );
      await tester.pumpWidget(MaterialApp.router(
        routerConfig: router,
        theme: AppTheme.lightTheme,
        builder: (_, child) => StudyTimeTracking(
          active: observer.active, observer: observer,
          ledger: ledger, meter: meter, child: child!,
        ),
      ));

      try {
        await tester.tap(find.text('Open quiz'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(CustomLoading), findsOneWidget);
        expect(cefrCalls, 1);
        expect(observer.active.value, isFalse);
        await clock.advance(tester, 5);
        catalogGate!.complete();
        catalogGate = null;
        await tester.pumpAndSettle();
        expect(find.text('Thử lại'), findsOneWidget);
        expect(observer.active.value, isFalse);
        await clock.advance(tester, 20);
        router.pop();
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open empty'));
        await tester.pumpAndSettle();
        // A nonexistent Cloud catalog identity is unavailable, not a
        // materialized empty deck from an unverified bulk grouping.
        expect(find.text('Thử lại'), findsOneWidget);
        expect(observer.active.value, isFalse);
        await clock.advance(tester, 15);
        router.pop();
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          expect((await ledger.today()).milliseconds, 0);
        });

        await tester.tap(find.text('Open quiz'));
        await tester.pumpAndSettle();
        expect(find.text('Câu 1 / 2'), findsOneWidget);
        expect(observer.active.value, isTrue);
        await clock.advance(tester, 5);
        final modal = showDialog<void>(
          context: tester.element(find.text('Câu 1 / 2')),
          builder: (_) => const AlertDialog(content: Text('Covered')),
        );
        await tester.pumpAndSettle();
        expect(observer.active.value, isFalse);
        await clock.advance(tester, 10);
        Navigator.of(tester.element(find.text('Covered'))).pop();
        await tester.pumpAndSettle();
        await modal;
        expect(observer.active.value, isTrue);
        await clock.advance(tester, 5);

        // Both distractors now come from the current approved source, so the
        // quiz uses two actual source cards with distinct meanings.
        for (var i = 0; i < 2; i++) {
          final target = find.text('synthetic cefr').evaluate().isNotEmpty
              ? meaning : secondMeaning;
          await tester.ensureVisible(find.text(target));
          await tester.tap(find.text(target));
          await tester.pump();
          await tester.tap(find.text(i == 0 ? 'Câu tiếp theo' : 'Xem kết quả kiểm tra'));
          await tester.pumpAndSettle();
        }
        expect(find.text('Điểm số / 100'), findsOneWidget);
        expect(find.text('Câu đúng'), findsOneWidget);
        expect(observer.active.value, isFalse);
        await clock.advance(tester, 10);
        router.pop();
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          expect((await ledger.today()).milliseconds, 10000);
          final results = await FlashcardProgressService().getQuizSessions('A1');
          expect(results.length, 1);
          expect(results.single.correctAnswers, 2);
          expect(results.single.totalQuestions, 2);
        });

        // A delayed load after a scope switch cannot start an active phase.
        CloudLearningCatalog.instance.clearCache();
        catalogGate = Completer<void>();
        await tester.tap(find.text('Open quiz'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(observer.active.value, isFalse);
        UserScope.instance.selectForTesting('quiz-time-B');
        await tester.pump();
        catalogGate!.complete();
        catalogGate = null;
        await tester.pumpAndSettle();
        expect(observer.active.value, isFalse);
        await clock.advance(tester, 15);
        await tester.runAsync(() async {
          expect((await StudyTimeLedger(now: () => clock.now).today()).milliseconds, 0);
        });
        UserScope.instance.selectForTesting('quiz-time-A');
        await tester.pump();
        expect(observer.active.value, isFalse);
        await tester.runAsync(() async {
          expect((await StudyTimeLedger(now: () => clock.now).today()).milliseconds, 10000);
        });
      } finally {
        final gate = catalogGate;
        if (gate != null && !gate.isCompleted) gate.complete();
        catalogGate = null;
        await tester.pumpWidget(const SizedBox());
        router.dispose();
        observer.active.dispose();
        observer.revision.dispose();
      }
    }, skip: !CloudLearningCatalog.enabled);
  }
}
