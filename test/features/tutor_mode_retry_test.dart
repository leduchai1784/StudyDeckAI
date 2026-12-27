import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_error.dart';
import 'package:studydeck_ai/features/ai_tutor/services/gemini_ai_tutor_service.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tutor_chat_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_gateway.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final scenario in [
    'account error',
    'empty draft',
    'account success',
    'stop and switch'
  ]) {
    testWidgets('Late Tutor completion after $scenario', (tester) async {
      SharedPreferences.setMockInitialValues({});
      UserScope.instance.selectForTesting('fixture-A-$scenario');
      final first = Completer<AiGatewayReply>();
      final second = Completer<AiGatewayReply>();
      final calls = <(String, String, String)>[];
      final gateway = AiGateway.forTesting(
        userId: () => UserScope.instance.owner,
        transport: (operation, input) {
          calls.add(
              (UserScope.instance.owner!, operation, input['text'] as String));
          return calls.length == 1 ? first.future : second.future;
        },
      );
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => AiTutorChatScreen(
            ragAccessCheck: () async => true,
            testGateway: gateway,
          ),
        ),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
      ));
      await tester.pumpAndSettle();

      final input = find.byType(TextField);
      final submit = find.byKey(const ValueKey('ai-chat-submit'));
      final stop = find.byTooltip('Dừng trả lời');
      final materials = find.byKey(const ValueKey('ai-tutor-mode-materials'));
      Future<void> send(String text) async {
        await tester.enterText(input, text);
        await tester.pump();
        await tester.tap(submit);
        await tester.pump();
        expect(stop, findsOneWidget);
        expect(find.text(text), findsOneWidget);
      }

      final sameAccount = scenario == 'stop and switch';
      if (scenario != 'account success') {
        await tester.ensureVisible(materials);
        await tester.tap(materials);
        await tester.pumpAndSettle();
      }
      await send('First prompt');
      expect(calls.single, (
        'fixture-A-$scenario',
        scenario == 'account success' ? 'chat' : 'rag_chat',
        'First prompt'
      ));

      if (sameAccount) {
        await tester.tap(stop);
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(input).controller!.text,
            'First prompt');
        expect(find.text('Thử lại'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('ai-tutor-mode-chat')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(materials);
        await tester.tap(materials);
      } else {
        UserScope.instance.selectForTesting('fixture-B-$scenario');
      }
      await tester.pump();
      expect(stop, findsNothing);
      await tester.pumpAndSettle();
      await send('Second prompt');
      if (!sameAccount) {
        expect(calls.last, ('fixture-B-$scenario', 'chat', 'Second prompt'));
        if (scenario != 'empty draft') {
          await tester.enterText(input, 'Next draft');
        }
      }
      if (scenario == 'account success') {
        first.complete(const AiGatewayReply(200, {
          'output': {'text': 'Old answer'}
        }));
      } else {
        first.completeError(StateError('Late failure'));
      }
      await tester.pump();
      await tester.pump();
      expect(stop, findsOneWidget);
      expect(find.text('Thử lại'), findsNothing);
      expect(find.text('Old answer'), findsNothing);
      expect(find.text('First prompt'), findsNothing);
      expect(tester.widget<TextField>(input).controller!.text,
          sameAccount || scenario == 'empty draft' ? '' : 'Next draft');
      expect(calls.length, 2);
      second.complete(AiGatewayReply(200, {
        'output': sameAccount
            ? {
                'text':
                    'Trích nguyên văn từ học liệu StudyDeck:\n\nCurrent answer',
                'grounding': 'reference_used',
                'citations': [
                  {
                    'id': 'sd-grammar-tense-01',
                    'title': 'Fixture source',
                    'revision': 1,
                    'excerpt': 'Current answer',
                  },
                ],
              }
            : {'text': 'Current answer'},
      }));
      await tester.pumpAndSettle();
      expect(stop, findsNothing);
      expect(find.text('Current answer'), findsOneWidget);
      expect(find.text('Second prompt'), findsOneWidget);
      expect(find.text('First prompt'), findsNothing);
    });
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('Tutor retry belongs to the active provider at ${width}dp',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      UserScope.instance.selectForTesting('retry-fixture');
      await tester.binding.setSurfaceSize(Size(width, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (_, __) =>
              AiTutorChatScreen(ragAccessCheck: () async => true),
        ),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
      ));
      await tester.pumpAndSettle();

      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      final input = find.byType(TextField);
      final submit = find.byKey(const ValueKey('ai-chat-submit'));
      final retry = find.text('Thử lại');
      final materials = find.byKey(const ValueKey('ai-tutor-mode-materials'));
      String draft() => tester.widget<TextField>(input).controller!.text;

      await tap(materials);
      await tester.enterText(input, 'Private materials draft');
      await tester.pumpAndSettle();
      await tap(find.byKey(const ValueKey('ai-tutor-mode-chat')));
      expect(draft(), isEmpty);
      expect(tester.widget<IconButton>(submit).onPressed, isNull);

      // No authenticated backend in this fixture. Both sends fail locally.
      await tester.enterText(input, 'Ordinary question');
      await tester.pumpAndSettle();
      await tap(submit);
      expect(retry, findsOneWidget);
      await tap(materials);
      expect(retry, findsNothing);
      expect(draft(), 'Private materials draft');

      await tester.enterText(input, 'Materials question');
      await tester.pumpAndSettle();
      await tap(submit);
      expect(retry, findsOneWidget);
      await tap(retry);
      expect(retry, findsOneWidget);
      expect(draft(), 'Materials question');
      await tap(find.byKey(const ValueKey('ai-tutor-mode-chat')));
      expect(retry, findsNothing);
      expect(draft(), 'Ordinary question');

      await tap(materials);
      expect(draft(), 'Materials question');
      await tap(submit);
      expect(retry, findsOneWidget);
      await tap(find.byKey(const ValueKey('ai-tutor-mode-chat')));
      expect(retry, findsNothing);
      expect(draft(), 'Ordinary question');
      await tap(materials);
      expect(draft(), 'Materials question');
      UserScope.instance.selectForTesting('another-account');
      await tester.pumpAndSettle();
      expect(draft(), isEmpty);
      expect(retry, findsNothing);
      await tap(materials);
      expect(draft(), isEmpty);
      await tap(find.text('Giải thích ngữ pháp'));
      expect(draft(), 'Phân biệt Present Perfect và Past Simple.');
      await tap(find.byKey(const ValueKey('ai-tutor-mode-chat')));
      expect(draft(), isEmpty);
    });
  }
  for (final width in [320.0, 390.0]) {
    testWidgets('Pending, stopped and retried prompts at ${width}dp',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      UserScope.instance.selectForTesting('pending-$width');
      await tester.binding.setSurfaceSize(Size(width, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final requests = <Completer<AiGatewayReply>>[];
      final gateway = AiGateway.forTesting(
        userId: () => UserScope.instance.owner,
        transport: (_, __) {
          final response = Completer<AiGatewayReply>();
          requests.add(response);
          return response.future;
        },
      );
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => AiTutorChatScreen(testGateway: gateway),
        ),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
      ));
      await tester.pumpAndSettle();

      final input = find.byType(TextField);
      final submit = find.byKey(const ValueKey('ai-chat-submit'));
      final retry = find.text('Thử lại');
      Finder bubble(String text) => find.byWidgetPredicate(
          (widget) => widget is SelectableText && widget.data == text);
      String draft() => tester.widget<TextField>(input).controller!.text;
      Future<void> settlePending() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
      }

      await tester.enterText(input, 'Question one');
      await tester.pump();
      await tester.tap(submit);
      await settlePending();
      expect(requests, hasLength(1));
      expect(bubble('Question one'), findsOneWidget);
      expect(draft(), isEmpty);

      // Stop must not destroy a new draft. The stopped question can be
      // retried even when another question has already been typed.
      await tester.enterText(input, 'Next draft');
      await tester.pump();
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(bubble('Question one'), findsNothing);
      expect(retry, findsOneWidget);
      expect(draft(), 'Next draft');
      // A retry must actually reach the transport before the cancelled
      // request returns, not wait behind that request's storage lock.
      await tester.tap(retry);
      await settlePending();
      expect(requests, hasLength(2));
      expect(bubble('Question one'), findsOneWidget);
      expect(draft(), 'Next draft');
      requests[0].complete(const AiGatewayReply(200, {
        'output': {'text': 'Cancelled answer'}
      }));
      await settlePending();
      expect(find.text('Cancelled answer'), findsNothing);
      expect(bubble('Question one'), findsOneWidget);
      requests[1].completeError(StateError('Transport failed'));
      await tester.pumpAndSettle();
      expect(bubble('Question one'), findsNothing);
      expect(draft(), 'Next draft');
      expect(retry, findsOneWidget);

      await tester.tap(retry);
      await settlePending();
      expect(requests, hasLength(3));
      expect(bubble('Question one'), findsOneWidget);
      requests[2].complete(const AiGatewayReply(200, {
        'output': {'text': 'Successful answer'}
      }));
      await tester.pumpAndSettle();
      expect(bubble('Question one'), findsOneWidget);
      expect(find.text('Successful answer'), findsOneWidget);
      expect(draft(), 'Next draft');
      expect(retry, findsNothing);

      // An already-open history sheet must not continue showing A's
      // private transcript after the account lease expires.
      await tester.tap(find.byTooltip('Lịch sử hội thoại'));
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byType(DraggableScrollableSheet),
              matching: bubble('Question one')),
          findsOneWidget);
      UserScope.instance.selectForTesting('new-account-$width');
      await tester.pumpAndSettle();
      expect(bubble('Question one'), findsNothing);
      expect(find.text('Successful answer'), findsNothing);
    });
  }


  for (final granted in [true, false]) {
    testWidgets('Initial materials draft never downgrades, granted=$granted',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      UserScope.instance.selectForTesting('direct-materials-$granted');
      await tester.binding.setSurfaceSize(
          Size(granted ? 320.0 : 390.0, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final access = Completer<bool>();
      final calls = <(String, String)>[];
      final gateway = AiGateway.forTesting(
        userId: () => UserScope.instance.owner,
        transport: (operation, input) async {
          calls.add((operation, input['text'] as String));
          return const AiGatewayReply(200, {
            'output': {'text': 'Ordinary reply'}
          });
        },
      );
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => AiTutorChatScreen(
            initialMode: 'studydeck_materials',
            initialPrompt: 'Private materials question',
            ragAccessCheck: () => access.future,
            testGateway: gateway,
          ),
        ),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
      ));
      await tester.pumpAndSettle();
      final input = find.byType(TextField);
      final submit = find.byKey(const ValueKey('ai-chat-submit'));
      String draft() => tester.widget<TextField>(input).controller!.text;
      bool sendEnabled() =>
          tester.widget<IconButton>(submit).onPressed != null;

      expect(find.text('Đang kiểm tra quyền học liệu…'), findsOneWidget);
      expect(draft(), 'Private materials question');
      expect(sendEnabled(), isFalse);
      expect(calls, isEmpty);
      access.complete(granted);
      await tester.pumpAndSettle();
      expect(draft(), 'Private materials question');
      expect(calls, isEmpty, reason: 'Grant must not auto-send a deep link.');

      if (granted) {
        expect(find.text('Đang hỏi theo học liệu StudyDeck'), findsOneWidget);
        expect(sendEnabled(), isTrue);
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(calls, [('rag_chat', 'Private materials question')]);
      } else {
        expect(
            find.text('Học liệu chưa khả dụng. Bản nháp vẫn được giữ.'),
            findsOneWidget);
        expect(sendEnabled(), isFalse);
        await tester.tap(find.byKey(const ValueKey('ai-tutor-mode-chat')));
        await tester.pumpAndSettle();
        expect(draft(), isEmpty,
            reason: 'An ordinary draft must not inherit the materials text.');
        expect(calls, isEmpty);
        await tester.enterText(input, 'Ordinary question');
        await tester.pump();
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(calls, [('chat', 'Ordinary question')]);
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final scenario in ['guest', 'probe failure', 'account switch']) {
    testWidgets('Materials access fails closed for $scenario', (tester) async {
      SharedPreferences.setMockInitialValues({});
      UserScope.instance.selectForTesting(
          scenario == 'guest' ? null : 'materials-original');
      final access = Completer<bool>();
      var probes = 0;
      var calls = 0;
      final gateway = AiGateway.forTesting(
        userId: () => UserScope.instance.owner,
        transport: (_, __) async {
          calls++;
          return const AiGatewayReply(200, {'output': {'text': 'Wrong'}});
        },
      );
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => AiTutorChatScreen(
            initialMode: 'studydeck_materials',
            initialPrompt: 'Original materials question',
            ragAccessCheck: () {
              probes++;
              return UserScope.instance.owner == 'materials-original'
                  ? access.future
                  : Future.value(false);
            },
            testGateway: gateway,
          ),
        ),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
        theme: AppTheme.lightTheme,
        routerConfig: router,
      ));
      await tester.pumpAndSettle();
      if (scenario == 'guest') {
        expect(probes, 0);
      } else if (scenario == 'probe failure') {
        access.completeError(StateError('Mock access probe unavailable'));
      } else {
        UserScope.instance.selectForTesting('materials-new-account');
        await tester.pumpAndSettle();
        access.complete(true);
      }
      await tester.pumpAndSettle();
      final input = find.byType(TextField);
      final submit = find.byKey(const ValueKey('ai-chat-submit'));
      expect(tester.widget<IconButton>(submit).onPressed, isNull);
      expect(calls, 0);
      if (scenario == 'account switch') {
        expect(tester.widget<TextField>(input).controller!.text, isEmpty);
        expect(tester.widget<OutlinedButton>(find.byKey(const ValueKey('ai-tutor-mode-materials'))).onPressed,
            isNull);
        expect(find.text('Đang hỏi theo học liệu StudyDeck'), findsNothing);
      } else {
        expect(tester.widget<TextField>(input).controller!.text,
            'Original materials question');
        expect(
            find.text('Học liệu chưa khả dụng. Bản nháp vẫn được giữ.'),
            findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }


  testWidgets('Turning materials off during history load keeps its draft apart',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('direct-loading-account');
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
    var calls = 0;
    final gateway = AiGateway.forTesting(
      userId: () => UserScope.instance.owner,
      transport: (_, __) async {
        calls++;
        return const AiGatewayReply(200, {'output': {'text': 'Wrong'}});
      },
    );
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => AiTutorChatScreen(
          initialMode: 'studydeck_materials',
          initialPrompt: 'Keep this materials draft',
          ragAccessCheck: () async => true,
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
    final input = find.byType(TextField);
    expect(tester.widget<TextField>(input).controller!.text,
        'Keep this materials draft');
    await tester.tap(find.byKey(const ValueKey('ai-tutor-mode-chat')));
    await tester.pump();
    release.complete();
    await holding;
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(input).controller!.text, isEmpty);
    expect(calls, 0);
    await tester.ensureVisible(find.byKey(const ValueKey('ai-tutor-mode-materials')));
    await tester.tap(find.byKey(const ValueKey('ai-tutor-mode-materials')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(input).controller!.text,
        'Keep this materials draft');
    expect(calls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Old suggestion sheet cannot select revoked materials mode',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('suggestions-A');
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => AiTutorChatScreen(
          ragAccessCheck: () async =>
              UserScope.instance.owner == 'suggestions-A',
        ),
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: AppTheme.lightTheme,
      routerConfig: router,
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('ai-tutor-mode-materials')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Gợi ý câu hỏi'));
    await tester.pumpAndSettle();
    final staleSuggestion = find.descendant(
      of: find.byType(FractionallySizedBox),
      matching: find.widgetWithText(ActionChip, 'Giải thích ngữ pháp'),
    );
    expect(staleSuggestion, findsOneWidget);
    UserScope.instance.selectForTesting('suggestions-B');
    await tester.pumpAndSettle();
    // The sheet may already have rebuilt without the old suggestion.
    if (staleSuggestion.evaluate().isNotEmpty &&
        tester.widget<ActionChip>(staleSuggestion).onPressed != null) {
      await tester.ensureVisible(staleSuggestion);
      await tester.tap(staleSuggestion);
      await tester.pumpAndSettle();
    } else {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
    expect(find.text('Đang hỏi theo học liệu StudyDeck'), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty);
  });

  for (final seeded in [false, true]) {
    test('A pending network request cannot block private saves or revive a '
        'cleared thread (seeded: $seeded)', () async {
      SharedPreferences.setMockInitialValues({});
      UserScope.instance.selectForTesting('thread-lock-$seeded');
      final oldReply = Completer<AiGatewayReply>();
      final started = Completer<void>();
      final gateway = AiGateway.forTesting(
        userId: () => UserScope.instance.owner,
        transport: (_, input) async {
          if (input['text'] == 'Old question') {
            started.complete();
            return oldReply.future;
          }
          return const AiGatewayReply(200, {
            'output': {'text': 'New answer'}
          });
        },
      );
      final old = GeminiAiTutorService.forTesting(gateway);
      if (seeded) await old.sendMessage(userText: 'Seed question');
      final pending = old.sendMessage(userText: 'Old question');
      final rejected = expectLater(
        pending,
        throwsA(isA<AiException>()
            .having((e) => e.code, 'code', AiErrorCode.cancelled)),
      );
      await started.future.timeout(const Duration(seconds: 2));

      // The same owner storage queue is shared with learning progress and
      // settings. These operations must finish while the provider is pending.
      final unrelated = UserScopedStorage();
      final next = GeminiAiTutorService.forTesting(gateway);
      try {
        await unrelated.run(() async {
          await (await unrelated.open()).setInt('unrelated-proof', 30);
        }).timeout(const Duration(seconds: 2));
        await next.clearHistory().timeout(const Duration(seconds: 2));
      } finally {
        oldReply.complete(const AiGatewayReply(200, {
          'output': {'text': 'Old answer'}
        }));
      }
      await rejected;
      final cleared = GeminiAiTutorService.forTesting(gateway);
      await cleared.loadHistory();
      expect(cleared.messages, isEmpty);
      await next.sendMessage(userText: 'New question')
          .timeout(const Duration(seconds: 2));
      final reloaded = GeminiAiTutorService.forTesting(gateway);
      await reloaded.loadHistory();
      expect(reloaded.messages.map((m) => m.text),
          ['New question', 'New answer']);
      expect(
          await unrelated.run(
              () async => (await unrelated.open()).getInt('unrelated-proof')),
          30);
    });
  }

  testWidgets('Expired materials grant is rechecked and keeps its draft',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('expired-materials-fixture');
    await tester.binding.setSurfaceSize(const Size(390, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var allowed = true;
    var probes = 0;
    final calls = <String>[];
    final gateway = AiGateway.forTesting(
      userId: () => UserScope.instance.owner,
      transport: (operation, input) async {
        calls.add(operation);
        return const AiGatewayReply(422, {});
      },
    );
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => AiTutorChatScreen(
          ragAccessCheck: () async {
            probes++;
            return allowed;
          },
          testGateway: gateway,
        ),
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: AppTheme.lightTheme,
      routerConfig: router,
    ));
    await tester.pumpAndSettle();
    final materials = find.byKey(const ValueKey('ai-tutor-mode-materials'));
    final input = find.byType(TextField);
    final submit = find.byKey(const ValueKey('ai-chat-submit'));
    await tester.tap(materials);
    await tester.pumpAndSettle();
    await tester.enterText(input, 'Private materials question');
    await tester.pumpAndSettle();
    allowed = false;
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(calls, ['rag_chat']);
    expect(probes, 2);
    expect(tester.widget<TextField>(input).controller!.text,
        'Private materials question');
    expect(tester.widget<IconButton>(submit).onPressed, isNull);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    allowed = true;
    final check = find.byTooltip('Kiểm tra quyền');
    await tester.ensureVisible(check);
    await tester.tap(check);
    await tester.pumpAndSettle();
    expect(probes, 3);
    expect(calls, ['rag_chat']);
    expect(tester.widget<IconButton>(submit).onPressed, isNotNull);
    expect(tester.widget<TextField>(input).controller!.text,
        'Private materials question');
  });
}
