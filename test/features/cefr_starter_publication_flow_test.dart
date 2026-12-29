// Synthetic catalog only. Exercises actual Home CTA and canonical CEFR route.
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
import 'package:studydeck_ai/features/flashcard/screens/flashcard_review_screen.dart';
import 'package:studydeck_ai/features/home/screens/home_screen.dart';
import 'package:studydeck_ai/features/learning/screens/ielts_topic_screen.dart';
import 'package:studydeck_ai/features/learning/topic_flashcard_entry.dart';
import 'package:studydeck_ai/features/placement_test/domain/entry_check.dart';
import 'package:studydeck_ai/models/vocabulary_catalog.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/entry_check_recommendation.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';
import 'package:studydeck_ai/services/survey_service.dart';
import 'package:studydeck_ai/services/vocabulary_practice_score_repository.dart';

const level = 'A1';
const owner = 'cefr-starter-owner';
const lessonId = 'fixture-cefr-A1';
const wordIds = [7001, 7002];
bool _distinctGlosses = false;

Map<String, dynamic> word(int id, String title) => {
      'id': id, 'title': title, 'viword': _distinctGlosses ? 'Nghĩa $id' : 'nghĩa',
      'description': 'definition', 'part_of_speech': 'noun',
      'transcription': '/test/', 'example': 'example', 'level': level,
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var bind = true;
  var available = true;
  var duplicate = false;
  var expandedUnknown = false;
  String review = 'approved';
  var holdNext = false;
  Completer<void>? held;
  final calls = <String>[];

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await SurveyService().loadSurveyData();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
    await Supabase.initialize(
      url: 'https://cefr-starter.invalid',
      publishableKey: 'fixture-public',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false, detectSessionInUri: false),
      httpClient: MockClient((request) async {
        expect(request.method, 'GET');
        final name = request.url.pathSegments.last;
        calls.add(name);
        Object result;
        if (name == 'courses') {
          final ns = request.url.queryParameters['topic']!.split('.').last;
          expect(['cefr', 'expanded_cefr'], contains(ns));
          if (ns == 'expanded_cefr' && expandedUnknown) {
            return http.Response('{"message":"Unavailable expanded catalog"}', 503,
                request: request, headers: {'content-type': 'application/json'});
          }
          result = [{
            'id': ns,
            'description': jsonEncode({
              'format': 'studydeck.catalog.release.v1',
              'state': ns == 'cefr' ? 'ready' : 'pending_review',
              'lesson_count': ns == 'cefr' && available ? 1 : 0,
            }),
          }];
        } else if (name == 'lessons') {
          expect(request.url.queryParameters['course_id'], 'eq.cefr');
          final select = request.url.queryParameters['select'];
          // No bulk topic fetch from fallback; summary then exact detail only.
          expect(select, anyOf('id,title,order_index', 'id,course_id,order_index,content'));
          result = [
            if (available) {
              'id': lessonId, 'course_id': 'cefr', 'title': 'Base A1', 'order_index': 0,
              'content': jsonEncode({
                'format': 'studydeck.catalog.lesson.v1',
                'kind': 'vocabulary_topic',
                'external_id': level,
                if (bind) 'vocabulary_bindings': [
                  for (final id in wordIds) {'original_id': id, 'vocabulary_id': 'bound-$id'},
                ],
                'payload': {
                  'id': level, 'title': 'Base A1',
                  'words': [
                    word(wordIds[0], 'umbrella'),
                    word(duplicate ? wordIds[0] : wordIds[1], 'book'),
                  ],
                },
              }),
            },
          ];
        } else if (name == 'vocabulary') {
          expect(request.url.queryParameters['select'], 'id,review_status');
          expect(request.url.queryParameters['lesson_id'], 'eq.$lessonId');
          final status = review;
          if (holdNext) {
            holdNext = false;
            await held!.future;
          }
          result = [
            for (final id in wordIds) {'id': 'bound-$id', 'review_status': status},
          ];
        } else {
          throw StateError('Unexpected fixture request: $name');
        }
        return http.Response(jsonEncode(result), 200,
          request: request, headers: {'content-type': 'application/json; charset=utf-8'});
      }),
    );
  });
  tearDownAll(() => Supabase.instance.dispose());
  setUp(() async {
    bind = true;
    _distinctGlosses = false;
    available = true;
    duplicate = false;
    expandedUnknown = false;
    review = 'approved';
    holdNext = false;
    held = null;
    calls.clear();
    SharedPreferences.setMockInitialValues({});
    await SharedPreferences.getInstance();
    UserScope.instance.selectForTesting(owner);
    CloudLearningCatalog.instance.clearCache();
  });
  tearDown(() {
    if (held != null && !held!.isCompleted) held!.complete();
    UserScope.instance.selectForTesting(null);
  });

  Future<void> waitFor(WidgetTester tester, bool Function() condition) async {
    for (var i = 0; i < 150 && !condition(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 25));
    }
    expect(condition(), isTrue);
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 100; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 50));
      if (i >= 8 && find.byType(CircularProgressIndicator).evaluate().isEmpty &&
          !tester.binding.hasScheduledFrame) {
        break;
      }
    }
    await tester.pumpAndSettle(const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
  }

  EntryCheckState wrongVocabulary() {
    final form = EntryCheckForms.ten;
    return EntryCheckState(formId: form.id, status: EntryCheckStatus.completed,
      currentIndex: form.questions.length - 1,
      answers: {
        for (final q in form.questions)
          q.id: q.id == 'q1'
              ? q.choices.firstWhere((c) => c.id != q.correctChoiceId).id
              : q.correctChoiceId,
      });
  }

  Future<FirstLessonSuggestion?> proposal({bool matched = false}) async {
    if (!matched) return FirstLessonService().suggest(PracticePriority.vocabulary);
    final suggestion = await EntryCheckRecommender().suggest(
        wrongVocabulary(), priority: PracticePriority.vocabulary);
    expect(suggestion?.reason, contains('umbrella'));
    return suggestion?.lesson;
  }

  Future<GoRouter> home(WidgetTester tester, FirstLessonSuggestion lesson,
      {double width = 390}) async {
    await tester.runAsync(() async {
      final fonts = FontLoader('BeVietnamPro');
      for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        fonts.addFont(rootBundle.load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
      }
      await fonts.load();
    });
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final lease = UserScope.instance.capture();
    final router = GoRouter(initialLocation: '/', routes: [
      GoRoute(path: '/', builder: (_, __) => Scaffold(
        body: SingleChildScrollView(child: HomeFoundation(
          data: HomeSnapshot(ownerLease: lease, streak: 0, dueCount: 0,
            firstLesson: lesson,
            roadmap: const RoadmapDailyGoalSummary(
              studyTime: DailyStudyTime(goalMinutes: 10), completedLessons: 0,
              subtitle: '', nextLessonId: '', nextLessonTitle: '',
              nextLessonRoute: '/learning',
            )),
        )),
      )),
      for (final path in ['/ielts-topic', '/flashcard-review'])
        userRoutes.whereType<GoRoute>().singleWhere((r) => r.path == path),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: AppTheme.lightTheme, routerConfig: router));
    await settle(tester);
    return router;
  }

  Future<void> openRecommendation(WidgetTester tester) async {
    final button = find.text('Học bài này');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
  }

  for (final (width, matched) in [(320.0, false), (390.0, true)]) {
    testWidgets('Home canonical deck writes only actual first-round sample at $width',
        (tester) async {
      _distinctGlosses = true;
      final result = (await tester.runAsync(() => proposal(matched: matched)))!;
      await home(tester, result, width: width);
      await openRecommendation(tester);
      await waitFor(tester, () => find.byType(FlashcardReviewScreen).evaluate().isNotEmpty);
      await settle(tester);
      final deck = tester.widget<FlashcardReviewScreen>(
          find.byType(FlashcardReviewScreen));
      final binding = deck.reviewedVocabularyLaunch!.sourceBinding!;
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }
      await tap(find.text('Đổi chế độ'));
      await tap(find.text('Luyện từ'));
      await tap(find.text('Bắt đầu với Luyện từ'));
      await waitFor(tester, () => find.text('Câu 1/2').evaluate().isNotEmpty);
      for (var i = 0; i < 2; i++) {
        await tap(find.byKey(const ValueKey('cefr-option-0')));
        await tap(find.text('Kiểm tra'));
        await tap(find.text(i == 0 ? 'Tiếp tục' : 'Xem kết quả'));
      }
      final history = await tester.runAsync(() =>
          VocabularyPracticeScoreRepository().readHistory(VocabularyPracticeKind.cefr));
      final receipt = history!.single;
      expect(receipt.total, 2);
      expect(receipt.sourceBinding!.sameSource(binding), isTrue);
      expect(receipt.questionWordIds!.toSet(), wordIds.toSet());
      expect(tester.takeException(), isNull);
    });


    testWidgets('current CEFR suggestion opens exact practice at $width', (tester) async {
      final result = (await tester.runAsync(() => proposal(matched: matched)))!;
      expect(result.id, level);
      expect(result.extra, isA<VocabularyTopicSummary>());
      final summary = result.extra as VocabularyTopicSummary;
      expect(summary.lessonId, 'combined-cefr-$level');
      expect(await FlashcardProgressService().getDeckProgress(level), isNull);
      final before = calls.where((n) => n == 'vocabulary').length;
      await home(tester, result, width: width);
      await openRecommendation(tester);
      await waitFor(tester, () => find.byType(FlashcardReviewScreen).evaluate().isNotEmpty);
      await settle(tester);
      final practice = tester.widget<FlashcardReviewScreen>(find.byType(FlashcardReviewScreen));
      expect(practice.level, level);
      expect(practice.cefrPractice, isTrue);
      expect(practice.customWords!.map((w) => w.id), wordIds);
      final proof = practice.reviewedVocabularyLaunch!.sourceBinding!;
      expect(proof.isCefr, isTrue);
      expect(proof.deckId, level);
      expect(proof.wordIds, wordIds);
      expect(proof.matchesWords(practice.customWords!), isTrue);
      expect(proof.sourceFingerprint, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(calls.where((n) => n == 'vocabulary'), hasLength(before + 1));
      final progress = (await FlashcardProgressService().getDeckProgress(level))!;
      expect(progress.contentWordIds, wordIds);
      expect(progress.lastViewedWordId, wordIds.first);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('grant changed after proposal cannot reuse warmed unbound topic or save progress',
      (tester) async {
    // Base ready but unbound originally. A later binding creates a pending
    // review without changing the release description or external word IDs.
    bind = false;
    final result = (await tester.runAsync(proposal))!;
    final summary = result.extra as VocabularyTopicSummary;
    await tester.runAsync(() async {
      final old = await CloudLearningCatalog.instance.vocabularyTopic(summary);
      expect(isVocabularyTopicPreview(old), isFalse);
    });
    await home(tester, result);
    bind = true;
    review = 'pending';
    await openRecommendation(tester);
    await waitFor(tester, () => find.byType(IeltsTopicScreen).evaluate().isNotEmpty);
    await settle(tester);
    expect(find.byType(FlashcardReviewScreen), findsNothing);
    expect(find.text('Bắt đầu học'), findsNothing);
    expect(calls.where((n) => n == 'vocabulary'), hasLength(1));
    expect(await FlashcardProgressService().getDeckProgress(level), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('revoked bound topic after proposal cannot write new checkpoint',
      (tester) async {
    final result = (await tester.runAsync(proposal))!;
    final before = calls.where((n) => n == 'vocabulary').length;
    await home(tester, result);
    review = 'rejected';
    await openRecommendation(tester);
    await waitFor(tester, () => find.byType(IeltsTopicScreen).evaluate().isNotEmpty);
    await settle(tester);
    expect(find.byType(FlashcardReviewScreen), findsNothing);
    expect(find.text('Bắt đầu học'), findsNothing);
    expect(calls.where((n) => n == 'vocabulary'), hasLength(before + 1));
    expect(await FlashcardProgressService().getDeckProgress(level), isNull);
  });

  testWidgets('old owner during current detail check cannot create checkpoint for another account',
      (tester) async {
    final result = (await tester.runAsync(proposal))!;
    final before = calls.where((n) => n == 'vocabulary').length;
    await home(tester, result);
    held = Completer<void>();
    holdNext = true;
    await openRecommendation(tester);
    await waitFor(tester, () => calls.where((n) => n == 'vocabulary').length == before + 1);
    UserScope.instance.selectForTesting('another-learner');
    held!.complete();
    await settle(tester);
    expect(find.byType(FlashcardReviewScreen), findsNothing);
    expect(await FlashcardProgressService().getDeckProgress(level), isNull);
    UserScope.instance.selectForTesting(owner);
    expect(await FlashcardProgressService().getDeckProgress(level), isNull);
  });

  testWidgets('detail timeout never writes a late approved checkpoint', (tester) async {
    final result = (await tester.runAsync(proposal))!;
    final before = calls.where((n) => n == 'vocabulary').length;
    await home(tester, result);
    held = Completer<void>();
    holdNext = true;
    await openRecommendation(tester);
    await waitFor(tester, () => calls.where((n) => n == 'vocabulary').length == before + 1);
    await tester.pump(const Duration(seconds: 31));
    held!.complete();
    await settle(tester);
    expect(find.byType(FlashcardReviewScreen), findsNothing);
    expect(find.textContaining('Chưa mở được chủ đề'), findsOneWidget);
    expect(await FlashcardProgressService().getDeckProgress(level), isNull);
  });

  test('malformed combined summary is rejected before any detail hydration', () async {
    var details = 0;
    final resolver = CefrStarterResolver(
      readPage: () async => VocabularyCatalogPage(
          items: const [VocabularyTopicSummary(
            collection: VocabularyCollection.cefr, courseId: 'combined-cefr',
            lessonId: 'wrong-id', title: 'CEFR A1', orderIndex: 0,
            releaseDescription: 'fixture', cefrLevel: 'A1')],
          totalTopics: 1, nextOffset: null, releaseDescription: 'fixture'),
      readTopic: (_) async { details++; return {}; },
    );
    expect(await resolver.resolve(), isNull);
    expect(details, 0);
  });

  test('unknown expanded inventory cannot be mistaken for verified empty inventory', () async {
    expandedUnknown = true;
    expect(await proposal(), isNull);
    expect(calls.where((n) => n == 'vocabulary'), isEmpty);
    expect(await FlashcardProgressService().getDeckProgress(level), isNull);
  });

  test('missing or malformed catalog cannot provide fallback raw words', () async {
    available = false;
    expect(await proposal(), isNull);
    available = true;
    duplicate = true;
    expect(await proposal(), isNull);
    expect(await FlashcardProgressService().getDeckProgress(level), isNull);
  });

  testWidgets('terminal starter deadline never begins a later detail request', (tester) async {
    final late = Completer<VocabularyCatalogPage>();
    var details = 0;
    final resolver = CefrStarterResolver(
      readPage: () => late.future,
      readTopic: (_) async { details++; return {}; },
    );
    var completed = false;
    FirstLessonSuggestion? suggestion;
    unawaited(resolver.resolve().then((result) {
      suggestion = result;
      completed = true;
    }));
    await tester.pump(const Duration(seconds: 7));
    expect(completed, isTrue);
    expect(suggestion, isNull);
    late.complete(VocabularyCatalogPage(items: [], totalTopics: 0,
      nextOffset: null, releaseDescription: 'fixture'));
    await tester.pump();
    expect(details, 0);
  });
}
