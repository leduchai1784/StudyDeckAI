import 'dart:convert';
import 'dart:io';

import 'catalog_fixture.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/features/grammar/screens/grammar_lesson_detail_screen.dart';
import 'package:studydeck_ai/features/grammar/widgets/grammar_answer_option.dart';
import 'package:studydeck_ai/features/grammar/data/grammar_lessons_repository.dart';
import 'package:studydeck_ai/features/flashcard/screens/deck_list_screen.dart';

void main() {
  const sourceLessonId = 'grm_01_word_forms';
  const mismatchSourceId = 'grm_03_pronouns';
  const lessonId = 'ui_fixture_grammar_word_forms';
  const attemptId = 'ui-consistency-attempt';
  final asset =
      jsonDecode(File('assets/data/grammar_lessons.json').readAsStringSync())
          as List;
  final sourceLesson = asset
      .cast<Map<String, dynamic>>()
      .singleWhere((entry) => entry['id'] == sourceLessonId);
  // A deliberately shortened legacy layout fixture cannot claim the actual
  // 50-question exact release identity. Keep the real content text and controls,
  // but use a distinct synthetic lesson ID for the original 3-question test.
  final lesson = <String, dynamic>{
    ...sourceLesson,
    'id': lessonId,
    'slug': 'ui-fixture-grammar-word-forms',
  };
  final unit = (lesson['subtopics'] as List).first as Map<String, dynamic>;
  final mismatchLesson = asset.cast<Map<String,dynamic>>()
      .singleWhere((entry) => entry['id'] == mismatchSourceId);
  final mismatchUnit = (mismatchLesson['subtopics'] as List).first as Map<String,dynamic>;
  final bundledQuestions =
      (unit['questions'] as List).cast<Map<String, dynamic>>();
  // Keep the original theory and controls, but submit a short, deterministic
  // Cloud unit so all viewport/scale combinations can exercise server review.
  final questions = bundledQuestions.take(3).toList();
  final expectedAnswers = {
    for (final question in questions) question['id']: '0'
  };
  var assessmentSteps = <String>[];
  var exactGateRequests = 0;
  var exactGateParams = <Map<String, dynamic>>[];
  useCatalogFixture(
      grammarLessons: [
        {
          ...lesson,
          'subtopics': [
            {...unit, 'questions': questions},
            ...(lesson['subtopics'] as List).skip(1),
          ],
        },
        sourceLesson,
        {
          ...mismatchLesson,
          'subtopics': [
            {...mismatchUnit, 'questions': (mismatchUnit['questions'] as List).take(3).toList()},
            ...(mismatchLesson['subtopics'] as List).skip(1),
          ],
        },
      ],
      assessmentRpc: (request) {
        final rpc = request.url.pathSegments.last;
        if (rpc == 'get_grammar_remaining_section') {
          // Record before assertions: a caught transport error must not hide
          // an unexpected preflight from the wrong-count rejection test.
          exactGateRequests++;
          expect(request.method, 'POST');
          final params = jsonDecode(request.body) as Map<String, dynamic>;
          exactGateParams.add(params);
          expect(params['p_external'], sourceLessonId);
          expect(params['p_section'], unit['id']);
          // Malformed projection is an unverified release, not an explicit
          // audience denial. Exact-source questions still cannot be answered.
          return <Object>[];
        }
        if (!const {
          'begin_assessment_attempt',
          'submit_assessment_answers',
          'get_assessment_review',
        }.contains(rpc)) {
          return null;
        }
        expect(request.method, 'POST');
        final params = jsonDecode(request.body) as Map<String, dynamic>;
        assessmentSteps.add(rpc);
        switch (rpc) {
          case 'begin_assessment_attempt':
            expect(params['p_kind'], 'grammar');
            expect(params['p_resource_id'], lessonId);
            expect(params['p_unit_id'], unit['id']);
            return attemptId;
          case 'submit_assessment_answers':
            expect(params['p_attempt_id'], attemptId);
            expect(params['p_answers'], expectedAnswers);
            return {
              'result_id': 'ui-consistency-result',
              'score': questions.where((q) => q['correctIndex'] == 0).length,
              'total_questions': questions.length,
              'band_score': null,
              'score_origin': 'server_exact_v1',
            };
          case 'get_assessment_review':
            expect(params['p_attempt_id'], attemptId);
            return {
              'attempt_id': attemptId,
              'transcripts': <String, String>{},
              'submitted_answers': expectedAnswers,
              'questions': {
                for (final question in questions)
                  question['id']: {
                    'answer': question['correctIndex'].toString(),
                    'explanation': question['explanation'],
                  }
              },
            };
        }
        throw StateError('Unhandled assessment RPC: $rpc');
      });
  setUp(() {
    assessmentSteps = [];
    exactGateRequests = 0;
    exactGateParams = [];
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('ui-consistency-owner');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
  });
  for (final size in const [
    Size(320, 568),
    Size(360, 640),
    Size(375, 812),
    Size(430, 932),
    Size(360, 800),
    Size(390, 844),
    Size(412, 915),
    Size(800, 1280)
  ]) {
    for (final scale in [1.0, 1.3, 1.5, 2.0]) {
      testWidgets('Deck catalog, search empty and filter $size scale $scale',
          (tester) async {
        final originalErrorHandler = FlutterError.onError;
        FlutterError.onError = (details) {
          debugPrint(details.toString());
          originalErrorHandler?.call(details);
        };
        addTearDown(() => FlutterError.onError = originalErrorHandler);
        tester.view.physicalSize = size * (scale == 1.3 ? 3 : 1);
        tester.view.devicePixelRatio = scale == 1.3 ? 3 : 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.runAsync(() async {
          if (CloudLearningCatalog.enabled) {
            await CloudLearningCatalog.instance.load('cefr');
            await CloudLearningCatalog.instance.ieltsTopics();
          }
          await tester.pumpWidget(MaterialApp(
              theme: AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!),
              home: const DeckListScreen()));
          await Future<void>.delayed(const Duration(milliseconds: 150));
        });
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'deck list');
        await tester.enterText(find.byType(TextField), 'no-results-ui-check');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'empty search');
        await tester.tap(find.byTooltip('Bộ lọc nâng cao'));
        await tester.pumpAndSettle();
        expect(find.text('Áp dụng'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'filter sheet');
      });
      testWidgets(
          'Grammar theory, exercise and locked answer $size scale $scale',
          (tester) async {
        final originalErrorHandler = FlutterError.onError;
        FlutterError.onError = (details) {
          debugPrint(details.toString());
          originalErrorHandler?.call(details);
        };
        addTearDown(() => FlutterError.onError = originalErrorHandler);
        tester.view.physicalSize = size * (scale == 1.3 ? 3 : 1);
        tester.view.devicePixelRatio = scale == 1.3 ? 3 : 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.runAsync(() async {
          final messenger = tester.binding.defaultBinaryMessenger;
          if (!CloudLearningCatalog.enabled) {
            // Keyed lessons intentionally aren't in the production app bundle.
            // Expose the repository-only fixture to this offline test read.
            messenger.setMockMessageHandler('flutter/assets', (message) async {
              if (message == null ||
                  utf8.decode(Uint8List.sublistView(message)) !=
                      'assets/data/grammar_lessons.json') {
                return null;
              }
              return ByteData.sublistView(Uint8List.fromList(
                utf8.encode(jsonEncode([lesson])),
              ));
            });
          }
          try {
            await GrammarLessonsRepository.instance.getAllLessons();
          } finally {
            if (!CloudLearningCatalog.enabled) {
              messenger.setMockMessageHandler('flutter/assets', null);
            }
          }
        });
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!),
          home: const GrammarLessonDetailScreen(lessonId: lessonId),
        ));
        await tester.pumpAndSettle();
        final theoryError = tester.takeException();
        if (theoryError is FlutterError) {
          debugPrint(theoryError.toString(minLevel: DiagnosticLevel.hidden));
        }
        expect(theoryError, isNull, reason: 'theory');
        expect(find.text('Lý thuyết'), findsOneWidget);
        final questionCount = CloudLearningCatalog.enabled
            ? questions.length
            : bundledQuestions.length;
        final exerciseTab = find.widgetWithText(Tab, 'Bài tập');
        expect(exerciseTab, findsOneWidget);
        await tester.tap(exerciseTab);
        await tester.pumpAndSettle();
        expect(find.text('CÂU 1 / $questionCount'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'exercise');
        final options = find.byType(GrammarAnswerOption);
        final first = options.first;
        await tester.ensureVisible(first);
        await tester.tap(first);
        await tester.pumpAndSettle();
        expect(tester.widget<GrammarAnswerOption>(first).selected, isTrue);
        if (CloudLearningCatalog.enabled) {
          expect(tester.widget<GrammarAnswerOption>(first).answered, isFalse);
          expect(find.textContaining('Đáp án chính xác là:'), findsNothing);
          expect(assessmentSteps, isEmpty,
              reason: 'selection is not submission');
          expect(exactGateRequests, 0, reason: 'legacy fixture avoids exact RPC');
          final next = find.text('Câu tiếp theo');
          for (var index = 1; index < questions.length; index++) {
            await tester.tap(next);
            await tester.pumpAndSettle();
            expect(find.text('CÂU ${index + 1} / ${questions.length}'),
                findsOneWidget);
            await tester.ensureVisible(first);
            await tester.tap(first);
            await tester.pumpAndSettle();
          }
          final submit = find.text('Nộp bài để kiểm tra');
          // PostgREST can decode responses on the real event loop.
          await tester.runAsync(() => tester.tap(submit));
          for (var attempt = 0; attempt < 40; attempt++) {
            await tester.pump();
            if (tester.widget<GrammarAnswerOption>(first).answered) break;
            await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 25)));
          }
          await tester.pumpAndSettle();
          expect(assessmentSteps, [
            'begin_assessment_attempt',
            'submit_assessment_answers',
            'get_assessment_review',
          ]);
        }
        expect(tester.widget<GrammarAnswerOption>(first).answered, isTrue);
        expect(tester.widget<GrammarAnswerOption>(first).selected, isTrue);
        final alternate = options.at(1);
        await tester.ensureVisible(alternate);
        await tester.tap(alternate);
        await tester.pumpAndSettle();
        expect(tester.widget<GrammarAnswerOption>(first).selected, isTrue,
            reason: 'checked answer must stay locked');
        expect(tester.widget<GrammarAnswerOption>(alternate).selected, isFalse);
        final firstKey = questions.first;
        expect(tester.widget<GrammarAnswerOption>(first).correct,
            firstKey['correctIndex'] == 0);
        expect(find.text('Chính xác!'), findsNothing);
        expect(find.text('Chưa đúng!'), findsNothing);
        final feedback = find.text(firstKey['explanation'] as String);
        expect(feedback, findsOneWidget);
        await tester.ensureVisible(feedback);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'answer feedback');
      });

      testWidgets('Exact Grammar unverified reference preview $size scale $scale',
          (tester) async {
        if (!CloudLearningCatalog.enabled) return;
        final originalErrorHandler = FlutterError.onError;
        FlutterError.onError = (details) {
          debugPrint(details.toString());
          originalErrorHandler?.call(details);
        };
        addTearDown(() => FlutterError.onError = originalErrorHandler);
        tester.view.physicalSize = size * (scale == 1.3 ? 3 : 1);
        tester.view.devicePixelRatio = scale == 1.3 ? 3 : 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.runAsync(() => GrammarLessonsRepository.instance.getAllLessons());
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!),
          home: const GrammarLessonDetailScreen(lessonId: sourceLessonId),
        ));
        await tester.pumpAndSettle();
        expect(find.text('Lý thuyết'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'exact theory');
        await tester.tap(find.widgetWithText(Tab, 'Bài tập'));
        for (var i = 0; i < 20; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
          await tester.pump();
          if (find.textContaining('Chưa xác minh được khả năng chấm điểm.').evaluate().isNotEmpty) break;
        }
        await tester.pumpAndSettle();
        final gate = find.textContaining('Chưa xác minh được khả năng chấm điểm.');
        expect(gate, findsOneWidget);
        expect(find.textContaining('Chưa mở chấm điểm phần này'), findsNothing);
        expect(find.text('Thử lại kiểm tra chấm điểm'), findsOneWidget);
        await tester.ensureVisible(gate);
        await tester.pumpAndSettle();
        expect(find.text('CÂU 1 / ${bundledQuestions.length}'), findsOneWidget);
        final first = find.byType(GrammarAnswerOption).first;
        await tester.ensureVisible(first);
        await tester.pumpAndSettle();
        final answer = tester.widget<GrammarAnswerOption>(first);
        expect(answer.onTap, isNull);
        expect(answer.selected, isFalse);
        expect(answer.answered, isFalse);
        expect(exactGateRequests, greaterThanOrEqualTo(1));
        expect(exactGateParams.length, exactGateRequests);
        expect(exactGateParams.every((p) => p['p_external'] == sourceLessonId && p['p_section'] == unit['id']), isTrue);
        expect(assessmentSteps, isEmpty);
        expect(tester.takeException(), isNull, reason: 'exact unavailable preview');
      });
    }
  }

  testWidgets('Grammar exact wrong-count production ID rejects before RPC at 320dp x2',
      (tester) async {
    if (!CloudLearningCatalog.enabled) return;
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() => GrammarLessonsRepository.instance.getAllLessons());
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!),
      home: const GrammarLessonDetailScreen(lessonId: mismatchSourceId),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'Bài tập'));
    await tester.pumpAndSettle();
    final gate = find.textContaining('Chưa xác minh được khả năng chấm điểm.');
    expect(gate, findsOneWidget);
    expect(find.textContaining('Chưa mở chấm điểm phần này'), findsNothing);
    expect(find.text('Thử lại kiểm tra chấm điểm'), findsOneWidget);
    await tester.ensureVisible(gate);
    await tester.pumpAndSettle();
    expect(find.text('CÂU 1 / 3'), findsOneWidget);
    final first = find.byType(GrammarAnswerOption).first;
    await tester.ensureVisible(first);
    await tester.pumpAndSettle();
    final answer = tester.widget<GrammarAnswerOption>(first);
    expect(answer.onTap, isNull);
    expect(answer.selected, isFalse);
    expect(answer.answered, isFalse);
    expect(exactGateRequests, 0, reason: 'wrong count rejected before transport');
    expect(assessmentSteps, isEmpty);
    expect(tester.takeException(), isNull, reason: 'exact wrong-count reference preview');
  });
}
