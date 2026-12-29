import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_history_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tutor_chat_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_gateway.dart';
import 'package:studydeck_ai/features/ai_tutor/services/gemini_ai_tutor_service.dart';
import 'package:studydeck_ai/features/ai_tutor/widgets/ai_center_overview.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    testWidgets('Guest Tutor waits for an authenticated owner at $width dp',
        (tester) async {
      tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final scope = UserScope.instance;
      scope.selectForTesting(null);
      addTearDown(() => scope.selectForTesting(null));
      var calls = 0;
      final gateway = AiGateway.forTesting(
        userId: () => scope.owner,
        transport: (operation, input) async {
          calls++;
          expect(operation, 'chat');
          expect(input['text'], 'New owner question');
          return const AiGatewayReply(200, {'output': {'text': 'Owner reply'}});
        },
      );
      final router = GoRouter(initialLocation: '/ai', routes: [
        GoRoute(
          path: '/ai',
          builder: (_, __) => const AiCenterOverview(),
        ),
        GoRoute(
          path: '/ai/history',
          builder: (_, __) => const AiHistoryScreen(),
        ),
        GoRoute(
          path: '/ai-tutor/chat',
          builder: (_, __) => AiTutorChatScreen(
            initialPrompt: 'Guest entry draft',
            unifiedComposer: true,
            testGateway: gateway,
          ),
        ),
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
      expect(find.text('Đăng nhập để hỏi AI Tutor.'), findsOneWidget);
      expect(find.byTooltip('Lịch sử hội thoại'), findsNothing);
      unawaited(router.push<void>('/ai/history'));
      await tester.pumpAndSettle();
      expect(find.text('Đăng nhập để xem lịch sử hội thoại của bạn.'),
          findsOneWidget);
      expect(find.text('Chưa có tin nhắn đã lưu'), findsNothing);
      expect(find.text('Tiếp tục hội thoại'), findsNothing);
      router.pop();
      await tester.pumpAndSettle();

      final open = find.text('Mở hội thoại');
      await tester.ensureVisible(open);
      await tester.tap(open);
      await tester.pumpAndSettle();
      final field = find.byType(TextField);
      final send = find.byKey(const ValueKey('ai-chat-submit'));
      final guestNotice = find.text('Đăng nhập để gửi câu hỏi cho AI Tutor.');
      expect(guestNotice, findsOneWidget);
      expect(tester.widget<TextField>(field).enabled, isFalse);
      expect(tester.widget<TextField>(field).controller!.text, 'Guest entry draft');
      expect(tester.widget<IconButton>(send).onPressed, isNull);
      final attachment = find.byKey(const ValueKey('ai-tutor-attachment'));
      expect(tester.widget<IconButton>(attachment).onPressed, isNull);
      for (final chip in tester.widgetList<ActionChip>(find.byType(ActionChip))) {
        expect(chip.onPressed, isNull);
      }
      expect(calls, 0);
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);

      // The old entry draft must not be auto-sent under a different owner.
      scope.selectForTesting('guest-fixture-first');
      await tester.pumpAndSettle();
      expect(guestNotice, findsNothing);
      expect(tester.widget<TextField>(field).enabled, isTrue);
      expect(tester.widget<IconButton>(attachment).onPressed, isNotNull);
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      await tester.enterText(field, 'First owner draft');
      await tester.pump();
      final stale = tester.widget<IconButton>(send).onPressed!;
      scope.selectForTesting(null);
      stale();
      await tester.pumpAndSettle();
      expect(calls, 0);
      expect(guestNotice, findsOneWidget);
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      expect(tester.widget<IconButton>(send).onPressed, isNull);

      scope.selectForTesting('guest-fixture-second');
      await tester.pumpAndSettle();
      await tester.enterText(field, 'New owner question');
      await tester.pump();
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(calls, 1);
      final current = GeminiAiTutorService.forTesting(gateway);
      await current.loadHistory();
      expect(current.messages.map((m) => m.text),
          ['New owner question', 'Owner reply']);
      scope.selectForTesting('guest-fixture-first');
      await tester.pumpAndSettle();
      final first = GeminiAiTutorService.forTesting(gateway);
      await first.loadHistory();
      expect(first.messages, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }
}
