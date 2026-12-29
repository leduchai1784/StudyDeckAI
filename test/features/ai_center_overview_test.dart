import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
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
  tearDown(() => UserScope.instance.selectForTesting(null));

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('Three clear AI entries and single Tutor route at $width dark=$dark 150%',
          (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
        addTearDown(tester.view.reset);
        final shotKey = GlobalKey();
        Future<void> capture(String state) async {
          final dir = Platform.environment['AI_UNIFIED_CAPTURE_DIR'];
          if (dir == null) return;
          await tester.runAsync(() async {
            final layer = shotKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
            final image = await layer.toImage(pixelRatio: 2);
            final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
            await File('$dir/${width.toInt()}-${dark ? 'dark' : 'light'}-$state.png')
                .writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
        var sourceChecks = 0;
        final router = GoRouter(initialLocation: '/overview-fixture', routes: [
          GoRoute(
            path: '/overview-fixture',
            builder: (_, __) => AiCenterOverview(ragAccessCheck: () async {
              sourceChecks++;
              return true;
            }),
          ),
          ...userRoutes,
        ]);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => RepaintBoundary(key: shotKey, child: MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          )),
        ));
        await tester.pumpAndSettle();
        expect(find.text('Trợ lý học tập'), findsOneWidget);
        expect(find.text('Hỏi đáp tiếng Anh và học liệu'), findsOneWidget);
        expect(find.byTooltip('Lịch sử hội thoại'), findsNothing);
        expect(find.byKey(const ValueKey('ai-overview-rag')), findsNothing);
        expect(find.byKey(const ValueKey('ai-overview-local-lookup')), findsNothing);
        expect(find.text('Kiểm tra lại quyền học liệu'), findsNothing);
        expect(find.text('AI Recommendation'), findsNothing);
        expect(find.text('AI Learning Agent'), findsNothing);
        expect(find.text('Theo thời gian học mỗi ngày'), findsOneWidget);
        expect(find.text('Theo mục tiêu và tiến độ học'), findsOneWidget);
        expect(find.text('Chưa xếp hạng cá nhân'), findsNothing);
        expect(sourceChecks, 0);
        await capture('overview');
        final hero = find.byKey(const ValueKey('ai-overview-hero'));
        final agent = find.byKey(const ValueKey('ai-overview-agent'));
        final recommendation = find.byKey(const ValueKey('ai-overview-recommendation'));
        for (final card in [hero, agent, recommendation]) {
          final surfaces = tester.widgetList<DecoratedBox>(find.ancestor(
            of: card, matching: find.byType(DecoratedBox),
          ));
          expect(surfaces.any((surface) {
            final decoration = surface.decoration;
            return decoration is BoxDecoration &&
                decoration.boxShadow?.any((shadow) => shadow.offset.dy > 0) == true;
          }), isTrue);
        }
        expect(tester.getSize(hero).height, greaterThanOrEqualTo(224));
        expect(tester.getSize(agent).height, greaterThanOrEqualTo(128));
        expect(tester.getSize(agent).width, closeTo(tester.getSize(recommendation).width, .1));
        expect(tester.getSize(agent).height, closeTo(tester.getSize(recommendation).height, .1));
        expect(tester.getBottomLeft(agent).dy, lessThan(tester.getTopLeft(recommendation).dy));
        final semantics = tester.ensureSemantics();
        try {
          for (final label in ['Lộ trình học', 'Gợi ý bài học']) {
            await tester.ensureVisible(find.text(label));
            await tester.pumpAndSettle();
            final nodes = find.semantics.byLabel(RegExp(label)).evaluate();
            expect(nodes, hasLength(1));
            expect(nodes.single.flagsCollection.isButton, isTrue);
            tester.semantics.tap(find.semantics.byLabel(RegExp(label)));
            await tester.pumpAndSettle();
            expect(tester.widget<AiToolDetailScreen>(find.byType(AiToolDetailScreen)).tool,
                label == 'Lộ trình học' ? AiTool.agent : AiTool.recommendation);
            router.pop();
            await tester.pumpAndSettle();
          }
        } finally {
          semantics.dispose();
        }
        await tester.ensureVisible(find.text('Mở hội thoại'));
        await tester.tap(find.text('Mở hội thoại'));
        await tester.pumpAndSettle();
        final screen = tester.widget<AiTutorChatScreen>(find.byType(AiTutorChatScreen));
        expect(screen.unifiedComposer, isTrue);
        final appBar = tester.widget<AppBar>(find.byType(AppBar));
        expect(appBar.bottom, isNull);
        expect((appBar.shape as Border).bottom, BorderSide.none);
        expect(screen.initialMode, isNull);
        expect(find.byKey(const ValueKey('ai-tutor-mode-materials')), findsNothing);
        expect(find.byTooltip('Lịch sử hội thoại'), findsOneWidget);
        expect(find.byType(TextField), findsOneWidget);
        expect(find.byTooltip('Tra cứu học liệu (không gọi AI)'), findsNothing);
        await capture('tutor');
        router.pop();
        await tester.pumpAndSettle();
        expect(find.byType(AiCenterOverview), findsOneWidget);
        expect(sourceChecks, 0);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('Overview stale Tutor callback cannot open another account', (tester) async {
    final router = GoRouter(initialLocation: '/overview-fixture', routes: [
      GoRoute(path: '/overview-fixture', builder: (_, __) => const AiCenterOverview()),
      ...userRoutes,
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    final cta = find.widgetWithText(FilledButton, 'Mở hội thoại');
    final open = tester.widget<FilledButton>(cta).onPressed!;
    UserScope.instance.selectForTesting('ai-overview-new');
    await tester.pumpAndSettle();
    open();
    await tester.pumpAndSettle();
    expect(find.byType(AiTutorChatScreen), findsNothing);
    await tester.ensureVisible(cta);
    await tester.tap(cta);
    await tester.pumpAndSettle();
    expect(find.byType(AiTutorChatScreen), findsOneWidget);
  });
}
