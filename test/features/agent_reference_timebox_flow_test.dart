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
import 'package:studydeck_ai/features/skills/speaking/data/speaking_forecast_repository.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_practice_screen.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_catalog_repository.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_practice_screen.dart';
import 'package:studydeck_ai/models/material_progress.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';
import 'package:studydeck_ai/services/reference_practice_timebox_service.dart';
import 'package:studydeck_ai/services/roadmap_preferences_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';

import 'speaking_cloud_fixture.dart';

class _PlanRepo extends MaterialProgressRepository {
  _PlanRepo(this.due) : super(loadIpa: false);
  final int due;

  @override
  Future<MaterialProgressSnapshot> load() async => MaterialProgressSnapshot(
      modules: const [MaterialModuleProgress(MaterialModule.grammar, [])],
      dueCards: due, reviewedToday: 0, completedDecks: 0);

  @override
  Future<int?> readSavedDueCount() async => due;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  String speakingFault = '';
  String writingText = 'Discuss education in cities.';
  bool writingReady = true;
  var sourceReads = 0, providerRequests = 0;
  late http.Client speaking;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    speaking = speakingFixture(fault: () => speakingFault);
    await Supabase.initialize(
      url: 'https://agent-reference-fixture.invalid',
      publishableKey: 'test-public',
      authOptions: const FlutterAuthClientOptions(
          autoRefreshToken: false, detectSessionInUri: false),
      httpClient: MockClient((request) async {
        if (request.url.path.contains('/functions/')) {
          providerRequests++;
          return http.Response('{}', 503, request: request);
        }
        final query = request.url.queryParameters;
        if ((query['topic']?.contains('speaking_forecast') ?? false) ||
            query['course_id'] == 'eq.fixture') {
          sourceReads++;
          return speaking.get(request.url, headers: request.headers);
        }
        Object body;
        if (request.url.path.endsWith('/courses') &&
            (query['topic']?.contains('writing_prompts') ?? false)) {
          sourceReads++;
          body = [{
            'id': 'writing-fixture',
            'description': jsonEncode({
              'format': 'studydeck.catalog.release.v1',
              'state': writingReady ? 'ready' : 'revoked',
              'usage': 'reference_study',
              'lesson_count': 1,
            }),
          }];
        } else if (request.url.path.endsWith('/lessons') &&
            query['course_id'] == 'eq.writing-fixture') {
          sourceReads++;
          body = [{
            'id': 'writing-row',
            'order_index': 0,
            'content': jsonEncode({
              'format': 'studydeck.catalog.lesson.v1',
              'kind': 'writing_prompts',
              'external_id': 'writing-reference-fixture',
              'payload': {
                'id': 'writing-reference-fixture',
                'taskType': 'task2',
                'category': 'opinion',
                'categoryLabel': 'Opinion',
                'title': 'Cloud Task 2 fixture',
                'promptText': writingText,
                'minWords': 250,
                'timeMinutes': 40,
                'sampleEssayBand8': '',
                'usefulVocab': [],
              },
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

  tearDownAll(() async {
    speaking.close();
    await Supabase.instance.dispose();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('agent-reference-widget-a');
    SpeakingForecastRepository.clearCache();
    WritingCatalogRepository.instance.clearCache();
    speakingFault = '';
    writingReady = true;
    writingText = 'Discuss education in cities.';
    sourceReads = providerRequests = 0;
  });

  tearDown(() {
    UserScope.instance.selectForTesting(null);
    SpeakingForecastRepository.clearCache();
    WritingCatalogRepository.instance.clearCache();
  });

  void mockMedia(WidgetTester tester) {
    final messenger = tester.binding.defaultBinaryMessenger;
    void channel(String name, Future<dynamic> Function(MethodCall) handler) {
      messenger.setMockMethodCallHandler(MethodChannel(name), handler);
      addTearDown(() =>
          messenger.setMockMethodCallHandler(MethodChannel(name), null));
    }
    channel('flutter_tts', (_) async => 1);
    channel('xyz.luan/audioplayers.global', (_) async => null);
    channel('xyz.luan/audioplayers.global/events', (_) async => null);
    channel('xyz.luan/audioplayers', (call) async {
      if (call.method == 'create') {
        channel('xyz.luan/audioplayers/events/${call.arguments['playerId']}',
            (_) async => null);
      }
      return null;
    });
    channel('com.llfbandit.record/messages', (_) async => null);
  }

  Future<GoRouter> mount(WidgetTester tester, String skill, double width,
      {bool dark = false, int due = 0, int actual = 28}) async {
    await RoadmapPreferencesService().save(minutes: 30, skills: {skill});
    final ledger = StudyTimeLedger();
    await ledger.add({ledger.currentDateKey:
        actual * Duration.millisecondsPerMinute});
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    mockMedia(tester);
    final router = GoRouter(initialLocation: '/agent', routes: [
      GoRoute(path: '/agent', builder: (_, __) => MaterialRoadmapScreen(
        agentFocused: true, repository: _PlanRepo(due),
      )),
      ...userRoutes,
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.5)),
        child: child!,
      ),
    ));
    await tester.pumpAndSettle();
    return router;
  }

  Future<void> tap(WidgetTester tester, Finder action) async {
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    await tester.tap(action);
    await tester.pumpAndSettle();
  }

  // Speaking resolves a full paged publication twice. A settled animation
  // alone is not evidence that all asynchronous source reads have completed.
  Future<void> awaitState(WidgetTester tester, bool Function() ready) async {
    final elapsed = Stopwatch()..start();
    while (!ready() && elapsed.elapsed < const Duration(seconds: 10)) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpAndSettle();
  }

  final target = find.byKey(const ValueKey('agent-reference-timebox'));

  for (final width in [320.0, 390.0]) {
    for (final skill in ['speaking', 'writing']) {
      testWidgets('Explicit Agent $skill opens actual current practice at $width',
          (tester) async {
        if (skill == 'speaking') {
          // Verify the test transport's complete publication and canonical
          // route cache independently, then discard it so the actual Agent
          // test exercises a cold source lookup rather than preloaded data.
          await tester.runAsync(() async {
            await SpeakingForecastRepository.ensureLoaded();
            expect(SpeakingForecastRepository.getAllTopics(), hasLength(112));
            expect(await SpeakingForecastRepository.loadFreshReferenceTopics(),
                hasLength(112));
            final proof = await ReferencePracticeTimeboxService(
                UserScope.instance.capture()).choose({'speaking'});
            expect(proof?.topic?.id,
                SpeakingForecastRepository.getAllTopics().first.id);
          });
          SpeakingForecastRepository.clearCache();
          sourceReads = 0;
        }
        final router = await mount(tester, skill, width, dark: width == 390);
        expect(sourceReads, 0);
        final propose = find.text('Xem gợi ý hôm nay');
        await tester.ensureVisible(propose);
        await tester.tap(propose);
        await tester.pump();
        await awaitState(tester, () => target.evaluate().isNotEmpty ||
            find.text('Làm mới gợi ý').evaluate().isNotEmpty);
        expect(find.text('2/2 phút đề xuất'), findsOneWidget,
            reason: 'Source reads: $sourceReads; skill: $skill');
        expect(target, findsOneWidget);
        expect(find.textContaining('không phải thời lượng làm xong bài'),
            findsOneWidget);
        expect(providerRequests, 0);
        expect(sourceReads, greaterThan(0));
        final before = sourceReads;
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pump();
        await awaitState(tester, () => skill == 'speaking'
            ? find.byType(SpeakingPracticeScreen).evaluate().isNotEmpty
            : find.byType(WritingPracticeScreen).evaluate().isNotEmpty);
        expect(sourceReads, greaterThan(before));
        if (skill == 'speaking') {
          expect(router.state.uri.path, '/speaking/practice');
          final practice = tester.widget<SpeakingPracticeScreen>(
              find.byType(SpeakingPracticeScreen));
          expect(practice.topic.id,
              SpeakingForecastRepository.getAllTopics().first.id);
          expect(practice.launchLease?.isCurrent, isTrue);
        } else {
          expect(router.state.uri.path, '/writing/practice');
          final practice = tester.widget<WritingPracticeScreen>(
              find.byType(WritingPracticeScreen));
          expect(practice.prompt.id, 'writing-reference-fixture');
          expect(practice.prompt.promptText, writingText);
          expect(practice.launchLease?.isCurrent, isTrue);
        }
        expect(providerRequests, 0);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }

  testWidgets('Speaking public preview cache cannot bypass unavailable current reference scope',
      (tester) async {
    final router = await mount(tester, 'speaking', 390, dark: true);
    speakingFault = 'wrong-scope';
    final propose = find.text('Xem gợi ý hôm nay');
    await tester.ensureVisible(propose);
    await tester.tap(propose);
    await tester.pump();
    await awaitState(tester,
        () => find.text('Làm mới gợi ý').evaluate().isNotEmpty);
    expect(find.text('Làm mới gợi ý'), findsOneWidget);
    expect(target, findsNothing);
    expect(router.state.uri.path, '/agent');
    expect(find.byType(SpeakingPracticeScreen), findsNothing);
    expect(sourceReads, greaterThan(0));
    expect(providerRequests, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Unavailable or changed source cannot open a stale suggestion',
      (tester) async {
    final router = await mount(tester, 'writing', 320);
    writingReady = false;
    await tap(tester, find.text('Xem gợi ý hôm nay'));
    expect(target, findsNothing);
    writingReady = true;
    await tap(tester, find.text('Làm mới gợi ý'));
    expect(target, findsOneWidget);
    writingText = 'Revised current source.';
    await tap(tester, target);
    expect(target, findsNothing);
    expect(router.state.uri.path, '/agent');
    expect(find.byType(WritingPracticeScreen), findsNothing);
    expect(find.textContaining('Bài luyện hiện không khả dụng'), findsOneWidget);
    expect(providerRequests, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Due work owns all remaining time; goal reached is optional',
      (tester) async {
    await mount(tester, 'speaking', 390, dark: true, due: 2);
    await tap(tester, find.text('Xem gợi ý hôm nay'));
    expect(find.text('2/2 phút đề xuất'), findsOneWidget);
    expect(target, findsNothing);
    expect(sourceReads, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Reached daily goal does not read reference until explicit extra',
      (tester) async {
    await mount(tester, 'writing', 390, actual: 30);
    expect(sourceReads, 0);
    expect(target, findsNothing);
    await tap(tester, find.text('Học thêm'));
    expect(find.text('5/5 phút đề xuất'), findsOneWidget);
    expect(target, findsOneWidget);
    expect(find.textContaining('Gợi ý học thêm tự chọn'), findsOneWidget);
    expect(providerRequests, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Old reference action cannot adopt owner after A→B→A',
      (tester) async {
    final router = await mount(tester, 'writing', 320);
    await tap(tester, find.text('Xem gợi ý hôm nay'));
    final old = tester.widget<ListTile>(target).onTap!;
    final before = sourceReads;
    UserScope.instance.selectForTesting('agent-reference-widget-b');
    UserScope.instance.selectForTesting('agent-reference-widget-a');
    old();
    await tester.pumpAndSettle();
    expect(sourceReads, before);
    expect(router.state.uri.path, '/agent');
    expect(target, findsNothing);
    expect(find.byType(WritingPracticeScreen), findsNothing);
    expect(providerRequests, 0);
    expect(tester.takeException(), isNull);
  });
}
