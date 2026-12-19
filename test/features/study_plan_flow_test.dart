import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/models/material_progress.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/services/cloud_learning_catalog.dart';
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
          builder: (_, _) => MaterialRoadmapScreen(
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
}
