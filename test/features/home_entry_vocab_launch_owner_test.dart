import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/features/flashcard/screens/flashcard_review_screen.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/features/learning/screens/learning_roadmap_screen.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/home/screens/home_screen.dart';
import 'package:studydeck_ai/features/home/widgets/home_needs_review_card.dart';
import 'package:studydeck_ai/features/learning/screens/vocabulary_topic_loader.dart';
import 'package:studydeck_ai/features/learning/vocabulary_topic_launch.dart';
import 'package:studydeck_ai/features/placement_test/domain/entry_check.dart';
import 'package:studydeck_ai/features/placement_test/screens/entry_check_screen.dart';
import 'package:studydeck_ai/models/vocabulary_catalog.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/entry_check_recommendation.dart';
import 'package:studydeck_ai/services/entry_check_service.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/services/flashcard_progress_service.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';
import 'package:studydeck_ai/services/survey_service.dart';
import 'package:studydeck_ai/shared/widgets/foundation_buttons.dart';
import 'package:studydeck_ai/shared/widgets/learn_hub.dart';

import 'catalog_fixture.dart';
import 'material_roadmap_test.dart' show FixtureRepository;

void main() {
  useCatalogFixture();
  const originalOwner = 'home-vocab-original';
  const otherOwner = 'home-vocab-other';
  final scope = UserScope.instance;
  setUpAll(() async {
    await SurveyService().loadSurveyData();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPreferences.getInstance();
    scope.selectForTesting(originalOwner);
    CloudLearningCatalog.instance.clearCache();
  });
  tearDown(() => scope.selectForTesting(null));

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 60; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 50));
      if (i > 10 &&
          !tester.binding.hasScheduledFrame &&
          find.byType(CircularProgressIndicator).evaluate().isEmpty) {
        break;
      }
    }
    await tester.pumpAndSettle(const Duration(milliseconds: 50),
        EnginePhase.sendSemanticsUpdate, const Duration(seconds: 3));
  }

  for (final origin in ['primary', 'review', 'entry']) {
    for (final roundTrip in [false, true]) {
      testWidgets(
          'Home/Entry $origin vocabulary owner before loader mount '
          'roundTrip=$roundTrip', (tester) async {
        tester.view.physicalSize = Size(roundTrip ? 390 : 320, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final lease = scope.capture();
        final summary = (await tester.runAsync(
                () => CloudLearningCatalog.instance.combinedCefrPage()))!
            .items.singleWhere((item) => item.cefrLevel == 'C1');
        final lesson = FirstLessonSuggestion(
          id: 'C1',
          title: summary.title,
          route: '/ielts-topic',
          extra: summary,
        );
        final entry = EntryCheckService(scope: scope);
        if (origin == 'entry') {
          await entry.start(EntryCheckForms.ten.id);
          for (final question in EntryCheckForms.ten.questions) {
            await entry.answer(question.id, question.correctChoiceId);
          }
          await entry.complete();
        }
        final before = FlashcardProgressService();
        expect(await tester.runAsync(() => before.getDeckProgress('C1')),
            isNull);
        Object? received;
        final router = GoRouter(
          initialLocation: origin == 'entry' ? '/entry-check' : '/',
          routes: [
            GoRoute(
              path: '/',
              builder: (_, __) => Scaffold(
                body: SingleChildScrollView(
                  child: origin == 'review'
                      ? HomeNeedsReviewCard(
                          state: HomeReviewState.available,
                          ownerLease: lease,
                          recommendation:
                              EntryCheckRecommendation(lesson, 'Review C1'),
                        )
                      : HomeFoundation(
                          data: HomeSnapshot(
                            ownerLease: lease,
                            streak: 0,
                            dueCount: 0,
                            firstLesson: lesson,
                            roadmap: const RoadmapDailyGoalSummary(
                              studyTime: DailyStudyTime(goalMinutes: 15),
                              completedLessons: 0,
                              subtitle: '',
                              nextLessonId: '',
                              nextLessonTitle: '',
                              nextLessonRoute: '/learning',
                            ),
                          ),
                        ),
                ),
              ),
            ),
            GoRoute(
              path: '/entry-check',
              builder: (_, __) => EntryCheckScreen(
                service: entry,
                scope: scope,
                formId: EntryCheckForms.ten.id,
                recommender: EntryCheckRecommender(
                    catalog: (_) async => [],
                    firstLesson: FirstLessonService(load: (_) async => lesson)),
              ),
            ),
            GoRoute(
              path: '/ielts-topic',
              builder: (_, state) {
                received = state.extra;
                return VocabularyTopicLoader(
                    summary: state.extra as VocabularyTopicSummary);
              },
            ),
            GoRoute(
              path: '/flashcard-review',
              builder: (_, __) =>
                  const Scaffold(body: Text('Unexpected deck route')),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          theme: roundTrip ? AppTheme.darkTheme : AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
        ));
        await settle(tester);
        switch (origin) {
          case 'primary':
            tester.widget<HubAction>(
              find.byWidgetPredicate(
                  (w) => w is HubAction && w.label == 'Học bài này'),
            ).onPressed();
            break;
          case 'review':
            tester.widget<HubTile>(
              find.byWidgetPredicate(
                  (w) => w is HubTile && w.title == 'Bài cần ôn lại'),
            ).onTap!();
            break;
          case 'entry':
            expect(find.text('Mở bài đề xuất'), findsOneWidget);
            tester.widget<PrimaryButton>(find.byType(PrimaryButton))
                .onPressed!();
            break;
        }
        expect(find.byType(VocabularyTopicLoader), findsNothing);
        scope.selectForTesting(otherOwner);
        final other = FlashcardProgressService();
        expect(await tester.runAsync(() => other.getDeckProgress('C1')),
            isNull);
        if (roundTrip) scope.selectForTesting(originalOwner);
        final current = FlashcardProgressService();
        await settle(tester);
        expect(received, isA<VocabularyTopicLaunch>());
        final launch = received! as VocabularyTopicLaunch;
        expect(launch.lessonId, summary.lessonId);
        expect(launch.cefrLevel, summary.cefrLevel);
        expect(launch.sources, same(summary.sources));
        expect(launch.lease.owner, originalOwner);
        expect(launch.lease.generation, lease.generation);
        expect(launch.lease.isCurrent, isFalse);
        expect(lesson.extra, same(summary));
        expect(summary, isNot(isA<VocabularyTopicLaunch>()));
        expect(find.textContaining('Phiên đăng nhập đã thay đổi'),
            findsOneWidget);
        expect(find.text('Thử lại'), findsNothing);
        expect(find.text('Unexpected deck route'), findsNothing);
        expect(await tester.runAsync(() => current.getDeckProgress('C1')),
            isNull);
        // Even a return to A must reject the original generation, and B's
        // private envelope must not gain a new deck checkpoint.
        if (roundTrip) {
          scope.selectForTesting(otherOwner);
          expect(await tester.runAsync(
              () => FlashcardProgressService().getDeckProgress('C1')), isNull);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }

  for (final width in [320.0, 390.0]) {
    for (final viaDeck in [false, true]) {
      testWidgets('Entry result keeps route actions and shell Back at $width viaDeck=$viaDeck',
          (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.reset);
        final entry = EntryCheckService(scope: scope);
        await entry.start(EntryCheckForms.twelve.id);
        for (final question in EntryCheckForms.twelve.questions) {
          await entry.answer(question.id, question.correctChoiceId);
        }
        await entry.complete();
        final before = (await entry.load())!.toJson();
        final catalog = CloudLearningCatalog.instance;
        final summary = (await tester.runAsync(catalog.combinedCefrPage))!
            .items.singleWhere((item) => item.cefrLevel == 'A1');
        final topic = (await tester.runAsync(() => catalog.vocabularyTopic(summary)))!;
        final ids = (topic['words'] as List).map((row) => (row as Map)['id'] as int).toList();
        expect(ids.length, greaterThan(5));
        final progress = FlashcardProgressService();
        await tester.runAsync(() => progress.saveDeckCheckpoint('A1',
            wordIds: ids, index: 5, title: 'A1 fixture'));
        final lesson = FirstLessonSuggestion(id: 'A1', title: summary.title,
            route: '/ielts-topic', extra: summary);
        final repo = FixtureRepository();
        final router = GoRouter(initialLocation: '/', routes: [
          GoRoute(path: '/entry-check', builder: (_, __) => EntryCheckScreen(
            service: entry, scope: scope, formId: EntryCheckForms.twelve.id,
            recommender: EntryCheckRecommender(
              catalog: (_) async => [],
              firstLesson: FirstLessonService(load: (_) async => lesson),
            ),
          )),
          GoRoute(path: '/profile/roadmap', builder: (_, __) =>
              MaterialRoadmapScreen(repository: repo)),
          ...userRoutes.where((route) => route is! GoRoute ||
              !const {'/entry-check', '/profile/roadmap'}.contains(route.path)),
        ]);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          theme: width == 320 ? AppTheme.lightTheme : AppTheme.darkTheme,
          routerConfig: router,
        ));
        await settle(tester);
        Future<void> tap(Finder target) async {
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          await tester.tap(target);
          await settle(tester);
        }
        String path() => router.routerDelegate.currentConfiguration.last.matchedLocation;
        unawaited(router.push<void>('/entry-check'));
        await settle(tester);
        expect(find.byType(EntryCheckScreen), findsOneWidget);
        expect(find.text('Mở bài đề xuất'), findsOneWidget);
        if (viaDeck) {
          // Actual production topic loader replaces itself with the real deck.
          // Back must resume the completed result, not leave a stale push guard.
          for (var visit = 0; visit < 2; visit++) {
            await tap(find.text('Mở bài đề xuất'));
            expect(find.byType(FlashcardReviewScreen), findsOneWidget);
            expect(path(), '/flashcard-review');
            expect((await tester.runAsync(() => progress.getDeckProgress('A1')))!.lastStudiedIndex, 5);
            await tester.binding.handlePopRoute();
            await settle(tester);
            expect(find.byType(EntryCheckScreen), findsOneWidget);
            expect(path(), '/entry-check');
            expect((await entry.load())!.toJson(), before);
          }
        }
        await tap(find.text('Xem lộ trình'));
        expect(find.byType(MaterialRoadmapScreen), findsOneWidget);
        expect(path(), '/profile/roadmap');
        if (!viaDeck) {
          // This is a root overlay above an already-mounted Home shell.
          // Pushing another shell child must not duplicate navigator keys.
          await tap(find.text('Học liệu'));
          for (var visit = 0; visit < 2; visit++) {
            await tap(find.text('Từ vựng CEFR'));
            expect(tester.takeException(), isNull);
            expect(find.byType(LearningRoadmapScreen), findsOneWidget);
            expect(find.text('Từ vựng · CEFR'), findsOneWidget);
            await tester.binding.handlePopRoute();
            await settle(tester);
            expect(find.byType(MaterialRoadmapScreen), findsOneWidget);
            expect(path(), '/profile/roadmap');
          }
        }
        await tester.binding.handlePopRoute();
        await settle(tester);
        expect(find.byType(EntryCheckScreen), findsOneWidget);
        expect((await entry.load())!.toJson(), before);
        await tap(find.text('Về Trang chủ'));
        expect(path(), '/');
        expect(find.byType(EntryCheckScreen), findsNothing);
        expect((await entry.load())!.toJson(), before);
        // Existing account can reopen the result and use Android Back as well.
        unawaited(router.push<void>('/entry-check'));
        await settle(tester);
        expect(find.byType(EntryCheckScreen), findsOneWidget);
        await tester.binding.handlePopRoute();
        await settle(tester);
        expect(path(), '/');
        expect((await entry.load())!.toJson(), before);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
}
