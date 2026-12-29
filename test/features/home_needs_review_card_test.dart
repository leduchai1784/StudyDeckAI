import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/grammar/models/grammar_lesson_model.dart';
import 'package:studydeck_ai/features/home/widgets/home_needs_review_card.dart';
import 'package:studydeck_ai/services/entry_check_recommendation.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/services/grammar_nouns_assessment_service.dart';
import 'package:studydeck_ai/services/grammar_review_recommendation.dart';
import 'package:studydeck_ai/services/grammar_score_repository.dart';
import 'package:studydeck_ai/services/vocabulary_review_recommendation.dart';

/// Same production optional review resolver and release-shape contract,
/// synthetic catalog/history only: no learned scores, network or provider.
Future<EntryCheckRecommendation> _fixture(UserScope scope) async {
  final now = DateTime.utc(2026, 12, 24);
  const lessonId = GrammarNounsAssessmentService.lessonId;
  final row = <String, dynamic>{
    'id': lessonId,
    'slug': lessonId,
    'title': 'Grammar fixture',
    'review_status': 'pending',
    'subtopics': [
      for (final (index, section)
          in GrammarNounsAssessmentService.sectionCounts.entries.indexed)
        {
          'id': section.key,
          'title': 'Phần ngữ pháp ${index + 1}',
          'questions': [
            for (var q = 0; q < section.value; q++)
              {
                'id': '${section.key}-q$q',
                'questionText': 'Fixture prompt $q',
                'options': ['A', 'B'],
              },
          ],
        },
    ],
  };
  final model = GrammarLessonModel.fromJson(row);
  final section = model.subtopics.first;
  const attempt = '00000000-0000-4000-8000-000000000001';
  final score = GrammarPracticeScore.fromOutcome(
    attemptId: attempt,
    expectedTotal: section.questions.length,
    receivedAt: now.subtract(const Duration(days: 1)),
    lessonId: lessonId,
    subtopicId: section.id,
    contentFingerprint: grammarSectionFingerprint(section),
    outcome: {
      'result_id': attempt,
      'score': 31,
      'total_questions': section.questions.length,
      'band_score': null,
      'score_origin': 'server_exact_v1',
    },
  );
  final result = await VocabularyReviewRecommendation(
    decks: {}, scope: scope, now: () => now, readHistory: (_) async => [],
  ).suggest({}, grammar: GrammarReviewRecommendation(
    scope: scope,
    cloudEnabled: true,
    readHistory: () async => [score],
    readCatalog: () async => [row],
    readModels: () async => [model],
    checkSection: (_, __) async {},
  ));
  return result!;
}

void main() {
  late UserScope scope;
  setUp(() {
    // The optional exact local original history is now read alongside this
    // synthetic server-exact fixture. Keep storage empty and real async I/O
    // outside the WidgetTest fake clock, without bypassing the resolver.
    SharedPreferences.setMockInitialValues({});
    scope = UserScope.forTesting()..selectForTesting('review-owner');
  });
  tearDown(() => scope.dispose());

  Future<GoRouter> open(WidgetTester tester, HomeNeedsReviewCard card, {
    double width = 320,
    void Function(Object?)? onGrammar,
  }) async {
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16), child: card),
      )),
      GoRoute(path: '/grammar/lesson', builder: (_, state) {
        onGrammar?.call(state.extra);
        return const Scaffold(body: Text('Grammar review destination'));
      }),
      GoRoute(path: '/learning',
        builder: (_, __) => const Scaffold(body: Text('Generic catalog'))),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      routerConfig: router,
      theme: AppTheme.lightTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: const TextScaler.linear(1.5)),
        child: child!,
      ),
    ));
    await tester.pumpAndSettle();
    return router;
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('ranked review revalidates before navigating at $width',
        (tester) async {
      final result = (await tester.runAsync(() => _fixture(scope)))!;
      var calls = 0, returned = 0, routeCalls = 0;
      final recommendation = EntryCheckRecommendation(result.lesson,
        'Hybrid theo dữ liệu học hiện có. ${result.reason}',
        revalidateHybrid: () async { calls++; return false; });
      final router = await open(tester, HomeNeedsReviewCard(
        state: HomeReviewState.available,
        recommendation: recommendation, ownerLease: scope.capture(),
        onReturned: () async { returned++; },
      ), width: width, onGrammar: (_) { routeCalls++; });
      expect(find.textContaining('Hybrid theo dữ liệu học hiện có'), findsOneWidget);
      await tester.tap(find.text('Bài cần ôn lại'));
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(returned, 1);
      expect(routeCalls, 0);
      expect(router.canPop(), isFalse);
      expect(find.textContaining('Gợi ý đã thay đổi'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows genuine aggregate and opens exact route once at $width',
        (tester) async {
      final recommendation = (await tester.runAsync(() => _fixture(scope)))!;
      var guarded = 0;
      Object? args;
      var returned = 0;
      final lease = scope.capture();
      final router = await open(tester, HomeNeedsReviewCard(
        state: HomeReviewState.available,
        recommendation: recommendation,
        ownerLease: lease,
        onOpen: (launch) async { guarded++; await launch(); },
        onReturned: () async { returned++; },
      ), width: width, onGrammar: (extra) { args = extra; });
      expect(find.text('Bài cần ôn lại'), findsOneWidget);
      expect(find.textContaining('31/49'), findsOneWidget);
      expect(find.textContaining('Lỗi hay nhầm'), findsNothing);
      await tester.tap(find.text('Bài cần ôn lại'));
      await tester.tap(find.text('Bài cần ôn lại'));
      await tester.pumpAndSettle();
      expect(guarded, 1);
      expect(args, {'lessonId': GrammarNounsAssessmentService.lessonId,
        'initialSubtopicIndex': 0, 'launchLease': lease});
      expect((recommendation.lesson.extra as Map).length, 2);
      expect((args as Map)['launchLease'], same(lease));
      expect(find.text('Grammar review destination'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      expect(returned, 1);
      expect(find.text('Bài cần ôn lại'), findsOneWidget);
      expect(router.canPop(), isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('same primary recommendation is shown without a second CTA',
      (tester) async {
    final recommendation = (await tester.runAsync(() => _fixture(scope)))!;
    var opened = 0;
    await open(tester, HomeNeedsReviewCard(
      state: HomeReviewState.available,
      ownerLease: scope.capture(),
      recommendation: recommendation,
      primaryLesson: recommendation.lesson,
      onOpen: (_) async { opened++; },
    ));
    expect(find.textContaining('31/49'), findsOneWidget);
    expect(find.textContaining('Bài này đã được gợi ý ở trên'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
    await tester.tap(find.text('Bài cần ôn lại'));
    await tester.pumpAndSettle();
    expect(opened, 0);
  });

  for (final (state, label) in [
    (HomeReviewState.loading, 'Đang kiểm tra lịch sử luyện tập…'),
    (HomeReviewState.deferred,
      'Ưu tiên học tiếp hoặc ôn thẻ đến hạn trước.'),
    (HomeReviewState.unavailable,
      'Chưa kiểm tra được bài cần ôn. Không có dữ liệu lỗi cụ thể.'),
    (HomeReviewState.noEvidence,
      'Chưa có bài cần ôn từ lịch sử đã kiểm tra.'),
  ]) {
    testWidgets('state $state is truthful and non-navigable', (tester) async {
      var opened = 0;
      await open(tester, HomeNeedsReviewCard(
        state: state,
        ownerLease: scope.capture(),
        onOpen: (_) async { opened++; },
      ));
      expect(find.text(label), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
      await tester.tap(find.text('Bài cần ôn lại'));
      await tester.pumpAndSettle();
      expect(opened, 0);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('account switch removes private recommendation and disables tap',
      (tester) async {
    final recommendation = (await tester.runAsync(() => _fixture(scope)))!;
    var opened = 0;
    await open(tester, HomeNeedsReviewCard(
      state: HomeReviewState.available,
      ownerLease: scope.capture(),
      recommendation: recommendation,
      onOpen: (_) async { opened++; },
    ));
    expect(find.textContaining('31/49'), findsOneWidget);
    scope.selectForTesting('another-account');
    await tester.pumpAndSettle();
    expect(find.textContaining('31/49'), findsNothing);
    expect(find.text('Chưa kiểm tra được lịch sử ôn tập.'), findsOneWidget);
    await tester.tap(find.text('Bài cần ôn lại'));
    await tester.pumpAndSettle();
    expect(opened, 0);
  });

  testWidgets('generic or unsupported candidate never becomes a review CTA',
      (tester) async {
    const generic = EntryCheckRecommendation(
      FirstLessonSuggestion(id: 'catalog', title: 'Not review evidence',
        route: '/learning'),
      'Generic starting point',
    );
    var opened = 0;
    await open(tester, HomeNeedsReviewCard(
      state: HomeReviewState.available,
      ownerLease: scope.capture(),
      recommendation: generic,
      onOpen: (_) async { opened++; },
    ));
    expect(find.textContaining('Generic starting point'), findsNothing);
    await tester.tap(find.text('Bài cần ôn lại'));
    await tester.pumpAndSettle();
    expect(opened, 0);
  });
}
