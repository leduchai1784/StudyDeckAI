import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/home/widgets/home_needs_review_card.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/reading/screens/reading_typed_original_screen.dart';
import 'package:studydeck_ai/services/original_reading_typed_review_recommendation.dart';
import 'package:studydeck_ai/services/practice_review_deadline.dart';
import 'package:studydeck_ai/services/reading_typed_original_receipts.dart';
import 'package:studydeck_ai/services/reading_review_recommendation.dart';
import 'package:studydeck_ai/services/vocabulary_review_recommendation.dart';

void main() {
  final now = DateTime.utc(2026, 12, 28, 0);
  late UserScope scope;
  late ReadingTypedOriginalReceipts repository;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    scope = UserScope.forTesting()..selectForTesting('reading-a');
    repository = ReadingTypedOriginalReceipts(scope: scope);
  });
  tearDown(() => scope.dispose());

  ReadingTypedOriginalReceipt receipt(Map<String,String> answers, DateTime time) =>
      ReadingTypedOriginalReceipt.fromAnswers(
        attemptId: ReadingTypedOriginalReceipt.newAttemptId(),
        receivedAt: time, answers: answers,
      );
  Future<void> missed() => repository.record(receipt({'head-a':'h1','head-b':'h1','head-c':'h1'},
      now.subtract(const Duration(minutes: 4))));
  OriginalReadingTypedReviewRecommendation local() =>
      OriginalReadingTypedReviewRecommendation(scope: scope, now: () => now);
  PracticeReviewDeadline deadline() => PracticeReviewDeadline(const Duration(seconds: 3));

  test('actual incorrect answers suggest exact original practice, not blank-only',
      () async {
    await missed();
    final service = local();
    final candidate = await service.readCandidate(deadline(), now);
    expect((candidate!.correct, candidate.wrong, candidate.blank), (1, 2, 12));
    final result = await service.resolve(candidate, deadline());
    expect(result?.lesson.id, ReadingTypedOriginalReceipt.testId);
    expect(result?.lesson.route, '/reading/studydeck-typed-practice');
    expect(result?.reason, contains('đúng 1/15'));
    expect(result?.reason, contains('đã trả lời 3/15 và sai 2'));
    expect(result?.reason, isNot(contains('Band')));
    expect(result?.reason, isNot(contains('phút')));
    final launch = result!.lesson.extra as OriginalReadingTypedReviewLaunch;
    expect(await launch.revalidate(), isTrue);
    // Newest blank-only result suppresses older convenient evidence.
    await repository.record(receipt({}, now));
    expect(await service.readCandidate(deadline(), now), isNull);
    expect(await launch.revalidate(), isFalse);
  });

  test('future, old, tied, and single-incorrect results abstain', () async {
    final old = receipt({'head-a':'h2','head-b':'h2'}, now.subtract(const Duration(days: 15)));
    final future = receipt({'head-a':'h2','head-b':'h2'}, now.add(const Duration(minutes: 1)));
    final single = receipt({'head-a':'h2'}, now);
    final tied = [
      receipt({'head-a':'h2','head-b':'h2'}, now),
      receipt({'head-a':'h3','head-b':'h3'}, now),
    ];
    for (final rows in [
      [old], [future], [single], tied, [old, future],
    ]) {
      final service = OriginalReadingTypedReviewRecommendation(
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
    expect(suggestion?.lesson.id, ReadingTypedOriginalReceipt.testId);
    expect(suggestion?.lesson.extra, isA<OriginalReadingTypedReviewLaunch>());
    final launch = suggestion!.lesson.extra as OriginalReadingTypedReviewLaunch;
    scope.selectForTesting('reading-b');
    expect(await launch.revalidate(), isFalse);
    expect(await local().readCandidate(deadline(), now), isNull);
  });

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      for (final changed in ['none','newer','owner']) {
    testWidgets('original typed 15-question review route validates exact latest receipt: $changed $width dark=$dark',
        (tester) async {
      await missed();
      final service = local();
      final candidate = (await service.readCandidate(deadline(), now))!;
      final recommendation = (await service.resolve(candidate, deadline()))!;
      final route = userRoutes.whereType<GoRoute>().singleWhere(
          (route) => route.path == recommendation.lesson.route);
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => Scaffold(body: HomeNeedsReviewCard(
          state: HomeReviewState.available, ownerLease: scope.capture(),
          recommendation: recommendation,
        ))),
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
        await repository.record(receipt({'head-a':'h1','head-b':'h4'}, now));
      }
      await tester.tap(find.text('Bài cần ôn lại'));
      await tester.pump();
      if (changed == 'owner') scope.selectForTesting('reading-b');
      await tester.pumpAndSettle();
      if (changed == 'none') {
        expect(find.byType(ReadingTypedOriginalScreen), findsOneWidget);
        expect(find.text('Luyện đọc 15 câu'), findsOneWidget);
        expect(find.textContaining('Đã trả lời 0/15'), findsOneWidget);
      } else if (changed == 'newer') {
        expect(find.text('Gợi ý không còn khả dụng.'), findsOneWidget);
        expect(find.byType(ReadingTypedOriginalScreen), findsNothing);
      } else {
        expect(find.text('Tài khoản đã thay đổi.'), findsOneWidget);
        expect(find.byType(ReadingTypedOriginalScreen), findsNothing);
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
