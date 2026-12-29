import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tutor_chat_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_error.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_gateway.dart';

void main() {
  const key = 'studydeck_ai_tutor_chat_history_v1';
  final invalid = jsonEncode([
    {
      'id': 'previous',
      'text': 'A valid saved row',
      'isUser': true,
      'timestamp': '2026-12-25T01:00:00Z',
    },
    {'id': 'invalid', 'text': 5, 'isUser': true},
  ]);
  final recovered = jsonEncode([
    {
      'id': 'recovered',
      'text': 'Recovered question',
      'isUser': true,
      'timestamp': '2026-12-25T01:00:00Z',
    },
  ]);

  Future<void> render(WidgetTester tester, AiGateway gateway, double width) async {
    await tester.binding.setSurfaceSize(Size(width, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => AiTutorChatScreen(
          ragAccessCheck: () async => false,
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
  }

  for (final width in [320.0, 390.0]) {
    for (final repair in [true, false]) {
      testWidgets('A late corrupt history permits only explicit recovery '
          '(repair=$repair, ${width.toInt()}dp)', (tester) async {
        SharedPreferences.setMockInitialValues({});
        UserScope.instance.selectForTesting('late-history-$width-$repair');
        final storage = UserScopedStorage();
        Future<void> write(String raw) async {
          await storage.run(() async => (await storage.open()).setString(key, raw));
        }
        Future<String?> read() =>
            storage.run(() async => (await storage.open()).getString(key));
        final calls = <Map<String, dynamic>>[];
        final gateway = AiGateway.forTesting(
          userId: () => UserScope.instance.owner,
          transport: (_, input) async {
            calls.add(input);
            return const AiGatewayReply(200, {'output': {'text': 'Fixture reply'}});
          },
        );
        await render(tester, gateway, width);
        expect(find.text('Bạn muốn hỏi gì?'), findsOneWidget);
        final field = find.byType(TextField);
        final send = find.byKey(const ValueKey('ai-chat-submit'));
        String draft() => tester.widget<TextField>(field).controller!.text;

        // A different local writer can damage the owner-scoped JSON after
        // the initial read. A send must not replace it or hide recovery.
        await write(invalid);
        await tester.enterText(field, 'Keep my draft');
        await tester.pump();
        await tester.tap(send);
        await tester.pumpAndSettle();
        expect(calls, isEmpty);
        expect(await read(), invalid);
        expect(draft(), 'Keep my draft');
        expect(find.text(const AiHistoryReadException().message), findsOneWidget);
        expect(tester.widget<IconButton>(send).onPressed, isNull,
            reason: 'A discovered corrupt history must disable send.');

        if (repair) {
          final retry = find.text('Thử lại');
          await tester.ensureVisible(retry);
          await tester.tap(retry);
          await tester.pumpAndSettle();
          expect(await read(), invalid);
          expect(calls, isEmpty);
          expect(tester.widget<IconButton>(send).onPressed, isNull);
          expect(draft(), 'Keep my draft');

          await write(recovered);
          await tester.tap(retry);
          await tester.pumpAndSettle();
          expect(calls, isEmpty,
              reason: 'Recovering history is not consent to send the draft.');
          expect(find.text('Recovered question'), findsOneWidget);
          expect(draft(), 'Keep my draft');
        } else {
          // The prior screen cache was empty. That must not turn a request
          // to clear corrupt storage into a silent deletion of the draft.
          await tester.tap(find.byTooltip('Xóa lịch sử hội thoại'));
          await tester.pumpAndSettle();
          expect(find.text('Xóa toàn bộ lịch sử hội thoại?'), findsOneWidget);
          await tester.tap(find.text('Huỷ'));
          await tester.pumpAndSettle();
          expect(await read(), invalid);
          expect(draft(), 'Keep my draft');
          await tester.tap(find.byTooltip('Xóa lịch sử hội thoại'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Xóa lịch sử'));
          await tester.pumpAndSettle();
          expect(await read(), isNull);
          expect(draft(), 'Keep my draft');
        }

        expect(tester.widget<IconButton>(send).onPressed, isNotNull);
        await tester.tap(send);
        await tester.pumpAndSettle();
        expect(calls, hasLength(1));
        expect(calls.single['text'], 'Keep my draft');
        expect(calls.single['history'], repair
            ? [{'role': 'user', 'text': 'Recovered question'}]
            : []);
        expect(find.text('Fixture reply'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Explicit healthy history deletion preserves draft and other owner at $width',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final owner = 'delete-history-$width';
      final other = '$owner-other';
      Future<void> seed(String id, String raw) async {
        UserScope.instance.selectForTesting(id);
        final storage = UserScopedStorage();
        await storage.run(() async => (await storage.open()).setString(key, raw));
      }
      await seed(other, recovered);
      final first = recovered.replaceAll('Recovered question', 'Original history');
      await seed(owner, first);
      final storage = UserScopedStorage();
      Future<String?> read() =>
          storage.run(() async => (await storage.open()).getString(key));
      var calls = 0;
      final gateway = AiGateway.forTesting(
        userId: () => UserScope.instance.owner,
        transport: (_, __) async {
          calls++;
          return const AiGatewayReply(500, {});
        },
      );
      await render(tester, gateway, width);
      final field = find.byType(TextField);
      final delete = find.byWidgetPredicate((widget) =>
          widget is IconButton && widget.tooltip == 'Xóa lịch sử hội thoại');
      await tester.enterText(field, 'Preserve draft');
      await tester.pumpAndSettle();
      expect(find.text('Original history'), findsOneWidget);
      await tester.tap(delete);
      await tester.pumpAndSettle();
      expect(find.text('Xóa toàn bộ lịch sử hội thoại?'), findsOneWidget);
      expect(find.textContaining('Không thể hoàn tác'), findsOneWidget);
      await tester.tap(find.text('Huỷ'));
      await tester.pumpAndSettle();
      expect(await read(), first);
      expect(tester.widget<TextField>(field).controller!.text, 'Preserve draft');
      await tester.tap(delete);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xóa lịch sử'));
      await tester.pumpAndSettle();
      expect(await read(), isNull);
      expect(tester.widget<IconButton>(delete).onPressed, isNull);
      expect(tester.widget<TextField>(field).controller!.text, 'Preserve draft');
      expect(find.text('Original history'), findsNothing);
      expect(calls, 0);
      UserScope.instance.selectForTesting(other);
      await tester.pumpAndSettle();
      final otherStorage = UserScopedStorage();
      expect(await otherStorage.run(
          () async => (await otherStorage.open()).getString(key)), recovered);
      expect(find.text('Recovered question'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('History corruption between load and snapshot also blocks send',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('late-history-snapshot');
    final storage = UserScopedStorage();
    var calls = 0;
    final gateway = AiGateway.forTesting(
      userId: () => UserScope.instance.owner,
      transport: (_, __) async {
        calls++;
        return const AiGatewayReply(200, {'output': {'text': 'Unexpected'}});
      },
    );
    await render(tester, gateway, 390);
    final entered = Completer<void>();
    final release = Completer<void>();
    final holding = storage.run(() async {
      entered.complete();
      await release.future;
    });
    addTearDown(() {
      if (!release.isCompleted) release.complete();
    });
    await tester.pump();
    await entered.future;
    final field = find.byType(TextField);
    final send = find.byKey(const ValueKey('ai-chat-submit'));
    await tester.enterText(field, 'Snapshot draft');
    await tester.pump();
    await tester.tap(send);
    await tester.pump();

    // Queue a corrupting write after the service load, but before the fresh
    // send snapshot. The gateway must still never see this prompt.
    final writing = storage.run(
        () async => (await storage.open()).setString(key, invalid));
    release.complete();
    await holding;
    await writing;
    await tester.pumpAndSettle();
    expect(calls, 0);
    expect(await storage.run(() async => (await storage.open()).getString(key)),
        invalid);
    expect(tester.widget<TextField>(field).controller!.text, 'Snapshot draft');
    expect(find.text(const AiHistoryReadException().message), findsOneWidget);
    expect(tester.widget<IconButton>(send).onPressed, isNull);
    expect(tester.takeException(), isNull);
  });
}
