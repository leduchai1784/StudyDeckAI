import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tutor_chat_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_gateway.dart';
import 'package:studydeck_ai/features/ai_tutor/services/gemini_ai_tutor_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final retry = find.text('Thử lại');
  final input = find.byType(TextField);
  final submit = find.byKey(const ValueKey('ai-chat-submit'));

  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
      for (final scenario in ['rapid retry', 'expired retry']) {
        testWidgets('Tutor $scenario $width dp $brightness', (tester) async {
          SharedPreferences.setMockInitialValues({});
          UserScope.instance.selectForTesting('retry-a');
          addTearDown(() => UserScope.instance.selectForTesting(null));
          await tester.binding.setSurfaceSize(Size(width, 844));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final calls = <(String?, String)>[];
          final responses = <Completer<AiGatewayReply>>[];
          final gateway = AiGateway.forTesting(
            userId: () => UserScope.instance.owner,
            transport: (_, input) {
              calls.add((UserScope.instance.owner, input['text'] as String));
              final response = Completer<AiGatewayReply>();
              responses.add(response);
              return response.future;
            },
          );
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
            routerConfig: router,
            theme: brightness == Brightness.dark
                ? AppTheme.darkTheme
                : AppTheme.lightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
          ));
          await tester.pumpAndSettle();

          Future<void> settlePending() async {
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 350));
          }

          Future<void> failedQuestion(String question) async {
            await tester.enterText(input, question);
            await tester.pump();
            await tester.tap(submit);
            await settlePending();
            expect(calls.last, (UserScope.instance.owner, question));
            responses.last.completeError(StateError('Offline fixture'));
            await tester.pumpAndSettle();
            expect(retry, findsOneWidget);
          }

          String draft() => tester.widget<TextField>(input).controller!.text;
          VoidCallback retryAction() => tester
              .widget<TextButton>(find.widgetWithText(TextButton, 'Thử lại'))
              .onPressed!;

          await failedQuestion('Question A');
          if (scenario == 'rapid retry') {
            await tester.enterText(input, 'Newer draft');
            await tester.pumpAndSettle();
            await tester.ensureVisible(retry);

            // Two taps before a frame rebuild use the same rendered button.
            // The first request clears the failure; the second must be inert.
            await tester.tap(retry);
            await tester.tap(retry);
            await settlePending();
            expect(tester.takeException(), isNull);
            expect(calls, [('retry-a', 'Question A'), ('retry-a', 'Question A')]);
            expect(draft(), 'Newer draft');
          } else {
            final expiredAction = retryAction();
            UserScope.instance.selectForTesting('retry-b');
            await tester.pumpAndSettle();
            await failedQuestion('Question B');

            // A callback from the old render must not submit a different
            // owner's newly failed question, even if that owner can retry.
            expiredAction();
            await tester.pump();
            expect(calls, [('retry-a', 'Question A'), ('retry-b', 'Question B')]);
            expect(retry, findsOneWidget);
            await tester.tap(retry);
            await settlePending();
            expect(calls.last, ('retry-b', 'Question B'));
            expect(calls, hasLength(3));
          }

          responses.last.complete(const AiGatewayReply(200, {
            'output': {'text': 'Successful fixture answer'}
          }));
          await tester.pumpAndSettle();
          expect(find.text('Successful fixture answer'), findsOneWidget);
          expect(retry, findsNothing);
          final service = GeminiAiTutorService.forTesting(gateway);
          await service.loadHistory();
          expect(service.messages.map((message) => message.text), [
            scenario == 'rapid retry' ? 'Question A' : 'Question B',
            'Successful fixture answer'
          ]);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        });
      }
    }
  }
}
