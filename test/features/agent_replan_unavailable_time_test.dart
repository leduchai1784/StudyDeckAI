import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/models/material_progress.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';
import 'package:studydeck_ai/services/roadmap_preferences_service.dart';
import 'package:studydeck_ai/services/study_plan_service.dart';
import 'package:studydeck_ai/services/study_time_service.dart';

// Only the catalog and material overview are fixtures. Goal, time storage,
// failed reads, navigation and recommendation state are the actual code paths.
class _LocalMaterials extends MaterialProgressRepository {
  _LocalMaterials() : super(loadIpa: false);

  @override
  Future<MaterialProgressSnapshot> load() async => const MaterialProgressSnapshot(
    modules: [MaterialModuleProgress(MaterialModule.grammar, [])],
    dueCards: 0,
    reviewedToday: 0,
    completedDecks: 0,
  );
}

void main() {
  for (final width in [320.0, 390.0]) {
    testWidgets(
      'Agent waits for explicit replan after Back with unreadable time at $width',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        UserScope.instance.selectForTesting('agent-unavailable-time');
        addTearDown(() => UserScope.instance.selectForTesting(null));
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final preferences = RoadmapPreferencesService();
        await preferences.save(
          goal: 'Xây nền tảng',
          minutes: 30,
          skills: {'grammar'},
        );
        final ledger = StudyTimeLedger();
        final day = ledger.currentDateKey;
        await ledger.add({day: 20 * Duration.millisecondsPerMinute});
        final storage = UserScopedStorage();
        final prefs = await SharedPreferences.getInstance();
        String? afterCorruption;
        var catalogReads = 0;
        final router = GoRouter(
          initialLocation: '/ai/tools/agent',
          routes: [
            GoRoute(
              path: '/ai/tools/agent',
              builder: (_, __) => MaterialRoadmapScreen(
                agentFocused: true,
                repository: _LocalMaterials(),
                grammarCheckpointLoader: () async => null,
                planGrammarLoader: () async {
                  catalogReads++;
                  return const [
                    StudyPlanLesson(
                      id: 'fixture-grammar',
                      title: 'Ngữ pháp fixture',
                      skill: 'grammar',
                      minutes: 6,
                    ),
                  ];
                },
              ),
            ),
            GoRoute(
              path: '/grammar/lesson',
              builder: (context, state) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    final extra = state.extra! as Map;
                    expect(extra['lessonId'], 'fixture-grammar');
                    expect(
                      (extra['launchLease'] as UserLease).isCurrent,
                      isTrue,
                    );
                    await storage.run(
                      () async => (await storage.open()).setString(
                        'studydeck_active_study_ms_v1_$day',
                        'invalid',
                      ),
                    );
                    afterCorruption = prefs.getString(storage.namespace!);
                    if (context.mounted) context.pop();
                  },
                  child: const Text('Về Agent sau lỗi đọc'),
                ),
              ),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          MaterialApp.router(
            routerConfig: router,
            theme: ThemeData(
              brightness: width == 320 ? Brightness.dark : Brightness.light,
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
          ),
        );
        await tester.pumpAndSettle();

        Future<void> tap(String text) async {
          final finder = find.text(text);
          await tester.ensureVisible(finder);
          await tester.pumpAndSettle();
          await tester.tap(finder);
          await tester.pumpAndSettle();
        }

        expect(find.text('20/30 phút'), findsOneWidget);
        expect(catalogReads, 0);
        await tap('Xem gợi ý hôm nay');
        expect(find.text('6/10 phút đề xuất'), findsOneWidget);
        final beforeBack = catalogReads;
        expect(beforeBack, 1);
        await tap('Ngữ pháp fixture');
        expect(router.state.uri.path, '/grammar/lesson');
        await tap('Về Agent sau lỗi đọc');

        expect(router.state.uri.path, '/ai/tools/agent');
        expect(
          find.text('Chưa đọc được thời gian học hôm nay.'),
          findsOneWidget,
        );
        expect(find.text('0/30 phút'), findsNothing);
        expect(find.text('Ngữ pháp fixture'), findsNothing);
        expect(find.textContaining('phút đề xuất'), findsNothing);
        expect(catalogReads, beforeBack);
        expect(afterCorruption, isNotNull);
        expect(prefs.getString(storage.namespace!), afterCorruption);

        await tap('Xem gợi ý hôm nay');
        expect(
          find.textContaining('Gợi ý tạm tính theo mục tiêu ngày'),
          findsOneWidget,
        );
        expect(find.text('6/30 phút đề xuất'), findsOneWidget);
        expect(catalogReads, beforeBack + 1);
        expect(prefs.getString(storage.namespace!), afterCorruption);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
