import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/models/material_progress.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';
import 'package:studydeck_ai/services/roadmap_preferences_service.dart';
import 'package:studydeck_ai/services/study_plan_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';

class _PlanRepo extends MaterialProgressRepository {
  _PlanRepo() : super(loadIpa: false);

  @override
  Future<MaterialProgressSnapshot> load() async =>
      const MaterialProgressSnapshot(
        modules: [MaterialModuleProgress(MaterialModule.grammar, [])],
        dueCards: 0,
        reviewedToday: 0,
        completedDecks: 0,
      );
}

void main() {
  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
      testWidgets(
          'Agent expired allowance tile cannot launch $width $brightness',
          (tester) async {
        SharedPreferences.setMockInitialValues({});
        UserScope.instance.selectForTesting('agent-plan-fixture');
        addTearDown(() => UserScope.instance.selectForTesting(null));
        await tester.binding.setSurfaceSize(Size(width, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await RoadmapPreferencesService().save(minutes: 30, skills: {'grammar'});
        final ledger = StudyTimeLedger();
        final launches = <Object?>[];
        final router = GoRouter(initialLocation: '/ai/tools/agent', routes: [
          GoRoute(
              path: '/ai/tools/agent',
              builder: (_, __) => MaterialRoadmapScreen(
                    agentFocused: true,
                    repository: _PlanRepo(),
                    grammarCheckpointLoader: () async => null,
                    planGrammarLoader: () async => const [
                      StudyPlanLesson(
                          id: 'long', title: 'Bài 12 phút',
                          skill: 'grammar', minutes: 12, order: 1),
                      StudyPlanLesson(
                          id: 'short', title: 'Bài 2 phút',
                          skill: 'grammar', minutes: 2, order: 2),
                    ],
                  )),
          GoRoute(
              path: '/grammar/lesson',
              builder: (_, state) {
                launches.add(state.extra);
                return const Scaffold(body: Text('Grammar fixture destination'));
              }),
        ]);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          routerConfig: router,
          theme: brightness == Brightness.dark
              ? AppTheme.darkTheme
              : AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
        ));
        await tester.pumpAndSettle();
        final propose = find.text('Xem gợi ý hôm nay');
        Future<void> tap(Finder target) async {
          await tester.ensureVisible(target);
          await tester.tap(target);
          await tester.pumpAndSettle();
        }

        await tap(propose);
        expect(find.text('14/30 phút đề xuất'), findsOneWidget);
        final retained = find.widgetWithText(ListTile, 'Bài 12 phút');
        final oldAction = tester.widget<ListTile>(retained).onTap!;
        await ledger.add({
          ledger.currentDateKey: 28 * Duration.millisecondsPerMinute,
        });
        await tester.pumpAndSettle();
        expect(find.text('28/30 phút'), findsOneWidget);
        expect(find.text('Bài 12 phút'), findsNothing);

        // A callback from an invalidated proposal must no longer navigate.
        oldAction();
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/ai/tools/agent');
        expect(launches, isEmpty);

        await tap(propose);
        expect(find.text('2/2 phút đề xuất'), findsOneWidget);
        expect(find.text('Bài 12 phút'), findsNothing);
        await tap(find.text('Bài 2 phút'));
        expect(router.state.uri.path, '/grammar/lesson');
        expect(launches, hasLength(1));
        final extra = launches.single! as Map<String, dynamic>;
        expect(extra['lessonId'], 'short');
        expect((extra['launchLease'] as UserLease).isCurrent, isTrue);
        expect((await ledger.today(goalMinutes: 30)).milliseconds,
            28 * Duration.millisecondsPerMinute);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      });
    }
  }
}
