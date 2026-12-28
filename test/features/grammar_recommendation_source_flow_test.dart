// A synthetic current public projection; no real account or assessment writes.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/grammar/data/grammar_lessons_repository.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/entry_check_recommendation.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/features/placement_test/domain/entry_check.dart';
import 'package:studydeck_ai/features/onboarding/domain/practice_priority.dart';

import 'catalog_fixture.dart';

void main() {
  var revoked = false;
  const lessonId = 'fixture-grammar-recommendation';
  Map<String, dynamic> lesson({bool pending = false}) => {
    'id': lessonId,
    'title': 'Current Grammar fixture',
    'titleEn': 'Grammar fixture',
    'titleVi': 'Ngữ pháp thử nghiệm',
    'category': 'reference',
    'partNumber': 1,
    'subtopics': [
      {
        'id': 'new-first',
        'title': 'Wrong first topic',
        'theoryContent': ['First theory fixture'],
      },
      {
        'id': 'target',
        'title': 'Past simple current topic',
        if (pending) 'review_status': 'pending',
        'theoryContent': ['Target theory fixture'],
      },
    ],
  };
  useCatalogFixture(grammarLessons: [lesson()], assessmentRpc: (request) {
    if (!revoked || !request.url.path.endsWith('/rpc/get_catalog_lessons')) {
      return null;
    }
    final params = jsonDecode(request.body) as Map<String, dynamic>;
    if (params['p_course_id'] != 'grammar') return null;
    return [
      {
        'id': 'grammar-0',
        'course_id': 'grammar',
        'title': 'Current Grammar fixture',
        'order_index': 0,
        'content': jsonEncode({
          'format': 'studydeck.catalog.lesson.v1',
          'kind': 'grammar_lesson',
          'external_id': lessonId,
          'payload': lesson(pending: true),
        }),
      },
    ];
  });

  for (final withdraw in [false, true]) {
    testWidgets('recommendation resolves stable current Grammar target; revoked=$withdraw',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      UserScope.instance.selectForTesting('grammar-recommendation-fixture');
      addTearDown(() => UserScope.instance.selectForTesting(null));
      revoked = false;
      GrammarLessonsRepository.instance.clearCache();
      addTearDown(() {
        revoked = false;
        GrammarLessonsRepository.instance.clearCache();
      });
      // Keep a previous catalog snapshot in the singleton. The destination
      // cannot use its old order or approval if the source has changed.
      await tester.runAsync(() => GrammarLessonsRepository.instance.getAllLessons());
      revoked = withdraw;
      final actual = userRoutes.whereType<GoRoute>()
          .singleWhere((route) => route.path == '/grammar/lesson');
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const Scaffold(body: Text('Start'))),
        actual,
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      router.push<void>('/grammar/lesson', extra: {
        'lessonId': lessonId,
        'initialSubtopicIndex': 0, // stale position, not the recommendation identity
        'initialSubtopicId': 'target',
        'launchLease': UserScope.instance.capture(),
      });
      for (var i = 0; i < 45; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)));
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();
      final target = find.byKey(const ValueKey('grammar-theory-scroll-target'));
      final wrong = find.byKey(const ValueKey('grammar-theory-scroll-new-first'));
      expect(wrong, findsNothing);
      if (withdraw) {
        expect(target, findsNothing);
        expect(find.text('Thử lại'), findsOneWidget);
      } else {
        expect(target, findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    }, skip: !CloudLearningCatalog.enabled);
  }

  test('a repeated grammar recommendation re-reads current visibility', () async {
    revoked = false;
    GrammarLessonsRepository.instance.clearCache();
    addTearDown(() {
      revoked = false;
      GrammarLessonsRepository.instance.clearCache();
    });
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
    final recommender = EntryCheckRecommender(
        firstLesson: FirstLessonService(load: (_) async => null));
    final first = await recommender.suggest(state,
        priority: PracticePriority.grammar);
    expect(first?.lesson.title, 'Past simple current topic');
    expect(first?.reason, contains('câu 6'));
    revoked = true;
    final fresh = await recommender.suggest(state,
        priority: PracticePriority.grammar);
    expect(fresh?.lesson.title, isNot('Past simple current topic'));
    expect(fresh?.reason, isNot(contains('câu 6')));
  }, skip: !CloudLearningCatalog.enabled);

}
