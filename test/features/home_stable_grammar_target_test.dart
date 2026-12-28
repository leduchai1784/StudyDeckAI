// Synthetic source projection through actual Home and registered Grammar route.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/grammar/data/grammar_lessons_repository.dart';
import 'package:studydeck_ai/features/home/screens/home_screen.dart';
import 'package:studydeck_ai/features/home/widgets/home_needs_review_card.dart';
import 'package:studydeck_ai/features/onboarding/domain/practice_priority.dart';
import 'package:studydeck_ai/features/placement_test/domain/entry_check.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/entry_check_recommendation.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/services/roadmap_progress_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';

import 'catalog_fixture.dart';

const _id = 'grammar-current-home-fixture';

void main() {
  useCatalogFixture(grammarLessons: [
    {
      'id': _id,
      'title': 'Grammar Home fixture',
      'titleEn': 'Grammar Home fixture',
      'titleVi': 'Ngữ pháp thử nghiệm',
      'category': 'reference',
      'partNumber': 1,
      'subtopics': [
        {
          'id': 'old-first',
          'title': 'First fixture',
          'theoryContent': ['First theory fixture'],
        },
        {
          'id': 'stable-target',
          'title': 'Past simple current fixture',
          'theoryContent': ['Target theory fixture'],
        },
      ],
    },
  ]);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('grammar-home-fixture');
    GrammarLessonsRepository.instance.clearCache();
  });
  tearDown(() {
    UserScope.instance.selectForTesting(null);
    GrammarLessonsRepository.instance.clearCache();
  });
  FirstLessonSuggestion candidate(Map<String, Object?> args) =>
      FirstLessonSuggestion(id: _id, title: 'Grammar', route: '/grammar/lesson',
          extra: args);

  test('allow exactly stable subsection map and preserve legacy map forms', () {
    expect(isHomeCloudLesson(candidate({'lessonId': _id})), isTrue);
    expect(isHomeCloudLesson(candidate({
      'lessonId': _id, 'initialSubtopicIndex': 0
    })), isTrue);
    expect(isHomeCloudLesson(candidate({
      'lessonId': _id, 'initialSubtopicIndex': 1,
      'initialSubtopicId': 'stable-target',
    })), isTrue);
    for (final args in [
      {'lessonId': _id, 'initialSubtopicIndex': 0, 'initialSubtopicId': ''},
      {'lessonId': _id, 'initialSubtopicIndex': 0, 'initialSubtopicId': '  '},
      {'lessonId': _id, 'initialSubtopicIndex': -1, 'initialSubtopicId': 'target'},
      {'lessonId': _id, 'initialSubtopicIndex': 0, 'initialSubtopicId': 2},
      {'lessonId': _id, 'initialSubtopicId': 'target'},
      {'lessonId': _id, 'initialSubtopicIndex': 1, 'unexpected': true},
      {'lessonId': _id, 'initialSubtopicIndex': 1,
        'initialSubtopicId': 'target', 'launchLease': 'forged'},
      {'lessonId': 'different', 'initialSubtopicIndex': 1,
        'initialSubtopicId': 'target'},
    ]) {
      expect(isHomeCloudLesson(candidate(args)), isFalse, reason: '$args');
    }
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('Home real CTA opens exact stable Grammar subsection at $width dp',
        (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final state = EntryCheckState(
        formId: EntryCheckForms.ten.id,
        status: EntryCheckStatus.completed,
        answers: {
          for (final q in EntryCheckForms.ten.questions)
            q.id: q.id == 'q6'
                ? q.choices.firstWhere((c) => c.id != q.correctChoiceId).id
                : q.correctChoiceId,
        },
      );
      final recommendation = await tester.runAsync(() =>
          EntryCheckRecommender().suggest(state, priority: PracticePriority.grammar));
      expect(recommendation?.lesson.title, 'Past simple current fixture');
      expect(recommendation?.lesson.extra, {
        'lessonId': _id, 'initialSubtopicIndex': 1,
        'initialSubtopicId': 'stable-target',
      });
      final route = userRoutes.whereType<GoRoute>()
          .singleWhere((r) => r.path == '/grammar/lesson');
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => Scaffold(
          body: SingleChildScrollView(
            child: HomeFoundation(data: HomeSnapshot(
              ownerLease: UserScope.instance.capture(),
              streak: 0, dueCount: 0, firstLesson: recommendation!.lesson,
              roadmap: const RoadmapDailyGoalSummary(
                studyTime: DailyStudyTime(goalMinutes: 15), completedLessons: 0,
                subtitle: '', nextLessonId: '', nextLessonTitle: '',
                nextLessonRoute: '/learning',
              ),
            )),
          ),
        )),
        route,
        GoRoute(path: '/learning', builder: (_, __) =>
            const Scaffold(body: Text('Generic catalog'))),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
        theme: width == 320 ? AppTheme.darkTheme : AppTheme.lightTheme,
        routerConfig: router,
      ));
      await tester.pumpAndSettle();
      expect(find.text('Học bài này'), findsOneWidget);
      await tester.ensureVisible(find.text('Học bài này'));
      await tester.tap(find.text('Học bài này'));
      for (var i = 0; i < 45; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)));
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('grammar-theory-scroll-stable-target')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('grammar-theory-scroll-old-first')),
          findsNothing);
      expect(find.text('Generic catalog'), findsNothing);
      expect(tester.takeException(), isNull);
    }, skip: !CloudLearningCatalog.enabled);
  }
}
