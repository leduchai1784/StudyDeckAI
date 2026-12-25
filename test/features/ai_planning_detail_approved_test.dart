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
            findsOneWidget);
        expect(find.textContaining('chưa khả dụng'), findsOneWidget);
        expect(find.text('Hỏi AI Tutor'), findsNothing);
        expect(find.byType(FilledButton), findsOneWidget);
        final label = agent ? 'Mở lộ trình gợi ý' : 'Tự chọn học liệu';
        final action = find.widgetWithText(FilledButton, label);
        await tester.ensureVisible(action);
        await tester.pumpAndSettle();
        final callback = tester.widget<FilledButton>(action).onPressed!;
        // Two pre-frame callbacks must open one real destination.
        callback();
        callback();
        await tester.pumpAndSettle();
        expect(router.state.uri.path, agent ? '/profile/roadmap' : '/learning');
        final destination = agent
            ? find.byType(MaterialRoadmapScreen)
            : find.byType(LearningRoadmapScreen);
        expect(destination, findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();
        expect(router.state.uri.path, origin);
        expect(destination, findsNothing);
        expect(find.byType(AiToolDetailScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
