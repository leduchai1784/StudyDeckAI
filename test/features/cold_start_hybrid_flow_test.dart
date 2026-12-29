import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_rule_suggestion.dart';
import 'package:studydeck_ai/features/ai_tutor/widgets/ai_rule_suggestion_panel.dart';
import 'package:studydeck_ai/features/home/screens/home_screen.dart';
import 'package:studydeck_ai/features/learning/vocabulary_topic_launch.dart';
import 'package:studydeck_ai/features/skills/speaking/models/speaking_model.dart';
import 'package:studydeck_ai/models/vocabulary_catalog.dart';
import 'package:studydeck_ai/services/entry_check_recommendation.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/services/hybrid_next_action_recommendation.dart';
import 'package:studydeck_ai/services/hybrid_review_ranker.dart';
import 'package:studydeck_ai/services/ielts_starter_resolver.dart';
import 'package:studydeck_ai/services/practice_review_deadline.dart';
import 'package:studydeck_ai/services/reference_practice_timebox_service.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late UserScope scope;
  late HybridNextActionRecommendation service;
  late CefrStarterResolver cefrResolver;
  late IeltsStarterResolver ieltsResolver;
  late String ieltsMeaning;
  late bool cefrReady, ieltsReady, priorityClear;
  late int cefrReads, ieltsReads;
  const release = 'combined-cefr-fixture';
  const child = VocabularyTopicSummary(collection: VocabularyCollection.cefr,
      courseId: 'base-cefr', lessonId: 'source-a1', title: 'A1 fixture',
      orderIndex: 0, releaseDescription: 'ready-source', cefrLevel: 'A1');
  const cefr = VocabularyTopicSummary(collection: VocabularyCollection.cefr,
      courseId: 'combined-cefr', lessonId: 'combined-cefr-A1',
      title: 'CEFR A1 fixture', orderIndex: 0, releaseDescription: release,
      cefrLevel: 'A1', sources: [child]);
  final ieltsRelease = jsonEncode({
    'format': 'studydeck.catalog.release.v1', 'state': 'ready',
    'lesson_count': 1,
  });
  final ielts = VocabularyTopicSummary(collection: VocabularyCollection.ieltsLegacy,
      courseId: 'legacy', lessonId: 'lesson-topic', title: 'IELTS topic fixture',
      orderIndex: 0, releaseDescription: ieltsRelease);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    scope = UserScope.instance..selectForTesting('cold-start-owner');
    ieltsMeaning = 'Nghĩa fixture';
    cefrReady = ieltsReady = priorityClear = true;
    cefrReads = ieltsReads = 0;
    cefrResolver = CefrStarterResolver(scope: scope, readPage: () async {
      cefrReads++;
      return VocabularyCatalogPage(items: cefrReady ? [cefr] : const [],
          totalTopics: cefrReady ? 1 : 0, nextOffset: null,
          releaseDescription: release);
    }, readTopic: (_) async => {
      'id': 'A1', 'title': cefr.title, 'catalog_preview': false,
      'review_status': 'approved',
      'words': [{'id': 7001, 'title': 'Fixture word', 'viword': 'nghĩa',
        'description': 'definition', 'part_of_speech': 'noun',
        'transcription': '/test/', 'example': 'example', 'level': 'A1'}],
    });
    ieltsResolver = IeltsStarterResolver(scope: scope,
        readPage: (_) async {
          ieltsReads++;
          return VocabularyCatalogPage(items: [ielts], totalTopics: 1,
              nextOffset: null, releaseDescription: ieltsRelease);
        }, readTopic: (_) async => {
          'id': 'IELTS_TOPIC_0', 'title': ielts.title,
          'catalog_collection': ielts.collection.name,
          'catalog_course_id': ielts.courseId,
          'catalog_lesson_id': ielts.lessonId,
          'catalog_preview': !ieltsReady,
          'words': [{'id': 101, 'title': 'Fixture word', 'viword': ieltsMeaning}],
        });
    // Only these already valid canonical vocabulary sources are available;
    // no invented Speaking/Writing data or historical progress.
    final source = ReferencePracticeTimeboxService.fixture(scope.capture(),
        routeSpeaking: () async => [], freshSpeaking: () async => [],
        routeWriting: () async => [], freshWriting: () async => []);
    service = HybridNextActionRecommendation(scope.capture(), source: source,
        cefr: cefrResolver, ielts: ieltsResolver,
        validateContext: () async => priorityClear);
  });
  tearDown(() => scope.selectForTesting(null));

  Future<EntryCheckRecommendation?> rank(String? goal, Set<String> skills) =>
      service.suggest(HybridReviewPreferences(goal: goal, skills: skills),
          PracticeReviewDeadline(const Duration(seconds: 12)));

  test('two playable canonical starters rank by goal with no history', () async {
    final chooseIelts = (await rank('Luyện thi IELTS', {'cefr', 'ielts'}))!;
    expect(chooseIelts.lesson.id, 'IELTS_TOPIC_0');
    expect(chooseIelts.reason, contains('Hybrid theo mục tiêu và ưu tiên (khởi đầu)'));
    expect(chooseIelts.reason, contains('Phù hợp mục tiêu'));
    expect(chooseIelts.reason, contains('chưa xác định'));
    expect(chooseIelts.reason, isNot(contains('0%')));
    expect(await chooseIelts.revalidateHybrid!(), isTrue);
    ieltsMeaning = 'Changed same-ID source meaning';
    expect(await chooseIelts.revalidateHybrid!(), isFalse);
    final fresh = (await rank('Luyện thi IELTS', {'cefr', 'ielts'}))!;
    expect(fresh.lesson.id, chooseIelts.lesson.id);
    expect(await fresh.revalidateHybrid!(), isTrue);
    final foundation = (await rank('Xây nền tảng', {'cefr', 'ielts'}))!;
    expect(foundation.lesson.id, 'A1');
    expect(foundation.reason, contains('khởi đầu'));
    priorityClear = false;
    expect(await foundation.revalidateHybrid!(), isFalse);
  });

  test('all skills with mapped goal uses goal only; no signal stays rule fallback',
      () async {
    final goalOnly = (await rank('Luyện thi IELTS', {}))!;
    expect(goalOnly.lesson.id, 'IELTS_TOPIC_0');
    expect(goalOnly.reason, startsWith('Hybrid theo mục tiêu (khởi đầu)'));
    expect(goalOnly.reason, isNot(contains('Theo ưu tiên')));
    expect((await rank('Xây nền tảng', {}))?.lesson.id, 'A1');
    final reads = cefrReads + ieltsReads;
    expect(await rank('Phát triển sự nghiệp', {}), isNull);
    expect(await rank(null, {}), isNull);
    expect(cefrReads + ieltsReads, reads);
  });

  test('explicit skill remains hard, preview denied, one rule not Hybrid',
      () async {
    final beforeIelts = ieltsReads;
    final first = (await rank('Luyện thi IELTS', {'cefr'}))!;
    expect(first.lesson.id, 'A1');
    expect(first.reason, startsWith('Bài luyện'));
    expect(first.reason, isNot(contains('Hybrid')));
    expect(ieltsReads, beforeIelts);
    cefrReady = false;
    expect(await rank('Luyện thi IELTS', {'cefr'}), isNull);
    cefrReady = true;
    ieltsReady = false;
    final remaining = (await rank('Luyện thi IELTS', {'cefr', 'ielts'}))!;
    expect(remaining.lesson.id, 'A1');
    expect(remaining.reason, isNot(contains('Hybrid')));
    scope.selectForTesting('other-owner');
    scope.selectForTesting('cold-start-owner');
    expect(await remaining.revalidateHybrid!(), isFalse);
  });

  testWidgets('slow selected source cannot erase already verified starter siblings',
      (tester) async {
    final held = Completer<List<SpeakingTopic>>();
    addTearDown(() {
      if (!held.isCompleted) held.complete([]);
    });
    final slow = HybridNextActionRecommendation(scope.capture(),
        cefr: cefrResolver, ielts: ieltsResolver,
        source: ReferencePracticeTimeboxService.fixture(scope.capture(),
          routeSpeaking: () => held.future, freshSpeaking: () async => [],
          routeWriting: () async => [], freshWriting: () async => []),
        validateContext: () async => true);
    EntryCheckRecommendation? result;
    var done = false;
    unawaited(slow.suggest(HybridReviewPreferences(goal: 'Luyện thi IELTS',
        skills: {'cefr', 'ielts', 'speaking'}),
        PracticeReviewDeadline(const Duration(seconds: 12))).then((value) {
      result = value;
      done = true;
    }));
    await tester.pump();
    expect(done, isFalse);
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    expect(done, isTrue);
    expect(result?.lesson.id, 'IELTS_TOPIC_0');
    expect(result?.reason, contains('khởi đầu'));
  });

  Future<void> tap(WidgetTester tester, String label) async {
    final target = find.text(label);
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('actual cold start panel rejects same-ID drift then retry at $width',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      var opens = 0;
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => Scaffold(
            body: SingleChildScrollView(child: AiRuleSuggestionPanel(
              onCatalog: () {}, onHome: () {},
              loader: (_) async => AiRuleSuggestion(
                  recommendation: await rank('Luyện thi IELTS', {'cefr', 'ielts'})),
            )))),
        GoRoute(path: '/ielts-topic', builder: (_, state) {
          opens++;
          final launch = state.extra as VocabularyTopicLaunch;
          expect(launch.lease.isCurrent, isTrue);
          expect(launch.collection, VocabularyCollection.ieltsLegacy);
          return const Scaffold(body: Text('Current vocabulary destination'));
        }),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
          theme: width == 320 ? AppTheme.lightTheme : AppTheme.darkTheme,
          routerConfig: router));
      await tester.pumpAndSettle();
      await tap(tester, 'Tìm bài gợi ý');
      expect(find.textContaining('khởi đầu'), findsOneWidget);
      ieltsMeaning = 'Updated same-ID fixture';
      await tap(tester, 'Mở bài gợi ý');
      expect(opens, 0);
      expect(find.textContaining('Gợi ý đã thay đổi'), findsOneWidget);
      await tap(tester, 'Kiểm tra gợi ý lại');
      await tap(tester, 'Mở bài gợi ý');
      expect(opens, 1);
      expect(find.text('Current vocabulary destination'), findsOneWidget);
    });

    testWidgets('real current cold start Home primary refuses drift at $width',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      final shown = (await tester.runAsync(() =>
          rank('Luyện thi IELTS', {'cefr', 'ielts'})))!;
      final owner = scope.capture();
      var opens = 0, returns = 0;
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => Scaffold(
          body: SingleChildScrollView(child: HomeFoundation(
            onActivityReturned: () async { returns++; },
            data: HomeSnapshot(
              streak: 0, dueCount: 0, ownerLease: owner,
              firstLesson: shown.lesson, primaryRecommendation: shown,
              entryCheckReason: shown.reason,
              roadmap: const RoadmapDailyGoalSummary(
                studyTime: DailyStudyTime(), completedLessons: 0, subtitle: '',
                nextLessonId: '', nextLessonTitle: '', nextLessonRoute: '/learning',
              ),
            ),
          )),
        )),
        GoRoute(path: '/ielts-topic', builder: (_, __) {
          opens++;
          return const Scaffold(body: Text('Vocabulary destination'));
        }),
        GoRoute(path: '/learning', builder: (_, __) => const Text('Catalog')),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
          theme: width == 320 ? AppTheme.lightTheme : AppTheme.darkTheme,
          routerConfig: router));
      await tester.pumpAndSettle();
      ieltsMeaning = 'Updated current source fixture';
      await tap(tester, 'Học bài này');
      expect(opens, 0);
      expect(returns, 1);
      expect(find.textContaining('Gợi ý đã thay đổi'), findsOneWidget);
    });
  }
}
