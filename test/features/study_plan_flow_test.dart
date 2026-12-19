import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/models/material_progress.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';
import 'package:studydeck_ai/services/study_plan_service.dart';

class _PlanRepo extends MaterialProgressRepository {
  _PlanRepo() : super(loadIpa: false);

  @override
  Future<MaterialProgressSnapshot> load() async =>
      const MaterialProgressSnapshot(
        modules: [MaterialModuleProgress(MaterialModule.grammar, [])],
        dueCards: 2,
        reviewedToday: 0,
        completedDecks: 0,
      );

  @override
  Future<RoadmapProgressSnapshot> loadRoadmapProgress() async =>
      RoadmapProgressSnapshot({});
}

void main() {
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
