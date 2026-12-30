import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_history_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tool_detail_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/widgets/ai_center_overview.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';
import 'package:studydeck_ai/features/learning/screens/learning_roadmap_screen.dart';
import 'package:studydeck_ai/shared/widgets/stitch_bento_card.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('ai-navigation-fixture');
  });

  Future<GoRouter> render(WidgetTester tester, double width) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(initialLocation: '/ai', routes: userRoutes);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: AppTheme.lightTheme,
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(width == 320 ? 1.5 : 1)),
        child: child!,
      ),
    ));
    await tester.pumpAndSettle();
    return router;
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  VoidCallback filled(WidgetTester tester, String label) =>
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, label))
          .onPressed!;

  VoidCallback tool(WidgetTester tester) => tester.widget<InkWell>(
      find.ancestor(
        of: find.text('Lộ trình học'),
        matching: find.byType(InkWell),
      )).onTap!;

  for (final width in [320.0, 390.0]) {
    for (final scenario in ['tutor', 'tools', 'history', 'detail']) {
      testWidgets('AI $scenario accepts one route at ${width.toInt()}dp',
          (tester) async {
        // The redundant signed-in catalog CTA was removed. Guests still
        // have the real catalog exit, so retain the double-callback/tab
        // reservation test against that permitted path.
        if (scenario == 'detail') {
          UserScope.instance.selectForTesting(null);
        }
        final router = await render(tester, width);
        if (scenario == 'history') {
          unawaited(router.push<void>('/ai/history'));
    await tester.pumpAndSettle();
        } else if (scenario == 'detail') {
          await tap(tester, find.text('Gợi ý bài học'));
        }

        final label = switch (scenario) {
          'tutor' => 'Mở hội thoại',
          'tools' => 'Lộ trình học',
          'history' => 'Tiếp tục hội thoại',
          _ => 'Tự chọn học liệu',
        };
        final target = find.text(label);
        await tester.ensureVisible(target);
        final open = scenario == 'tools'
            ? tool(tester)
            : filled(tester, label);
        final destination = switch (scenario) {
          'tools' => find.byType(AiToolDetailScreen),
          'detail' => find.byType(LearningRoadmapScreen),
          _ => find.byType(TextField),
        };
        final origin = switch (scenario) {
          'history' => find.byType(AiHistoryScreen),
          'detail' => find.byType(AiToolDetailScreen),
          _ => find.byType(AiCenterOverview),
        };

        // Flutter can deliver two queued accessibility/pointer callbacks
        // before the destination has rendered. No provider call is involved.
        open();
        open();
        await tester.pumpAndSettle();
        expect(destination, findsOneWidget);
        if (scenario == 'detail') {
          // Guest Recommendation switches to Học tập, a sibling shell tab; it must
          // not push a duplicate shell page. Re-enter AI as a learner would.
          expect(router.state.uri.path, '/learning');
          router.go('/ai');
          await tester.pumpAndSettle();
          expect(find.byType(AiCenterOverview), findsOneWidget);
          expect(destination, findsNothing);
          await tap(tester, find.text('Gợi ý bài học'));
          expect(origin, findsOneWidget);
          await tap(tester, target);
          expect(router.state.uri.path, '/learning');
          expect(destination, findsOneWidget);
          router.go('/ai');
          await tester.pumpAndSettle();
          expect(find.byType(AiCenterOverview), findsOneWidget);
          expect(destination, findsNothing);
          expect(tester.takeException(), isNull);
          return;
        }
        router.pop();
        await tester.pumpAndSettle();
        expect(destination, findsNothing,
            reason: 'One Back should return from one accepted route.');
        expect(origin, findsOneWidget);

        await tap(tester, target);
        expect(destination, findsOneWidget,
            reason: 'A later deliberate navigation must still work.');
        router.pop();
        await tester.pumpAndSettle();
        expect(origin, findsOneWidget);
        expect(destination, findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('Overview reserves the first of two different destinations',
      (tester) async {
    final router = await render(tester, 390);
    final openTutor = filled(tester, 'Mở hội thoại');
    final openAgent = tool(tester);
    openTutor();
    openAgent();
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byType(AiToolDetailScreen), findsNothing);
    expect(find.byType(AiHistoryScreen), findsNothing);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.byType(AiCenterOverview), findsOneWidget);
    await tap(tester, find.text('Lộ trình học'));
    expect(find.byType(AiToolDetailScreen), findsOneWidget);
  });

  testWidgets('Agent entry reserves the actual focused roadmap',
      (tester) async {
    final router = await render(tester, 390);
    final openAgent = tool(tester);
    openAgent();
    openAgent();
    await tester.pumpAndSettle();
    final focused = find.byType(MaterialRoadmapScreen);
    expect(focused, findsOneWidget);
    expect(tester.widget<MaterialRoadmapScreen>(focused).agentFocused, isTrue);
    expect(find.widgetWithText(StitchBentoCard, 'Hỏi AI Tutor'), findsNothing);
    expect(find.text('Xem gợi ý hôm nay'), findsOneWidget);
    expect(find.text('Xem tính năng lộ trình AI'), findsNothing);
    router.pop();
    await tester.pumpAndSettle();
    expect(focused, findsNothing);
    expect(find.byType(AiCenterOverview), findsOneWidget);
    await tap(tester, find.text('Lộ trình học'));
    expect(focused, findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.byType(AiCenterOverview), findsOneWidget);
  });

  testWidgets('Expired history callback cannot open another account chat',
      (tester) async {
    final router = await render(tester, 390);
    unawaited(router.push<void>('/ai/history'));
    await tester.pumpAndSettle();
    final stale = filled(tester, 'Tiếp tục hội thoại');
    UserScope.instance.selectForTesting('ai-navigation-new-owner');
    await tester.pumpAndSettle();
    stale();
    await tester.pumpAndSettle();
    expect(find.byType(AiHistoryScreen), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tap(tester, find.text('Tiếp tục hội thoại'));
    expect(find.byType(TextField), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.byType(AiHistoryScreen), findsOneWidget);
  });
}
