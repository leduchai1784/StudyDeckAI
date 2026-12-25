import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tutor_chat_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_gateway.dart';

void main() {
  for (final scenario in ['edited', 'cleared', 'untouched']) {
    testWidgets('Ordinary entry respects a $scenario draft during history load',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      UserScope.instance.selectForTesting('initial-draft-$scenario');
      await tester.binding.setSurfaceSize(
          Size(scenario == 'edited' ? 320 : 390, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final entered = Completer<void>();
      final release = Completer<void>();
      final holding = UserScopedStorage().run(() async {
        entered.complete();
        await release.future;
      });
      addTearDown(() {
        if (!release.isCompleted) release.complete();
      });
      await tester.pump();
      await entered.future;
      final calls = <(String, String)>[];
      final gateway = AiGateway.forTesting(
        userId: () => UserScope.instance.owner,
        transport: (operation, input) async {
          calls.add((operation, input['text'] as String));
          return const AiGatewayReply(200, {'output': {'text': 'Fixture reply'}});
        },
      );
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => AiTutorChatScreen(
            initialPrompt: 'Question from entry',
            initialMode: 'grammar',
            ragAccessCheck: () async => false,
            testGateway: gateway,
          ),
        ),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
      ));
      await tester.pump();
      final field = find.byType(TextField);
      final submit = find.byKey(const ValueKey('ai-chat-submit'));
      String draft() => tester.widget<TextField>(field).controller!.text;

      if (scenario == 'edited') {
        await tester.enterText(field, 'My revised question');
      } else if (scenario == 'cleared') {
        await tester.enterText(field, '');
      }
      await tester.pump();
      expect(calls, isEmpty);
      expect(tester.widget<IconButton>(submit).onPressed, isNull);

      release.complete();
      await holding;
      await tester.pumpAndSettle();

      if (scenario == 'untouched') {
        // Keep the existing one-time ordinary-entry submission contract.
        expect(calls, [('chat', 'Question from entry')]);
        expect(find.text('Fixture reply'), findsOneWidget);
      } else {
        expect(calls, isEmpty,
            reason: 'History completion must not send an edited-away prompt.');
        expect(draft(), scenario == 'edited' ? 'My revised question' : '');
        if (scenario == 'edited') {
          await tester.tap(submit);
          await tester.pumpAndSettle();
          expect(calls, [('chat', 'My revised question')]);
          expect(find.text('Fixture reply'), findsOneWidget);
        } else {
          expect(tester.widget<IconButton>(submit).onPressed, isNull);
        }
      }
      expect(tester.takeException(), isNull);
    });
  }
}
