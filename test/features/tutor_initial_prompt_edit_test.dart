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
import 'package:studydeck_ai/features/ai_tutor/services/ai_error.dart';

void main() {
  for (final scenario in ['edited', 'cleared', 'restored', 'untouched']) {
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
      } else if (scenario == 'restored') {
        await tester.enterText(field, 'Temporary edit');
        await tester.enterText(field, 'Question from entry');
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
        final expectedDraft = switch (scenario) {
          'edited' => 'My revised question',
          'restored' => 'Question from entry',
          _ => '',
        };
        expect(draft(), expectedDraft);
        if (expectedDraft.isNotEmpty) {
          await tester.tap(submit);
          await tester.pumpAndSettle();
          expect(calls, [('chat', expectedDraft)]);
          expect(find.text('Fixture reply'), findsOneWidget);
        } else {
          expect(tester.widget<IconButton>(submit).onPressed, isNull);
        }
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Recovering corrupt history never auto-sends the entry draft',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('initial-recovery');
    const key = 'studydeck_ai_tutor_chat_history_v1';
    final storage = UserScopedStorage();
    await storage.run(() async => (await storage.open()).setString(key, '{bad'));
    final calls = <String>[];
    final gateway = AiGateway.forTesting(
      userId: () => UserScope.instance.owner,
      transport: (_, input) async {
        calls.add(input['text'] as String);
        return const AiGatewayReply(200, {'output': {'text': 'Fixture reply'}});
      },
    );
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => AiTutorChatScreen(
          initialPrompt: 'Keep the entry draft',
          ragAccessCheck: () async => false,
          testGateway: gateway,
        ),
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      routerConfig: router,
      theme: AppTheme.lightTheme,
    ));
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    final send = find.byKey(const ValueKey('ai-chat-submit'));
    expect(find.text(const AiHistoryReadException().message), findsOneWidget);
    expect(tester.widget<TextField>(field).controller!.text,
        'Keep the entry draft');
    expect(tester.widget<IconButton>(send).onPressed, isNull);
    expect(calls, isEmpty);
    await storage.run(() async => (await storage.open()).setString(key, '[]'));
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    expect(tester.widget<TextField>(field).controller!.text,
        'Keep the entry draft');
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(calls, ['Keep the entry draft']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Late ordinary entry load cannot send into a new account',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('late-entry-A');
    final entered = Completer<void>();
    final release = Completer<void>();
    final holding = UserScopedStorage().run(() async {
      entered.complete();
      await release.future;
    });
    final rejected = expectLater(
        holding, throwsA(isA<UserScopeException>()));
    addTearDown(() {
      if (!release.isCompleted) release.complete();
    });
    await tester.pump();
    await entered.future;
    final calls = <(String?, String)>[];
    final gateway = AiGateway.forTesting(
      userId: () => UserScope.instance.owner,
      transport: (_, input) async {
        calls.add((UserScope.instance.owner, input['text'] as String));
        return const AiGatewayReply(200, {'output': {'text': 'Fixture reply'}});
      },
    );
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => AiTutorChatScreen(
          initialPrompt: 'Old account entry',
          ragAccessCheck: () async => false,
          testGateway: gateway,
        ),
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      routerConfig: router,
      theme: AppTheme.lightTheme,
    ));
    await tester.pump();
    final field = find.byType(TextField);
    expect(tester.widget<TextField>(field).controller!.text, 'Old account entry');
    UserScope.instance.selectForTesting('late-entry-B');
    await tester.pumpAndSettle();
    release.complete();
    await tester.pump();
    await rejected;
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    await tester.enterText(field, 'New account draft');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('ai-chat-submit')));
    await tester.pumpAndSettle();
    expect(calls, [('late-entry-B', 'New account draft')]);
    expect(tester.takeException(), isNull);
  });
}
