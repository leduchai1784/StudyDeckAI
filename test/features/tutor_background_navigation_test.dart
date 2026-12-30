import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tutor_chat_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/services/private_document_ai_service.dart';
import 'package:studydeck_ai/features/ai_tutor/services/private_document_lookup.dart';
import 'package:studydeck_ai/features/ai_tutor/services/tutor_request_session.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_gateway.dart';
import 'package:studydeck_ai/features/ai_tutor/services/gemini_ai_tutor_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('owner-a');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));
  Future<GoRouter> render(WidgetTester tester, TutorRequestSession session,
      {PrivateDocumentAiService? document,
      AiGateway? gateway,
      PrivateDocumentPicker? picker}) async {
    final router = GoRouter(routes: [
      GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
              body: TextButton(
                  onPressed: () => context.push('/chat'),
                  child: const Text('Open chat')))),
      GoRoute(
          path: '/chat',
          builder: (_, __) => AiTutorChatScreen(
              unifiedComposer: true,
              requestSession: session,
              documentAiService: document,
              testGateway: gateway,
              privateDocumentPicker: picker)),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    return router;
  }

  Future<void> open(WidgetTester tester) async {
    await tester.tap(find.text('Open chat'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> leave(WidgetTester tester, GoRouter router) async {
    router.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(AiTutorChatScreen), findsNothing);
  }

  for (final documentMode in [true, false]) {
    testWidgets(
        'Back and reopen retains pending and hidden completion once, document=$documentMode',
        (tester) async {
      final session = TutorRequestSession();
      addTearDown(session.dispose);
      final docDone = Completer<Map<String, dynamic>>();
      final chatDone = Completer<AiGatewayReply>();
      var calls = 0, picks = 0;
      final doc = PrivateDocumentAiService.forTesting(transport: (_, __, ___) {
        calls++;
        return docDone.future;
      });
      final gateway = AiGateway.forTesting(
          userId: () => UserScope.instance.owner,
          transport: (_, __) {
            calls++;
            return chatDone.future;
          });
      final router = await render(tester, session,
          document: doc, gateway: gateway, picker: () async {
        picks++;
        return PrivateDocumentInput('kept.txt', Uint8List.fromList([65]));
      });
      await open(tester);
      if (documentMode) {
        await tester.tap(find.byTooltip('Tải tài liệu .txt/.docx'));
        await tester.pumpAndSettle();
      }
      await tester.enterText(find.byType(TextField), 'Explain this');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('ai-chat-submit')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(calls, 1);
      await leave(tester, router);
      await open(tester);
      expect(calls, 1);
      expect(find.byType(CircularProgressIndicator), findsWidgets);
      if (documentMode) expect(find.text('kept.txt'), findsOneWidget);
      await leave(tester, router);
      if (documentMode) {
        docDone.complete({
          'text': 'Finished document fixture',
          'model': 'deepseek-flash',
          'cleanupPending': false,
          'truncated': true
        });
      } else {
        chatDone.complete(const AiGatewayReply(200, {
          'output': {'text': 'Finished ordinary fixture'}
        }));
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await open(tester);
      await tester.pump(const Duration(milliseconds: 100));
      expect(
          find.text(documentMode
              ? 'Finished document fixture'
              : 'Finished ordinary fixture'),
          findsOneWidget);
      expect(calls, 1);
      expect(picks, documentMode ? 1 : 0);
      if (documentMode) {
        expect(find.text('Câu trả lời chưa đầy đủ do đạt giới hạn độ dài.'),
            findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
  testWidgets(
      'file selection continues offscreen and old account never sees it again',
      (tester) async {
    final session = TutorRequestSession();
    addTearDown(session.dispose);
    final selected = Completer<PrivateDocumentInput?>();
    final router = await render(tester, session,
        document: PrivateDocumentAiService.forTesting(
            transport: (_, __, ___) async =>
                throw StateError('No provider call')),
        picker: () => selected.future);
    await open(tester);
    await tester.tap(find.byTooltip('Tải tài liệu .txt/.docx'));
    await tester.pump();
    await leave(tester, router);
    selected.complete(PrivateDocumentInput(
        'selected-offscreen.txt', Uint8List.fromList([65])));
    await tester.pump();
    await open(tester);
    expect(find.text('selected-offscreen.txt'), findsOneWidget);
    await leave(tester, router);
    UserScope.instance.selectForTesting('owner-b');
    await tester.pump();
    UserScope.instance.selectForTesting('owner-a');
    await tester.pump();
    await open(tester);
    expect(find.text('selected-offscreen.txt'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
      'document failure while hidden restores draft and does not resend',
      (tester) async {
    final session = TutorRequestSession();
    addTearDown(session.dispose);
    final done = Completer<Map<String, dynamic>>();
    var calls = 0;
    final router = await render(tester, session,
        document: PrivateDocumentAiService.forTesting(transport: (_, __, ___) {
          calls++;
          return done.future;
        }),
        picker: () async =>
            PrivateDocumentInput('kept.txt', Uint8List.fromList([65])));
    await open(tester);
    await tester.tap(find.byTooltip('Tải tài liệu .txt/.docx'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Keep this question');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('ai-chat-submit')));
    await tester.pump();
    await leave(tester, router);
    done.completeError(
        const PrivateDocumentAiException('Fixture service unavailable'));
    await tester.pump();
    await open(tester);
    expect(find.text('Fixture service unavailable'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Keep this question');
    expect(find.text('kept.txt'), findsOneWidget);
    expect(calls, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('reopening completed chat rereads externally cleared history',
      (tester) async {
    final session = TutorRequestSession();
    addTearDown(session.dispose);
    var calls = 0;
    final gateway = AiGateway.forTesting(
        userId: () => UserScope.instance.owner,
        transport: (_, __) async {
          calls++;
          return const AiGatewayReply(200, {
            'output': {'text': 'Reply to clear'}
          });
        });
    final router = await render(tester, session, gateway: gateway);
    await open(tester);
    await tester.enterText(find.byType(TextField), 'Explain');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('ai-chat-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Reply to clear'), findsOneWidget);
    await leave(tester, router);
    await GeminiAiTutorService.forTesting(gateway).clearHistory();
    await open(tester);
    await tester.pumpAndSettle();
    expect(find.text('Reply to clear'), findsNothing);
    expect(calls, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
