import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tutor_chat_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_gateway.dart';

void main() {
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
      final materials = find.text('Hỏi theo học liệu StudyDeck');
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
        await tester.tap(find.text('Tắt'));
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
      final materials = find.text('Hỏi theo học liệu StudyDeck');
      String draft() => tester.widget<TextField>(input).controller!.text;

      await tap(materials);
      await tester.enterText(input, 'Private materials draft');
      await tester.pumpAndSettle();
      await tap(find.text('Tắt'));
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
      await tap(find.text('Tắt'));
      expect(retry, findsNothing);
      expect(draft(), 'Ordinary question');

      await tap(materials);
      expect(draft(), 'Materials question');
      await tap(submit);
      expect(retry, findsOneWidget);
      await tap(find.text('Giải thích ngữ pháp'));
      expect(retry, findsNothing);
      expect(draft(), 'Ordinary question');
      await tap(materials);
      expect(draft(), 'Materials question');
      UserScope.instance.selectForTesting('another-account');
      await tester.pumpAndSettle();
      expect(draft(), isEmpty);
      expect(retry, findsNothing);
      await tap(materials);
      expect(draft(), 'Phân biệt Present Perfect và Past Simple.');
      await tap(find.text('Tắt'));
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
      requests[0].complete(const AiGatewayReply(200, {
        'output': {'text': 'Cancelled answer'}
      }));
      await tester.pumpAndSettle();
      expect(find.text('Cancelled answer'), findsNothing);

      await tester.tap(retry);
      await settlePending();
      expect(requests, hasLength(2));
      expect(bubble('Question one'), findsOneWidget);
      expect(draft(), 'Next draft');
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

    await tester.tap(find.byTooltip('Gợi ý câu hỏi'));
    await tester.pumpAndSettle();
    final staleSuggestion = find.descendant(
      of: find.byType(FractionallySizedBox),
      matching: find.text('Hỏi theo học liệu StudyDeck'),
    );
    expect(staleSuggestion, findsOneWidget);
    UserScope.instance.selectForTesting('suggestions-B');
    await tester.pumpAndSettle();
    // The sheet may already have rebuilt without the old suggestion.
    if (staleSuggestion.evaluate().isNotEmpty) {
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
}
