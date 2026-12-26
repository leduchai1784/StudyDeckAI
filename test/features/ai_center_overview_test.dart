import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tool_detail_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tutor_chat_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/widgets/ai_center_overview.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('ai-overview-a');
  });

  Future<GoRouter> render(WidgetTester tester, double width,
      Future<bool> Function() check) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
    addTearDown(tester.view.reset);
    final router = GoRouter(initialLocation: '/overview-fixture', routes: [
      GoRoute(
        path: '/overview-fixture',
        builder: (_, __) => AiCenterOverview(ragAccessCheck: check),
      ),
      ...userRoutes,
    ]);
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

  Finder ragTap() => find.descendant(
        of: find.byKey(const ValueKey('ai-overview-rag')),
        matching: find.byType(InkWell),
      );

  for (final width in [320.0, 390.0]) {
    testWidgets('AI overview concise cards and real tool routes at $width',
        (tester) async {
      final router = await render(tester, width, () async => false);
      expect(find.text('StudyDeck AI'), findsOneWidget);
      expect(find.byTooltip('Lịch sử hội thoại'), findsOneWidget);
      expect(find.text('Hỏi đáp tiếng Anh'), findsOneWidget);
      expect(find.text('Mở hội thoại'), findsOneWidget);
      expect(find.descendant(
          of: find.byKey(const ValueKey('ai-overview-hero')),
          matching: find.byKey(const ValueKey('ai-overview-rag'))), findsOneWidget);
      expect(find.text('Hỏi theo học liệu'), findsOneWidget);
      expect(find.text('Chưa khả dụng'), findsOneWidget);
      expect(tester.widget<InkWell>(ragTap()).onTap, isNull);
      expect(find.text('Lộ trình học'), findsOneWidget);
      expect(find.text('Theo quy tắc'), findsOneWidget);
      expect(find.text('Gợi ý bài học'), findsOneWidget);
      expect(find.text('Chưa xếp hạng cá nhân'), findsOneWidget);
      expect(find.text('Luyện viết'), findsNothing);
      expect(find.text('Luyện nói'), findsNothing);
      final agent = find.byKey(const ValueKey('ai-overview-agent'));
      final recommendation =
          find.byKey(const ValueKey('ai-overview-recommendation'));
      expect(tester.getSize(agent).width,
          closeTo(tester.getSize(recommendation).width, 0.1));
      expect(tester.getSize(agent).height,
          closeTo(tester.getSize(recommendation).height, 0.1));
      expect(tester.getBottomLeft(agent).dy,
          lessThan(tester.getTopLeft(recommendation).dy));
      expect(tester.getTopLeft(agent).dx,
          closeTo(tester.getTopLeft(recommendation).dx, 0.1));
      await tester.ensureVisible(find.text('Gợi ý bài học'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gợi ý bài học'));
      await tester.pumpAndSettle();
      expect(tester.widget<AiToolDetailScreen>(
          find.byType(AiToolDetailScreen)).tool, AiTool.recommendation);
      router.pop();
      await tester.pumpAndSettle();
      expect(find.byType(AiCenterOverview), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('RAG checks capability, opens actual materials mode, and expires',
      (tester) async {
    final pending = Completer<bool>();
    var checks = 0;
    final router = await render(tester, 390, () {
      checks++;
      return checks == 1 ? pending.future : Future.value(false);
    });
    expect(find.text('Đang kiểm tra…'), findsOneWidget);
    expect(tester.widget<InkWell>(ragTap()).onTap, isNull);
    pending.complete(true);
    await tester.pumpAndSettle();
    expect(find.text('Có quyền truy cập'), findsOneWidget);
    final open = tester.widget<InkWell>(ragTap()).onTap!;
    open();
    open();
    await tester.pumpAndSettle();
    expect(tester.widget<AiTutorChatScreen>(
        find.byType(AiTutorChatScreen)).initialMode, 'studydeck_materials');
    router.pop();
    await tester.pumpAndSettle();
    expect(find.byType(AiCenterOverview), findsOneWidget);
    expect(find.text('Chưa khả dụng'), findsOneWidget);
    UserScope.instance.selectForTesting('ai-overview-b');
    await tester.pumpAndSettle();
    open();
    await tester.pumpAndSettle();
    expect(find.byType(AiTutorChatScreen), findsNothing);
    expect(tester.widget<InkWell>(ragTap()).onTap, isNull);
    expect(tester.takeException(), isNull);
  });
}
