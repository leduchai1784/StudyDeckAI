import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/models/material_progress.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
import 'package:studydeck_ai/services/grammar_study_checkpoint_repository.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';
import 'package:studydeck_ai/services/study_plan_service.dart';

class _PlanRepo extends MaterialProgressRepository {
  _PlanRepo({this.dueCards = 2}) : super(loadIpa: false);

  final int dueCards;

  @override
  Future<MaterialProgressSnapshot> load() async =>
      MaterialProgressSnapshot(
        modules: const [MaterialModuleProgress(MaterialModule.grammar, [])],
        dueCards: dueCards,
        reviewedToday: 0,
        completedDecks: 0,
      );

  @override
  Future<RoadmapProgressSnapshot> loadRoadmapProgress() async =>
      RoadmapProgressSnapshot({});
}

void main() {
  for (final dueCards in [0, 2]) {
    testWidgets(
      'offline production adapter keeps only real review: due=$dueCards',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        UserScope.instance.selectForTesting('offline-plan-fixture');
        addTearDown(() => UserScope.instance.selectForTesting(null));
        await tester.pumpWidget(
          MaterialApp(
            home: MaterialRoadmapScreen(
              repository: _PlanRepo(dueCards: dueCards),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final propose = find.text('Xem gợi ý hôm nay');
        await tester.ensureVisible(propose);
        await tester.tap(propose);
        await tester.pumpAndSettle();

        expect(
          find.text('Ngoại tuyến chưa có học liệu đã xác thực thời lượng.'),
          findsOneWidget,
        );
        expect(find.text('0/10 phút đề xuất'), findsNothing);
        expect(
          find.text('Ôn thẻ đến hạn'),
          dueCards > 0 ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('5/10 phút đề xuất'),
          dueCards > 0 ? findsOneWidget : findsNothing,
        );
      },
      skip: CloudLearningCatalog.enabled,
    );
  }

  const checkpoint = GrammarStudyCheckpoint(
    lessonId: 'grammar-fixture',
    subtopicId: 'topic-two',
    title: 'Mục ngữ pháp đang học',
  );

  for (final dueCards in [0, 2]) {
    testWidgets(
      'opens exact checkpoint with only the remaining minutes: due=$dueCards',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        UserScope.instance.selectForTesting('scoped-plan-fixture');
        addTearDown(() => UserScope.instance.selectForTesting(null));
        Map<String, Object?>? opened;
        final router = GoRouter(
          initialLocation: '/profile/roadmap',
          routes: [
            GoRoute(
              path: '/profile/roadmap',
              builder: (_, __) => MaterialRoadmapScreen(
                repository: _PlanRepo(dueCards: dueCards),
                grammarCheckpointLoader: () async => checkpoint,
                planGrammarLoader: () async {
                  fail('A resumed session must never also schedule new lessons.');
                },
              ),
            ),
            GoRoute(
              path: '/grammar/lesson',
              builder: (_, state) {
                opened = Map<String, Object?>.from(state.extra! as Map);
                return const Scaffold(body: Text('Grammar route'));
              },
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(routerConfig: router));
        await tester.pumpAndSettle();
        final propose = find.text('Xem gợi ý hôm nay');
        await tester.ensureVisible(propose);
        await tester.tap(propose);
        await tester.pumpAndSettle();
        final remaining = dueCards > 0 ? 5 : 10;
        expect(find.text('10/10 phút đề xuất'), findsOneWidget);
        final session = find.text('Dành $remaining phút học tiếp');
        expect(session, findsOneWidget);
        await tester.ensureVisible(session);
        await tester.tap(session);
        await tester.pumpAndSettle();
        expect(opened, {
          'lessonId': 'grammar-fixture',
          'resumeSubtopicId': 'topic-two',
          'sessionMinutes': remaining,
        });
      },
    );
  }

  for (final fixture in [
    (minutes: 5, dueCards: 2, skills: <String>[]),
    (minutes: 10, dueCards: 0, skills: ['reading']),
  ]) {
    testWidgets('never reads a Grammar checkpoint when excluded: $fixture', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      UserScope.instance.selectForTesting('excluded-plan-fixture');
      addTearDown(() => UserScope.instance.selectForTesting(null));
      final storage = UserScopedStorage();
      await storage.run(() async {
        final prefs = await storage.open();
        await prefs.setInt('roadmap.minutes', fixture.minutes);
        await prefs.setStringList('roadmap.skills', fixture.skills);
      });
      var reads = 0;
      await tester.pumpWidget(MaterialApp(
        home: MaterialRoadmapScreen(
          repository: _PlanRepo(dueCards: fixture.dueCards),
          grammarCheckpointLoader: () async {
            reads++;
            return checkpoint;
          },
        ),
      ));
      await tester.pumpAndSettle();
      final propose = find.text('Xem gợi ý hôm nay');
      await tester.ensureVisible(propose);
      await tester.tap(propose);
      await tester.pumpAndSettle();
      expect(reads, 0);
      expect(find.textContaining('phút học tiếp'), findsNothing);
      expect(
        find.text('Ôn thẻ đến hạn'),
        fixture.dueCards > 0 ? findsOneWidget : findsNothing,
      );
    });
  }

  testWidgets('explains the remaining time when no new Grammar lesson fits', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('budget-plan-fixture');
    addTearDown(() => UserScope.instance.selectForTesting(null));
    await tester.pumpWidget(MaterialApp(
      home: MaterialRoadmapScreen(
        repository: _PlanRepo(),
        grammarCheckpointLoader: () async => null,
        planGrammarLoader: () async => const [
          StudyPlanLesson(
            id: 'published-lesson',
            title: 'Bài dài hơn quỹ phút',
            skill: 'grammar',
            minutes: 35,
          ),
        ],
      ),
    ));
    await tester.pumpAndSettle();
    final propose = find.text('Xem gợi ý hôm nay');
    await tester.ensureVisible(propose);
    await tester.tap(propose);
    await tester.pumpAndSettle();

    expect(find.text('Ôn thẻ đến hạn'), findsOneWidget);
    expect(find.text('5/10 phút đề xuất'), findsOneWidget);
    expect(
      find.text('Còn 5 phút. Bài Ngữ pháp mới ngắn nhất cần khoảng 35 phút.'),
      findsOneWidget,
    );
    expect(find.text('Bài dài hơn quỹ phút'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows real proposed activity and opens its lesson route', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('plan-fixture');
    addTearDown(() => UserScope.instance.selectForTesting(null));
    final router = GoRouter(
      initialLocation: '/profile/roadmap',
      routes: [
        GoRoute(
          path: '/profile/roadmap',
          builder: (_, __) => MaterialRoadmapScreen(
            repository: _PlanRepo(),
            planGrammarLoader: () async => const [
              StudyPlanLesson(
                id: 'real-fixture',
                title: 'Bài ngữ pháp mẫu',
                skill: 'grammar',
                minutes: 5,
              ),
            ],
          ),
        ),
        GoRoute(
          path: '/grammar/lesson',
          builder: (_, state) =>
              Scaffold(body: Text((state.extra as Map)['lessonId'] as String)),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    final propose = find.text('Xem gợi ý hôm nay');
    await tester.ensureVisible(propose);
    await tester.tap(propose);
    await tester.pumpAndSettle();
    expect(find.text('Ôn thẻ đến hạn'), findsOneWidget);
    final lesson = find.text('Bài ngữ pháp mẫu');
    expect(lesson, findsOneWidget);
    await tester.ensureVisible(lesson);
    await tester.tap(lesson);
    await tester.pumpAndSettle();
    expect(find.text('real-fixture'), findsOneWidget);
  });

  testWidgets('ambiguous catalog identity does not offer either duration', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('conflicting-plan-fixture');
    addTearDown(() => UserScope.instance.selectForTesting(null));
    await tester.pumpWidget(MaterialApp(
      home: MaterialRoadmapScreen(
        repository: _PlanRepo(),
        grammarCheckpointLoader: () async => null,
        planGrammarLoader: () async => const [
          StudyPlanLesson(
            id: 'same-identity',
            title: 'Bài có hai thời lượng',
            skill: 'grammar',
            minutes: 4,
          ),
          StudyPlanLesson(
            id: 'same-identity',
            title: 'Bài có hai thời lượng',
            skill: 'grammar',
            minutes: 35,
          ),
        ],
      ),
    ));
    await tester.pumpAndSettle();
    final propose = find.text('Xem gợi ý hôm nay');
    await tester.ensureVisible(propose);
    await tester.tap(propose);
    await tester.pumpAndSettle();
    expect(find.text('Ôn thẻ đến hạn'), findsOneWidget);
    expect(find.text('5/10 phút đề xuất'), findsOneWidget);
    expect(find.text('Bài có hai thời lượng'), findsNothing);
    expect(find.textContaining('Chưa lưu thành lịch.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
