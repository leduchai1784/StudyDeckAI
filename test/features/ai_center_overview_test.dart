import 'dart:async';
import 'dart:ui' show SemanticsAction, Tristate;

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
      Future<bool> Function()? check,
      {bool dark = false, double? scale}) async {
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
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale ?? (width == 320 ? 1.5 : 1)),
        ),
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
    for (final dark in [false, true]) {
      testWidgets('Production Tutor exposes no bundled lesson source $width dark=$dark',
          (tester) async {
        final router = await render(tester, width, null, dark: dark, scale: 1.5);
        expect(find.byKey(const ValueKey('ai-overview-local-lookup')), findsNothing);
        expect(find.text('Kiểm tra lại quyền học liệu'), findsNothing);
        expect(tester.widget<InkWell>(ragTap()).onTap, isNull);
        await tester.ensureVisible(find.text('Mở hội thoại'));
        await tester.tap(find.text('Mở hội thoại'));
        await tester.pumpAndSettle();
        expect(find.byType(AiTutorChatScreen), findsOneWidget);
        expect(find.byTooltip('Tra cứu học liệu (không gọi AI)'), findsNothing);
        expect(find.byTooltip('Kiểm tra quyền'), findsNothing);
        final materials = find.byKey(const ValueKey('ai-tutor-mode-materials'));
        expect(tester.widget<OutlinedButton>(materials).onPressed, isNull);
        router.pop();
        await tester.pumpAndSettle();
        router.push<void>('/ai-tutor/chat',
            extra: const {'initialMode': 'studydeck_materials'});
        await tester.pumpAndSettle();
        expect(tester.widget<OutlinedButton>(materials).onPressed, isNull);
        expect(find.text('Học liệu chưa khả dụng. Bản nháp vẫn được giữ.'),
            findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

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
      // One discoverable button for each card, not nested duplicates.
      final semantics = tester.ensureSemantics();
      try {
        for (final label in ['Lộ trình học', 'Gợi ý bài học']) {
          await tester.ensureVisible(find.text(label));
          await tester.pumpAndSettle();
          final nodes = find.semantics.byLabel(RegExp(label)).evaluate();
          expect(nodes, hasLength(1));
          final node = nodes.single;
          expect(node.flagsCollection.isButton, isTrue);
          expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
          tester.semantics.tap(find.semantics.byLabel(RegExp(label)));
          await tester.pumpAndSettle();
          expect(tester.widget<AiToolDetailScreen>(
              find.byType(AiToolDetailScreen)).tool,
              label == 'Lộ trình học' ? AiTool.agent : AiTool.recommendation);
          router.pop();
          await tester.pumpAndSettle();
        }
      } finally {
        semantics.dispose();
      }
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

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('Independent Tutor semantics at ${width}dp dark=$dark 150%',
          (tester) async {
        final handle = tester.ensureSemantics();
        try {
          final pending = Completer<bool>();
          var checks = 0;
          final router = await render(tester, width, () {
            checks++;
            return checks == 2 ? pending.future : Future.value(false);
          }, dark: dark, scale: 1.5);

          const ordinary = 'Mở hội thoại';
          const retry = 'Kiểm tra lại quyền học liệu';
          const materials = 'Hỏi theo học liệu';
          final rag = find.semantics.byLabel(RegExp(materials));
          final chat = find.semantics.byLabel(ordinary);
          final retryButton = find.semantics.byLabel(retry);

          void verify(String status, {bool granted = false, bool denied = false}) {
            final node = rag.evaluate().single;
            // The hero title must not inherit the materials button state.
            expect(node.label, isNot(contains('AI Tutor')));
            for (final label in [materials, 'RAG Tutor', status]) {
              expect(label.allMatches(node.label).length, 1);
            }
            expect(node.flagsCollection.isButton, isTrue);
            expect(node.flagsCollection.isEnabled,
                granted ? Tristate.isTrue : Tristate.isFalse);
            expect(node.getSemanticsData().hasAction(SemanticsAction.tap),
                granted);
            expect(retryButton.evaluate().length, denied ? 1 : 0);
            for (final action in [chat, if (denied) retryButton]) {
              final button = action.evaluate().single;
              expect(button.id, isNot(node.id));
              expect(button.flagsCollection.isButton, isTrue);
              expect(button.flagsCollection.isEnabled, Tristate.isTrue);
              expect(button.getSemanticsData().hasAction(SemanticsAction.tap),
                  isTrue);
              for (var parent = button.parent;
                  parent != null;
                  parent = parent.parent) {
                expect(parent.flagsCollection.isEnabled, isNot(Tristate.isFalse));
              }
            }
          }

          // Keep both adjacent buttons inside the semantics viewport.
          await Scrollable.ensureVisible(
            tester.element(find.byKey(const ValueKey('ai-overview-rag'))),
            alignment: 0.5,
          );
          await tester.pumpAndSettle();
          verify('Chưa khả dụng', denied: true);
          tester.semantics.tap(chat);
          await tester.pumpAndSettle();
          final screen = find.byType(AiTutorChatScreen);
          expect(tester.widget<AiTutorChatScreen>(screen).initialMode, isNull);
          router.pop();
          await tester.pumpAndSettle();
          expect(checks, 1);
          tester.semantics.tap(retryButton);
          await tester.pumpAndSettle();
          expect(checks, 2);
          verify('Đang kiểm tra…');
          pending.complete(true);
          await tester.pumpAndSettle();
          verify('Có quyền truy cập', granted: true);
          tester.semantics.tap(rag);
          await tester.pumpAndSettle();
          expect(tester.widget<AiTutorChatScreen>(screen).initialMode,
              'studydeck_materials');
          router.pop();
          await tester.pumpAndSettle();
          expect(checks, 3);
          verify('Chưa khả dụng', denied: true);
          expect(tester.takeException(), isNull);
        } finally {
          handle.dispose();
        }
      });
    }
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
    // Even before owner changes, an old granted callback is no longer the
    // current capability result after the route-return check denied access.
    open();
    await tester.pumpAndSettle();
    expect(find.byType(AiTutorChatScreen), findsNothing);
    UserScope.instance.selectForTesting('ai-overview-b');
    await tester.pumpAndSettle();
    open();
    await tester.pumpAndSettle();
    expect(find.byType(AiTutorChatScreen), findsNothing);
    expect(tester.widget<InkWell>(ragTap()).onTap, isNull);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('RAG metadata retry is explicit, guarded and current at $width',
        (tester) async {
      final pending = Completer<bool>();
      var checks = 0;
      await render(tester, width, () {
        checks++;
        return switch (checks) {
          1 => Future<bool>.error(StateError('fixture unavailable')),
          2 => pending.future,
          3 => Future.value(false),
          _ => Future.value(true),
        };
      });
      expect(checks, 1);
      expect(find.text('Chưa khả dụng'), findsOneWidget);
      final retry = find.widgetWithText(TextButton, 'Kiểm tra lại quyền học liệu');
      await tester.ensureVisible(retry);
      final stale = tester.widget<TextButton>(retry).onPressed!;
      stale();
      stale();
      await tester.pump();
      expect(checks, 2);
      expect(find.text('Đang kiểm tra…'), findsOneWidget);
      expect(tester.widget<InkWell>(ragTap()).onTap, isNull);

      // The previous owner has an in-flight positive result. Only the new
      // owner's fresh explicitly checked capability can restore access.
      UserScope.instance.selectForTesting('ai-overview-new');
      await tester.pumpAndSettle();
      expect(checks, 3);
      pending.complete(true);
      await tester.pumpAndSettle();
      expect(find.text('Chưa khả dụng'), findsOneWidget);
      stale();
      await tester.pumpAndSettle();
      expect(checks, 3);
      expect(tester.widget<InkWell>(ragTap()).onTap, isNull);

      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(checks, 4);
      expect(find.text('Có quyền truy cập'), findsOneWidget);
      expect(retry, findsNothing);
      expect(tester.widget<InkWell>(ragTap()).onTap, isNotNull);
      expect(find.byType(AiTutorChatScreen), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('unsupported origin never offers metadata retry to bypass gate',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AiCenterOverview()));
    await tester.pumpAndSettle();
    expect(find.text('Chưa khả dụng'), findsOneWidget);
    expect(find.text('Kiểm tra lại quyền học liệu'), findsNothing);
    expect(tester.widget<InkWell>(ragTap()).onTap, isNull);
  });
}
