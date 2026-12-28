// Synthetic local catalog transport. Exercises production GoRouter and SM2 UI.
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
import 'package:studydeck_ai/features/flashcard/screens/flashcard_review_screen.dart';
import 'package:studydeck_ai/features/learning/widgets/learning_overview.dart';
import 'package:studydeck_ai/models/edu_word.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/survey_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final catalogCalls = <String>[];
  const owner = 'sm2-fallback-owner';
  const missingId = 99000999;
  const deck = 'A1';
  const args = {
    'level': 'SM2_REVIEW',
    'levelTitle': 'Ôn đến hạn',
    'mode': 'smart_review',
  };

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await SurveyService().loadSurveyData();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
    await Supabase.initialize(
      url: 'https://sm2-fallback.invalid',
      publishableKey: 'test-public',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
      ),
      httpClient: MockClient((request) async {
        // A complete current public inventory, with no saved due ID. The
        // resolver must finish all five collections, not fail on transport.
        expect(request.method, 'GET');
        final path = request.url.path;
        catalogCalls.add(path);
        Object result;
        if (path.endsWith('/courses')) {
          final ns = request.url.queryParameters['topic']!.split('.').last;
          expect(['cefr', 'ielts_legacy', 'ielts_open', 'expanded_cefr',
            'expanded_topic'], contains(ns));
          result = [
            {
              'id': ns,
              'description': jsonEncode({
                'format': 'studydeck.catalog.release.v1',
                'state': ns.startsWith('expanded_') ? 'pending_review' : 'ready',
                'lesson_count': 1,
              }),
            },
          ];
        } else if (path.endsWith('/lessons')) {
          final ns = request.url.queryParameters['course_id']!.replaceFirst('eq.', '');
          final number = ['cefr', 'ielts_legacy', 'ielts_open', 'expanded_cefr',
            'expanded_topic'].indexOf(ns);
          expect(number, greaterThanOrEqualTo(0));
          final id = ns == 'cefr' ? 'A1' : ns == 'expanded_cefr'
              ? 'CEFR_A1' : 'IELTS_FIXTURE_$number';
          result = [
            {
              'id': '$ns-0',
              'course_id': ns,
              'title': 'Current fixture $number',
              'order_index': 0,
              'content': jsonEncode({
                'format': 'studydeck.catalog.lesson.v1',
                'kind': 'vocabulary_topic',
                'external_id': id,
                'payload': {
                  'id': id,
                  'title': 'Current fixture $number',
                  'words': [
                    {
                      'id': 61000 + number,
                      'title': 'fixture word',
                      'viword': 'nghĩa',
                      'description': 'definition',
                      'part_of_speech': 'noun',
                      'transcription': '/test/',
                      'example': 'example',
                      'level': ns == 'cefr' || ns == 'expanded_cefr' ? 'A1' : 'IELTS',
                    },
                  ],
                },
              }),
            },
          ];
        } else {
          throw StateError('Unexpected catalog request: $path');
        }
        return http.Response(jsonEncode(result), 200,
            request: request,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }),
    );
  });

  tearDownAll(() => Supabase.instance.dispose());
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPreferences.getInstance();
    UserScope.instance.selectForTesting(owner);
    CloudLearningCatalog.instance.clearCache();
    catalogCalls.clear();
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 100; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 50));
      if (i >= 8 &&
          find.byType(CircularProgressIndicator).evaluate().isEmpty &&
          !tester.binding.hasScheduledFrame) {
        break;
      }
    }
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 3));
  }

  Future<GoRouter> open(WidgetTester tester, double width) async {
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
    final router = GoRouter(initialLocation: '/learning', routes: userRoutes);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.lightTheme, routerConfig: router));
    await settle(tester);
    expect(find.byType(LearningOverview), findsOneWidget);
    return router;
  }

  Future<FlashcardProgressService> seedDue() async {
    final service = FlashcardProgressService();
    await service.updateCardAnswerGlobal(missingId, false, targetDeckId: deck);
    return service;
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('unavailable saved due can choose other lessons at $width',
        (tester) async {
      final service = await seedDue();
      final due = await service.getGlobalDueFlashcardsSummary(strict: true);
      expect(due.totalDueCount, 1);
      expect(due.orderedIds, [missingId]);
      final before = (await service.getCardStats(deck))[missingId]!.toJson();

      final router = await open(tester, width);
      expect(catalogCalls, isEmpty);
      router.push('/flashcard-review', extra: args);
      await settle(tester);
      expect(find.byType(FlashcardReviewScreen), findsOneWidget);
      expect(find.text('Không thể tải bộ thẻ'), findsOneWidget);
      expect(find.textContaining('Lịch ôn đã lưu không bị thay đổi'), findsOneWidget);
      expect(find.text('Không có thẻ cần học hoặc ôn'), findsNothing);
      expect(find.text('Thử lại'), findsOneWidget);
      expect(catalogCalls.where((path) => path.endsWith('/courses')), hasLength(7));
      expect(catalogCalls.where((path) => path.endsWith('/lessons')), hasLength(7));

      // A deliberate retry still does the existing fresh resolution.
      await tester.tap(find.text('Thử lại'));
      await settle(tester);
      expect(find.text('Không thể tải bộ thẻ'), findsOneWidget);
      expect(catalogCalls.where((path) => path.endsWith('/courses')), hasLength(14));

      // No automatic catalog request/navigation on the unavailable state.
      final calls = List<String>.from(catalogCalls);
      final choose = find.text('Chọn bài học khác');
      await tester.ensureVisible(choose);
      await tester.tap(choose);
      await settle(tester);
      expect(find.byType(FlashcardReviewScreen), findsNothing);
      expect(find.byType(LearningOverview), findsOneWidget);
      expect(router.routerDelegate.currentConfiguration.uri.path, '/learning');
      expect(catalogCalls, calls);
      final after = await service.getGlobalDueFlashcardsSummary(strict: true);
      expect(after.totalDueCount, 1);
      expect(after.orderedIds, [missingId]);
      expect((await service.getCardStats(deck))[missingId]!.toJson(), before);
      expect(tester.takeException(), isNull);
    }, skip: !CloudLearningCatalog.enabled);
  }

  testWidgets('a truly empty due queue offers a choice without claiming an error',
      (tester) async {
    final router = await open(tester, 390);
    router.push('/flashcard-review', extra: args);
    await settle(tester);
    expect(find.text('Không có thẻ cần học hoặc ôn'), findsOneWidget);
    expect(find.text('Không thể tải bộ thẻ'), findsNothing);
    expect(find.text('Thử lại'), findsNothing);
    expect(find.text('Chọn bài học khác'), findsOneWidget);
    expect(catalogCalls, isEmpty);
    await tester.tap(find.text('Chọn bài học khác'));
    await settle(tester);
    expect(find.byType(LearningOverview), findsOneWidget);
    expect(catalogCalls, isEmpty);
  }, skip: !CloudLearningCatalog.enabled);

  testWidgets('old account cannot use fallback after account change',
      (tester) async {
    await seedDue();
    final router = await open(tester, 390);
    router.push('/flashcard-review', extra: args);
    await settle(tester);
    expect(find.text('Chọn bài học khác'), findsOneWidget);
    UserScope.instance.selectForTesting('another-learner');
    await settle(tester);
    expect(find.byType(FlashcardReviewScreen), findsOneWidget);
    expect(find.text('Chọn bài học khác'), findsNothing);
    expect(find.text('Thử lại'), findsNothing);
    expect((await FlashcardProgressService()
        .getGlobalDueFlashcardsSummary(strict: true)).totalDueCount, 0);
  }, skip: !CloudLearningCatalog.enabled);

  testWidgets('ordinary unbound empty list resolves current deck, not SM2 actions',
      (tester) async {
    final router = await open(tester, 390);
    router.push('/flashcard-review', extra: {
      'level': 'A1',
      'levelTitle': 'Từ vựng A1',
      'mode': 'review_all',
      'customWords': const <EduWord>[],
    });
    await settle(tester);
    // An arbitrary caller's empty list is not a materialized empty source.
    // The current approved A1 deck is resolved instead, still without any
    // special SM2 recovery actions.
    expect(find.text('fixture word'), findsOneWidget);
    expect(find.text('Không có thẻ cần học hoặc ôn'), findsNothing);
    expect(find.text('Chọn bài học khác'), findsNothing);
    expect(find.textContaining('Lịch ôn đã lưu'), findsNothing);
    expect(catalogCalls.where((path) => path.endsWith('/courses')), hasLength(4));
    expect(catalogCalls.where((path) => path.endsWith('/lessons')), hasLength(3));
    expect(tester.takeException(), isNull);
  });
}
