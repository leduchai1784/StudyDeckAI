import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/routes/study_time_tracking.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/services/study_time_service.dart';
import 'package:studydeck_ai/features/skills/speaking/data/studydeck_speaking_starter_data.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_catalog_repository.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_original_task1.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_translation_repository.dart';
import 'package:studydeck_ai/features/skills/writing/models/writing_model.dart';
import 'package:studydeck_ai/features/skills/writing/models/writing_translation_model.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_practice_screen.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_translation_practice_screen.dart';

GoRoute production(String path) =>
    userRoutes.whereType<GoRoute>().singleWhere((route) => route.path == path);

const _catalogs = {
  '/listening/studydeck-practice': '/listening',
  '/grammar/studydeck-practice': '/learning/grammar',
  '/reading/studydeck-practice': '/reading',
  '/reading/studydeck-typed-practice': '/reading',
  '/dictation/studydeck-practice': '/dictation',
  '/speaking/roulette': '/speaking',
  '/speaking/shadowing': '/speaking',
  '/speaking/shadowing/practice': '/speaking',
};

Map<String, dynamic> _prompt(String text) => {
  'id': 'cloud-writing-fixture',
  'taskType': 'task2',
  'category': 'opinion',
  'categoryLabel': 'Opinion',
  'title': 'Cloud writing fixture',
  'promptText': text,
  'minWords': 250,
  'timeMinutes': 40,
  'sampleEssayBand8': '',
  'usefulVocab': [],
};

Map<String, dynamic> _translation(String sentence) => {
  'id': 'buoc1-cloud-fixture',
  'exercise_id': 'buoc1-cloud-fixture',
  'title': 'Cloud translation fixture',
  'sentences': [
    {'vi': sentence, 'hint': 'study', 'answer': 'I study.'},
  ],
};

class _Clock {
  DateTime now = DateTime(2026, 12, 28, 10);
  int elapsed = 0;

  Future<void> advance(WidgetTester tester, int seconds) async {
    elapsed += seconds * 1000;
    now = now.add(Duration(seconds: seconds));
    await tester.pump(Duration(seconds: seconds));
    await tester.pump();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var requests = 0;
  bool offline = false;
  Completer<void>? hold;
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://cloud-route-fixture.invalid',
      publishableKey: 'test-public',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false, detectSessionInUri: false),
      httpClient: MockClient((request) async {
        requests++;
        if (offline) return http.Response('{"message":"offline"}', 503);
        Object body;
        if (request.url.path.endsWith('/courses')) {
          final query = request.url.queryParameters['topic'] ?? '';
          final kind = query.endsWith('writing_translation')
              ? 'writing_translation' : 'writing_prompts';
          if (hold != null) await hold!.future;
          body = [{
            'id': kind,
            'description': jsonEncode({
              'format': 'studydeck.catalog.release.v1',
              'state': 'ready',
              'usage': 'reference_study',
              'lesson_count': 1,
            }),
          }];
        } else if (request.url.path.endsWith('/lessons')) {
          final query = request.url.queryParameters['course_id'] ?? '';
          final kind = query.endsWith('writing_translation')
              ? 'writing_translation' : 'writing_prompts';
          final payload = kind == 'writing_translation'
              ? _translation('Câu từ Supabase.')
              : _prompt('Cloud canonical prompt.');
          body = [{
            'id': 'row', 'order_index': 0,
            'content': jsonEncode({
              'format': 'studydeck.catalog.lesson.v1',
              'kind': kind,
              'external_id': payload['id'],
              'payload': payload,
            }),
          }];
        } else {
          return http.Response('{}', 503, request: request);
        }
        return http.Response(jsonEncode(body), 200, request: request,
            headers: {'content-type': 'application/json'});
      }),
    );
  });
  tearDownAll(() => Supabase.instance.dispose());
  setUp(() {
    UserScope.instance.selectForTesting('cloud-route-a');
    SharedPreferences.setMockInitialValues({});
    WritingCatalogRepository.instance.clearCache();
    offline = false;
    hold = null;
    requests = 0;
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  Future<(GoRouter, StudyTimeNavigatorObserver)> mount(
      WidgetTester tester, List<RouteBase> routes,
      {double width = 390, bool dark = false, _Clock? clock}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 844);
    addTearDown(tester.view.reset);
    final observer = StudyTimeNavigatorObserver();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final time = clock ?? _Clock();
    final ledger = StudyTimeLedger(now: () => time.now);
    final meter = StudyTimeMeter(elapsedMilliseconds: () => time.elapsed, wallNow: () => time.now);
    final router = GoRouter(observers: [observer], routes: [
      GoRoute(path: '/', builder: (_, __) => const Scaffold(body: Text('Start fixture'))),
      ...routes,
    ]);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
      observer.active.dispose();
      observer.revision.dispose();
    });
    await tester.pumpWidget(MaterialApp.router(
      routerConfig: router,
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
        child: StudyTimeTracking(
          active: observer.active, observer: observer,
          ledger: ledger, meter: meter, child: child!,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    return (router, observer);
  }

  Future<void> until(WidgetTester tester, Finder finder) async {
    final clock = Stopwatch()..start();
    while (finder.evaluate().isEmpty && clock.elapsed < const Duration(seconds: 8)) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
  }

  for (final (width, dark) in [(320.0, false), (390.0, true)]) {
    testWidgets('all old URLs are inactive even with an originating lease $width',
        (tester) async {
      final (router, observer) = await mount(tester, [
        for (final path in _catalogs.keys) production(path),
        production('/ielts-topic'),
        production('/speaking/practice'),
        production('/writing/practice'),
        for (final path in {..._catalogs.values, '/learning', '/writing'})
          GoRoute(path: path, builder: (_, __) => Scaffold(body: Text('Catalog $path'))),
      ], width: width, dark: dark);
      final lease = UserScope.instance.capture();
      for (final path in _catalogs.keys) {
        router.push(path, extra: lease);
        await tester.pumpAndSettle();
        expect(router.state.uri.path, _catalogs[path]);
        expect(observer.active.value, isFalse);
        router.pop();
        await tester.pumpAndSettle();
      }
      router.push('/ielts-topic', extra: {
        'id': 'old', 'title': 'Embedded', 'words': [{'id': 1, 'title': 'Old'}],
      });
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/learning');
      router.pop();
      await tester.pumpAndSettle();
      router.push('/speaking/practice', extra: {'topic': StudyDeckSpeakingStarterData.topic});
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/speaking');
      router.pop();
      await tester.pumpAndSettle();
      router.push('/writing/practice', extra: {'prompt': originalWritingTask1Prompts.first});
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/writing');
      expect(observer.active.value, isFalse);
      expect(requests, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('writing and translation use canonical server payload $width',
        (tester) async {
      final clock = _Clock();
      final (router, observer) = await mount(tester, [
        production('/writing/practice'),
        production('/writing/translation/practice'),
        GoRoute(path: '/writing', builder: (_, __) => const Text('Writing catalog')),
        GoRoute(path: '/writing/translation', builder: (_, __) => const Text('Translation catalog')),
        GoRoute(path: '/writing/tests', builder: (_, __) => const Text('Writing tests')),
      ], width: width, dark: dark, clock: clock);
      final lease = UserScope.instance.capture();
      router.push('/writing/practice', extra: {
        'prompt': WritingPrompt.fromJson(_prompt('Untrusted old payload.')),
        'launchLease': lease,
      });
      await until(tester, find.byType(WritingPracticeScreen));
      final writing = tester.widget<WritingPracticeScreen>(
          find.byType(WritingPracticeScreen));
      expect(writing.prompt.promptText, 'Cloud canonical prompt.');
      expect(writing.launchLease?.isCurrent, isTrue);
      expect(observer.active.value, isTrue);
      await clock.advance(tester, 5);
      router.pop();
      await tester.pumpAndSettle();
      router.push('/writing/translation/practice', extra: {
        'exercise': WritingTranslationExercise.fromJson(_translation('Embedded fake text.')),
        'launchLease': lease,
      });
      await until(tester, find.byType(WritingTranslationPracticeScreen));
      final translation = tester.widget<WritingTranslationPracticeScreen>(
          find.byType(WritingTranslationPracticeScreen));
      expect(translation.exercise.sentences.single.vi, 'Câu từ Supabase.');
      expect(translation.launchLease?.isCurrent, isTrue);
      expect(observer.active.value, isTrue);
      await clock.advance(tester, 5);
      router.pop();
      await tester.pumpAndSettle();
      expect(observer.active.value, isFalse);
      final ledger = StudyTimeLedger(now: () => clock.now);
      expect((await tester.runAsync(() => ledger.today()))!.milliseconds, 10000);
      expect(requests, greaterThanOrEqualTo(4));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('pending cloud lesson does not publish across A-B-A',
      (tester) async {
    hold = Completer<void>();
    final (router, observer) = await mount(tester, [
      production('/writing/practice'),
      GoRoute(path: '/writing', builder: (_, __) => const Text('Catalog')),
      GoRoute(path: '/writing/tests', builder: (_, __) => const Text('Tests')),
    ]);
    router.push('/writing/practice', extra: {
      'prompt': WritingPrompt.fromJson(_prompt('Old payload')),
      'launchLease': UserScope.instance.capture(),
    });
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    expect(find.byType(WritingPracticeScreen), findsNothing);
    expect(observer.active.value, isFalse);
    UserScope.instance.selectForTesting('cloud-route-b');
    UserScope.instance.selectForTesting('cloud-route-a');
    hold!.complete();
    // Wait for the real pending catalog read to finish after A-B-A.
    await tester.runAsync(() => WritingCatalogRepository.instance.getPrompts());
    await until(tester, find.text('Phiên đăng nhập đã hết hạn'));
    expect(find.byType(WritingPracticeScreen), findsNothing);
    expect(observer.active.value, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('offline cloud translation has no local fallback',
      (tester) async {
    offline = true;
    var fixtures = 0;
    WritingTranslationRepository.fixtureLoaderForTesting = (_) async {
      fixtures++;
      throw StateError('Must not use fixture');
    };
    addTearDown(() => WritingTranslationRepository.fixtureLoaderForTesting = null);
    final (router, observer) = await mount(tester, [
      production('/writing/translation/practice'),
      GoRoute(path: '/writing/translation', builder: (_, __) => const Text('Catalog')),
    ]);
    router.push('/writing/translation/practice', extra: {
      'exercise': WritingTranslationExercise.fromJson(_translation('Old fake')),
    });
    await until(tester, find.text('Chưa thể tải dữ liệu'));
    expect(find.byType(WritingTranslationPracticeScreen), findsNothing);
    expect(observer.active.value, isFalse);
    expect(fixtures, 0);
    expect(tester.takeException(), isNull);
  });
}
