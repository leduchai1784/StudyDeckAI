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
import 'package:studydeck_ai/features/skills/writing/models/writing_model.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_catalog_repository.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_tests_list_screen.dart';
import 'package:studydeck_ai/services/study_time_service.dart';

const _preview = WritingPrompt(
  id: 'synthetic-task1-preview',
  taskType: WritingTaskType.task1,
  category: WritingCategory.barChart,
  categoryLabel: 'Bar Chart',
  title: 'Synthetic chart preview',
  promptText: 'Describe the chart in this invented test exercise.',
  minWords: 150,
  timeMinutes: 20,
  sampleEssayBand8: '',
);
const _essay = WritingPrompt(
  id: 'synthetic-task2',
  taskType: WritingTaskType.task2,
  category: WritingCategory.opinion,
  categoryLabel: 'Opinion Essay',
  title: 'Synthetic essay',
  promptText: 'Discuss daily study habits in this invented test exercise.',
  sampleEssayBand8: '',
);

class _Clock {
  DateTime now = DateTime(2026, 12, 26, 2);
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
  var providerRequests = 0;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://writing-time.invalid',
      publishableKey: 'fixture-public',
      authOptions: const FlutterAuthClientOptions(
          autoRefreshToken: false, detectSessionInUri: false),
      // No real account or AI provider. The fixture has no grading access.
      httpClient: MockClient((request) async {
        if (request.url.path.contains('/functions/')) providerRequests++;
        Object body = [];
        if (request.url.path.endsWith('/courses')) {
          body = [{
            'id': 'writing-fixture',
            'description': jsonEncode({
              'format': 'studydeck.catalog.release.v1',
              'state': 'ready',
              'usage': 'reference_study',
              'lesson_count': 2,
            }),
          }];
        } else if (request.url.path.endsWith('/lessons')) {
          body = [
            for (final (index, prompt) in [_preview, _essay].indexed)
              {
                'id': prompt.id,
                'order_index': index,
                'content': jsonEncode({
                  'format': 'studydeck.catalog.lesson.v1',
                  'kind': 'writing_prompts',
                  'external_id': prompt.id,
                  'payload': prompt.toJson(),
                }),
              },
          ];
        }
        return http.Response(jsonEncode(body), 200, request: request,
            headers: {'content-type': 'application/json'});
      }),
    );
  });
  tearDownAll(() => Supabase.instance.dispose());

  for (final width in [320.0, 390.0]) {
    testWidgets('Writing preview is not active study at $width', (tester) async {
      SharedPreferences.setMockInitialValues({});
      UserScope.instance.selectForTesting('writing-time-A');
      addTearDown(() => UserScope.instance.selectForTesting(null));
      providerRequests = 0;
      WritingCatalogRepository.instance.clearCache();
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
          (item) => item.path == '/writing/practice');
      final router = GoRouter(
        initialLocation: '/',
        observers: [observer],
        routes: [
          GoRoute(path: '/', builder: (context, _) => Scaffold(
            body: Column(children: [
              TextButton(
                onPressed: () => context.push('/writing/practice',
                    extra: {'prompt': _preview}),
                child: const Text('Direct preview'),
              ),
              TextButton(
                onPressed: () => context.push('/preview-list'),
                child: const Text('Preview list'),
              ),
              TextButton(
                onPressed: () => context.push('/essay-list'),
                child: const Text('Essay list'),
              ),
              TextButton(
                onPressed: () => context.push('/writing/practice',
                    extra: {'prompt': _essay}),
                child: const Text('Direct essay'),
              ),
            ]),
          )),
          GoRoute(path: '/preview-list', builder: (_, __) =>
            WritingTestsListScreen(loadPrompts: () async => [_preview])),
          GoRoute(path: '/essay-list', builder: (_, __) =>
            WritingTestsListScreen(loadPrompts: () async => [_essay])),
          route,
          GoRoute(path: '/writing', builder: (_, __) => const Text('Catalog')),
          GoRoute(path: '/writing/tests', builder: (_, __) => const Text('Tests')),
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
      Future<void> tap(String label) async {
        final target = find.text(label);
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pump();
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pumpAndSettle();
      }
      final previewMessage = find.textContaining('Đề này chỉ có thể xem trước');
      try {
        // Recommendation/GoRouter entry and list/Navigator entry must both
        // exclude the actual preview-only UI, not just a fixture route.
        await tap('Direct preview');
        expect(previewMessage, findsOneWidget);
        expect(find.byType(TextField), findsNothing);
        expect(observer.active.value, isFalse);
        await clock.advance(tester, 10);
        router.pop();
        await tester.pumpAndSettle();

        await tap('Preview list');
        await tap('Xem trước');
        expect(previewMessage, findsOneWidget);
        expect(find.byType(TextField), findsNothing);
        expect(observer.active.value, isFalse);
        await clock.advance(tester, 10);
        Navigator.of(tester.element(previewMessage)).pop();
        await tester.pumpAndSettle();
        router.pop();
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          expect((await ledger.today()).milliseconds, 0);
        });

        await tap('Essay list');
        await tap('Vào viết bài');
        final editor = find.byType(TextField);
        expect(editor, findsOneWidget);
        expect(observer.active.value, isTrue);
        await clock.advance(tester, 5);
        await tester.ensureVisible(editor);
        await tester.enterText(editor, 'A synthetic essay draft.');
        await tester.pumpAndSettle();
        await tap('Nộp bài');
        expect(find.text('Xem lại bài viết'), findsOneWidget);
        expect(observer.active.value, isFalse);
        await clock.advance(tester, 10); // Covered by local review.
        await tap('Sửa bài');
        expect(observer.active.value, isTrue);
        expect(tester.widget<TextField>(editor).controller!.text,
            'A synthetic essay draft.');
        await clock.advance(tester, 5);

        await tester.tap(find.byTooltip('Quay lại'));
        await tester.pumpAndSettle();
        await tap('Rời bài');
        expect(find.text('Vào viết bài'), findsOneWidget);
        await tester.runAsync(() async {
          expect((await ledger.today()).milliseconds, 10000);
        });
        await tap('Vào viết bài');
        expect(tester.widget<TextField>(editor).controller!.text,
            'A synthetic essay draft.');
        await tester.tap(find.byTooltip('Quay lại'));
        await tester.pumpAndSettle();
        await tap('Rời bài');
        router.pop();
        await tester.pumpAndSettle();

        // The playable direct route is still active. A retained stale owner
        // must stop the phase; the old route cannot credit the new owner.
        await tap('Direct essay');
        expect(editor, findsOneWidget);
        expect(observer.active.value, isTrue);
        UserScope.instance.selectForTesting('writing-time-B');
        await tester.pumpAndSettle();
        expect(find.text('Phiên đăng nhập đã hết hạn'), findsOneWidget);
        expect(editor, findsNothing);
        expect(observer.active.value, isFalse);
        await clock.advance(tester, 15);
        await tester.runAsync(() async {
          expect((await StudyTimeLedger(now: () => clock.now).today()).milliseconds, 0);
        });
        UserScope.instance.selectForTesting('writing-time-A');
        await tester.pumpAndSettle();
        expect(observer.active.value, isFalse);
        await tester.runAsync(() async {
          expect((await StudyTimeLedger(now: () => clock.now).today()).milliseconds, 10000);
        });
        expect(providerRequests, 0);
      } finally {
        await tester.pumpWidget(const SizedBox());
        router.dispose();
        observer.active.dispose();
        observer.revision.dispose();
      }
    });
  }
}
