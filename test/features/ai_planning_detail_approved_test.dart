import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tool_detail_screen.dart';
import 'package:studydeck_ai/features/learning/screens/learning_roadmap_screen.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/models/material_progress.dart';
import 'package:studydeck_ai/models/roadmap_section_progress.dart';
import 'package:studydeck_ai/services/material_progress_repository.dart';
import 'package:studydeck_ai/services/roadmap_preferences_service.dart';
import 'package:studydeck_ai/services/study_plan_service.dart';

class _FocusedPlanRepo extends MaterialProgressRepository {
  _FocusedPlanRepo() : super(loadIpa: false);
  @override
  Future<MaterialProgressSnapshot> load() async => const MaterialProgressSnapshot(
        modules: [MaterialModuleProgress(MaterialModule.grammar, [])],
        dueCards: 0,
        reviewedToday: 0,
        completedDecks: 0,
      );

  @override
  Future<RoadmapProgressSnapshot> loadRoadmapProgress() async =>
      throw StateError('Focused Agent must not read overview catalog counts');
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('planning-detail-fixture');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  for (final width in [320.0, 390.0]) {
    for (final tool in [AiTool.agent, AiTool.recommendation]) {
      testWidgets('Approved ${tool.name} detail at $width dp with large text',
          (tester) async {
        tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        if (tool == AiTool.agent) {
          await RoadmapPreferencesService().save(
              goal: 'Giao tiếp', minutes: 15, skills: {'grammar'});
        }
        final origin = '/ai/tools/${tool.name}';
        final router = GoRouter(initialLocation: origin, routes: userRoutes);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          theme: AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
        ));
        await tester.pumpAndSettle();

        final agent = tool == AiTool.agent;
        expect(find.byType(AiToolDetailScreen), findsOneWidget);
        expect(find.text(agent ? 'Lộ trình học' : 'Gợi ý bài học'), findsOneWidget);
        expect(find.text(agent ? 'Gợi ý theo quy tắc' : 'Gợi ý theo tiến độ'),
            agent ? findsOneWidget : findsNothing);
        if (agent) {
          expect(
              find.text('Gợi ý theo quy tắc, tự cập nhật sau khi học; chưa lưu thành lịch.'),
              findsOneWidget);
          expect(find.textContaining('AI Agent tự động chưa khả dụng'), findsNothing);
        } else {
          expect(find.textContaining('chưa khả dụng'), findsNothing);
          expect(find.text('Gợi ý theo mục tiêu và tiến độ học của bạn.'), findsOneWidget);
        }
        expect(find.text('Hỏi AI Tutor'), findsNothing);
        if (agent) {
          expect(tester.widget<MaterialRoadmapScreen>(
              find.byType(MaterialRoadmapScreen)).agentFocused, isTrue);
          expect(find.text('Giao tiếp'), findsOneWidget);
          expect(find.textContaining('15 phút/ngày'), findsOneWidget);
          expect(find.text('Xem gợi ý hôm nay'), findsOneWidget);
          expect(find.text('Tiến độ từng phần'), findsNothing);
          expect(find.text('Lịch sử học liệu'), findsNothing);
          expect(find.text('Xem tính năng lộ trình AI'), findsNothing);
          expect(find.text('Mở lộ trình gợi ý'), findsNothing);
        } else {
          expect(find.byType(FilledButton), findsOneWidget);
          expect(find.widgetWithText(FilledButton, 'Tìm bài gợi ý'), findsOneWidget);
          expect(find.text('Tự chọn học liệu'), findsNothing);
          expect(router.state.uri.path, origin);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('guest Recommendation retains actual catalog tab switch at $width dp',
        (tester) async {
      UserScope.instance.selectForTesting(null);
      tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const origin = '/ai/tools/recommendation';
      final router = GoRouter(initialLocation: origin, routes: userRoutes);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
      ));
      await tester.pumpAndSettle();
      expect(find.text('Tìm bài gợi ý'), findsNothing);
      final action = find.widgetWithText(FilledButton, 'Tự chọn học liệu');
      await tester.ensureVisible(action);
      final callback = tester.widget<FilledButton>(action).onPressed!;
      callback();
      callback();
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/learning');
      expect(find.byType(LearningRoadmapScreen), findsOneWidget);
      router.go(origin);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, origin);
      expect(find.byType(LearningRoadmapScreen), findsNothing);
      expect(find.byType(AiToolDetailScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Focused Agent runs canonical plan and opens its exact lesson',
      (tester) async {
    await RoadmapPreferencesService().save(
        goal: 'Xây nền tảng', minutes: 5, skills: {'grammar'});
    var catalogReads = 0;
    Map<String, Object?>? opened;
    final router = GoRouter(initialLocation: '/agent-fixture', routes: [
      GoRoute(
        path: '/agent-fixture',
        builder: (_, __) => MaterialRoadmapScreen(
          agentFocused: true,
          repository: _FocusedPlanRepo(),
          grammarCheckpointLoader: () async => null,
          planGrammarLoader: () async {
            catalogReads++;
            return const [
              StudyPlanLesson(
                  id: 'fixture-grammar',
                  title: 'Bài đã xác minh',
                  skill: 'grammar',
                  minutes: 5),
            ];
          },
        ),
      ),
      GoRoute(
        path: '/grammar/lesson',
        builder: (_, state) {
          opened = Map<String, Object?>.from(state.extra! as Map);
          return const Scaffold(body: Text('Fixture lesson route'));
        },
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.lightTheme, routerConfig: router));
    await tester.pumpAndSettle();
    expect(catalogReads, 0);
    final propose = find.text('Xem gợi ý hôm nay');
    await tester.ensureVisible(propose);
    await tester.tap(propose);
    await tester.pumpAndSettle();
    expect(catalogReads, 1);
    expect(find.text('5/5 phút đề xuất'), findsOneWidget);
    final lesson = find.text('Bài đã xác minh');
    await tester.ensureVisible(lesson);
    await tester.tap(lesson);
    await tester.pumpAndSettle();
    final payload = Map<String, Object?>.from(opened!);
    expect(payload.remove('launchLease'),
        isA<UserLease>().having((lease) => lease.isCurrent, 'current', isTrue));
    expect(payload, {'lessonId': 'fixture-grammar'});
    expect(find.text('Fixture lesson route'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.byType(MaterialRoadmapScreen), findsOneWidget);
    // No completion or time receipt was saved by this fixture lesson.
    // Back must read fresh evidence and offer the same eligible lesson,
    // without asking the learner to start the planning flow again.
    expect(catalogReads, 2);
    expect(find.text('5/5 phút đề xuất'), findsOneWidget);
    expect(find.text('Bài đã xác minh'), findsOneWidget);
    expect(find.text('Làm mới gợi ý'), findsOneWidget);
    expect(find.text('Xem gợi ý hôm nay'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
