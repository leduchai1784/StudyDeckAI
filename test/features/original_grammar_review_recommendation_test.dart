import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/grammar/data/grammar_original_practice.dart';
import 'package:studydeck_ai/features/grammar/screens/grammar_original_practice_screen.dart';
import 'package:studydeck_ai/features/home/widgets/home_needs_review_card.dart';
import 'package:studydeck_ai/services/grammar_original_receipts.dart';
import 'package:studydeck_ai/services/grammar_review_recommendation.dart';
import 'package:studydeck_ai/services/original_grammar_review_recommendation.dart';
import 'package:studydeck_ai/services/practice_review_deadline.dart';
import 'package:studydeck_ai/services/vocabulary_review_recommendation.dart';

void main() {
  final now = DateTime.utc(2026, 12, 28);
  const lesson = 'grm_01_word_forms';
  const section = 'grm-word-forms_sub_1';
  const another = 'grm-word-forms_sub_2';
  late UserScope scope;
  late GrammarOriginalReceipts repository;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    scope = UserScope.forTesting()..selectForTesting('grammar-a');
    repository = GrammarOriginalReceipts(scope: scope);
  });
  tearDown(() => scope.dispose());

  GrammarOriginalReceipt receipt(Map<int,int> answers, DateTime at,
          {String sid = section}) =>
      GrammarOriginalReceipt.fromAnswers(
        attemptId: GrammarOriginalReceipt.newAttemptId(),
        receivedAt: at, lessonId: lesson, sectionId: sid, answers: answers,
      );
  Future<void> missed() => repository.record(receipt({0: 1},
      now.subtract(const Duration(minutes: 4))));
  OriginalGrammarReviewRecommendation local() =>
      OriginalGrammarReviewRecommendation(scope: scope, now: () => now);
  PracticeReviewDeadline deadline() => PracticeReviewDeadline(const Duration(seconds: 3));

  test('actual wrong in original two-question section selects exact review', () async {
    await missed();
    final service = local();
    final candidate = (await service.readCandidate(deadline(), now))!;
    expect((candidate.correct, candidate.wrong, candidate.blank), (0, 1, 1));
    final recommendation = (await service.resolve(candidate, deadline()))!;
    expect(recommendation.lesson.id, section);
    expect(recommendation.lesson.route, '/grammar/studydeck-practice');
    expect(recommendation.reason, contains('đã trả lời 1/2 và sai 1'));
    expect(recommendation.reason, isNot(contains('Band')));
    expect(recommendation.reason, isNot(contains('phút')));
    final launch = recommendation.lesson.extra as OriginalGrammarReviewLaunch;
    expect(launch.lessonId, lesson);
    expect(launch.sectionId, section);
    expect(launch.title, GrammarOriginalPractice.labelFor(lesson, section));
    expect(await launch.revalidate(), isTrue);
    await repository.record(receipt({}, now));
    expect(await service.readCandidate(deadline(), now), isNull);
    expect(await launch.revalidate(), isFalse);
  });

  test('newest receipt per section, not older weakness or a cross-section ratio', () async {
    await missed();
    final otherQuestion = GrammarOriginalPractice.questionsFor(lesson, another).first;
    await repository.record(receipt(
      {0: (otherQuestion.correctIndex + 1) % otherQuestion.options.length},
      now.subtract(const Duration(minutes: 8)), sid: another,
    ));
    await repository.record(receipt({0: 0}, now));
    final candidate = await local().readCandidate(deadline(), now);
    expect(candidate?.sectionId, another);
    // A future latest receipt suppresses old wrong evidence for the same unit.
    await repository.record(receipt({}, now.add(const Duration(minutes: 1)), sid: another));
    expect(await local().readCandidate(deadline(), now), isNull);
  });

  test('actual selected Grammar optional policy considers local but not other skills', () async {
    await missed();
    final server = GrammarReviewRecommendation(
      scope: scope, readHistory: () async => [],
    );
    final reviews = VocabularyReviewRecommendation(
      scope: scope, decks: {}, now: () => now, readHistory: (_) async => [],
    );
    expect(await reviews.suggest({}), isNull);
    final candidate = (await reviews.suggest({}, grammar: server))!;
    expect(candidate.lesson.extra, isA<OriginalGrammarReviewLaunch>());
    scope.selectForTesting('grammar-b');
    expect(await (candidate.lesson.extra as OriginalGrammarReviewLaunch).revalidate(), isFalse);
    expect(await local().readCandidate(deadline(), now), isNull);
  });

  testWidgets('Home recognizes original Grammar review and suppresses duplicate', (tester) async {
    await missed();
    final service = local();
    final recommendation = (await service.resolve(
      (await service.readCandidate(deadline(), now))!, deadline(),
    ))!;
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: HomeNeedsReviewCard(
        state: HomeReviewState.available, ownerLease: scope.capture(),
        recommendation: recommendation, primaryLesson: recommendation.lesson,
      ),
    )));
    await tester.pumpAndSettle();
    expect(find.textContaining('Bài này đã được gợi ý ở trên.'), findsOneWidget);
  });

  for (final width in [320.0,390.0]) {
    for (final dark in [false,true]) {
      for (final changed in ['none','newer','owner']) {
        testWidgets('original Grammar actual review route $width dark=$dark changed=$changed',
            (tester) async {
          await missed();
          final service = local();
          final recommendation = (await service.resolve(
            (await service.readCandidate(deadline(), now))!, deadline(),
          ))!;
          final route = userRoutes.whereType<GoRoute>().singleWhere(
            (route) => route.path == recommendation.lesson.route,
          );
          final router = GoRouter(routes: [
            GoRoute(path: '/', builder: (_, __) => const Scaffold(body: Text('Home fixture'))),
            route,
          ]);
          addTearDown(router.dispose);
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
          addTearDown(tester.view.reset);
          await tester.pumpWidget(MaterialApp.router(
            routerConfig: router,
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            builder: (_, child) => MediaQuery(
              data: MediaQueryData.fromView(tester.view).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
          ));
          await tester.pumpAndSettle();
          if (changed == 'newer') await repository.record(receipt({0: 0}, now));
          router.push<void>(recommendation.lesson.route, extra: recommendation.lesson.extra);
          if (changed == 'owner') scope.selectForTesting('grammar-b');
          await tester.pumpAndSettle();
          if (changed == 'none') {
            expect(find.byType(GrammarOriginalPracticeScreen), findsOneWidget);
            expect(find.text('Bài luyện riêng StudyDeck • Không phải đề gốc'), findsOneWidget);
            expect(find.text('Câu 1/2 • Đã chọn 0/2'), findsOneWidget);
          } else if (changed == 'newer') {
            expect(find.text('Gợi ý không còn khả dụng.'), findsOneWidget);
            expect(find.byType(GrammarOriginalPracticeScreen), findsNothing);
          } else {
            expect(find.text('Tài khoản đã thay đổi.'), findsOneWidget);
            expect(find.byType(GrammarOriginalPracticeScreen), findsNothing);
          }
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
