import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/home/widgets/home_needs_review_card.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/reading/screens/reading_original_practice_screen.dart';
import 'package:studydeck_ai/services/original_reading_review_recommendation.dart';
import 'package:studydeck_ai/services/practice_review_deadline.dart';
import 'package:studydeck_ai/services/reading_original_receipts.dart';
import 'package:studydeck_ai/services/reading_review_recommendation.dart';
import 'package:studydeck_ai/services/vocabulary_review_recommendation.dart';

void main() {
  final now = DateTime.utc(2026, 12, 28, 0);
  late UserScope scope;
  late ReadingOriginalReceipts repository;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    scope = UserScope.forTesting()..selectForTesting('reading-a');
    repository = ReadingOriginalReceipts(scope: scope);
  });
  tearDown(() => scope.dispose());

  ReadingOriginalReceipt receipt(Map<int,int> answers, DateTime time) =>
      ReadingOriginalReceipt.fromAnswers(
        attemptId: ReadingOriginalReceipt.newAttemptId(),
        receivedAt: time, answers: answers,
      );
  Future<void> missed() => repository.record(receipt({0: 0, 1: 0, 2: 0},
      now.subtract(const Duration(minutes: 4))));
  OriginalReadingReviewRecommendation local() =>
      OriginalReadingReviewRecommendation(scope: scope, now: () => now);
  PracticeReviewDeadline deadline() => PracticeReviewDeadline(const Duration(seconds: 3));

  test('actual incorrect answers suggest exact original practice, not blank-only',
      () async {
    await missed();
    final service = local();
    final candidate = await service.readCandidate(deadline(), now);
    expect((candidate!.correct, candidate.wrong, candidate.blank), (1, 2, 37));
    final result = await service.resolve(candidate, deadline());
    expect(result?.lesson.id, ReadingOriginalReceipt.testId);
    expect(result?.lesson.route, '/reading/studydeck-practice');
    expect(result?.reason, contains('đúng 1/40'));
    expect(result?.reason, contains('đã trả lời 3/40 và sai 2'));
    expect(result?.reason, isNot(contains('Band')));
    expect(result?.reason, isNot(contains('phút')));
    final launch = result!.lesson.extra as OriginalReadingReviewLaunch;
    expect(await launch.revalidate(), isTrue);
    // Newest blank-only result suppresses older convenient evidence.
    await repository.record(receipt({}, now));
    expect(await service.readCandidate(deadline(), now), isNull);
    expect(await launch.revalidate(), isFalse);
  });

  test('future, old, tied, and single-incorrect results abstain', () async {
    final old = receipt({0: 0, 1: 0}, now.subtract(const Duration(days: 15)));
    final future = receipt({0: 0, 1: 0}, now.add(const Duration(minutes: 1)));
    final single = receipt({0: 0}, now);
    final tied = [
      receipt({0: 0, 1: 0}, now),
      receipt({0: 2, 1: 1}, now),
    ];
    for (final rows in [
      [old], [future], [single], tied, [old, future],
    ]) {
      final service = OriginalReadingReviewRecommendation(
        scope: scope, now: () => now, readHistory: () async => rows,
      );
      expect(await service.readCandidate(deadline(), now), isNull);
    }
  });

  test('reading-only optional shared policy admits original receipt without Cloud',
      () async {
    await missed();
    final reading = ReadingReviewRecommendation(
      scope: scope, now: () => now, readHistory: () async => [],
    );
    final reviews = VocabularyReviewRecommendation(
      scope: scope, decks: {}, now: () => now,
      readHistory: (_) async => [],
    );
    // Other chosen skills may not disclose or use a Reading score.
    expect(await reviews.suggest({}), isNull);
    final suggestion = await reviews.suggest({}, reading: reading);
    expect(suggestion?.lesson.id, ReadingOriginalReceipt.testId);
    expect(suggestion?.lesson.extra, isA<OriginalReadingReviewLaunch>());
    final launch = suggestion!.lesson.extra as OriginalReadingReviewLaunch;
    scope.selectForTesting('reading-b');
    expect(await launch.revalidate(), isFalse);
    expect(await local().readCandidate(deadline(), now), isNull);
  });

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      for (final changed in ['none','newer','owner']) {
    testWidgets('original 40-question review route validates exact latest receipt: $changed $width dark=$dark',
        (tester) async {
      await missed();
      final service = local();
      final candidate = (await service.readCandidate(deadline(), now))!;
      final recommendation = (await service.resolve(candidate, deadline()))!;
      final route = userRoutes.whereType<GoRoute>().singleWhere(
          (route) => route.path == recommendation.lesson.route);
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
      if (changed == 'newer') {
        await repository.record(receipt({0: 1, 1: 2}, now));
      }
      router.push<void>(recommendation.lesson.route, extra: recommendation.lesson.extra);
      if (changed == 'owner') scope.selectForTesting('reading-b');
      await tester.pumpAndSettle();
      if (changed == 'none') {
        expect(find.byType(ReadingOriginalPracticeScreen), findsOneWidget);
        expect(find.text('A repair market for small appliances'), findsOneWidget);
        expect(find.text('Đã trả lời 0/40'), findsOneWidget);
      } else if (changed == 'newer') {
        expect(find.text('Gợi ý không còn khả dụng.'), findsOneWidget);
        expect(find.byType(ReadingOriginalPracticeScreen), findsNothing);
      } else {
        expect(find.text('Tài khoản đã thay đổi.'), findsOneWidget);
        expect(find.byType(ReadingOriginalPracticeScreen), findsNothing);
      }
      expect(tester.takeException(), isNull);
    });
      }
    }
  }
  testWidgets('Home exact original review is recognized and duplicate is not reopened', (tester) async {
    await missed();
    final service = local();
    final candidate = (await service.readCandidate(deadline(), now))!;
    final recommendation = (await service.resolve(candidate, deadline()))!;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: HomeNeedsReviewCard(
        state: HomeReviewState.available,
        ownerLease: scope.capture(),
        recommendation: recommendation,
        primaryLesson: recommendation.lesson,
      )),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Bài này đã được gợi ý ở trên.'), findsOneWidget);
    expect(find.textContaining('Chưa kiểm tra được bài cần ôn'), findsNothing);
  });

}
