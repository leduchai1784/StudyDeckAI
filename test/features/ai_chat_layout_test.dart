import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tutor_chat_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_gateway.dart';
import 'package:studydeck_ai/features/ai_tutor/services/gemini_ai_tutor_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('chat-layout-fixture');
  });

  Future<void> render(WidgetTester tester,
      {bool dark = false, double scale = 1, double keyboard = 0,
        Future<bool> Function()? ragAccessCheck}) async {
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => AiTutorChatScreen(ragAccessCheck: ragAccessCheck))
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            viewInsets: EdgeInsets.only(bottom: keyboard)),
        child: child!,
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('Prompt cards prefill editable text and mode without sending',
      (tester) async {
    await render(tester);
    expect(find.text('Học từ vựng IELTS'), findsOneWidget);
    await tester.ensureVisible(find.text('Giải thích ngữ pháp'));
    await tester.tap(find.text('Giải thích ngữ pháp'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Phân biệt Present Perfect và Past Simple giúp tôi.');
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.text('StudyDeck AI'), findsNothing);
  });

  for (final dark in [false, true]) {
    for (final keyboard in [0.0, 260.0]) {
      testWidgets('Chat empty 320dp 2x dark=$dark keyboard=$keyboard',
          (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await render(tester, dark: dark, scale: 2, keyboard: keyboard);
        await tester.enterText(
            find.byType(TextField), 'A long question\nSecond line\nThird line');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('ai-chat-submit')).hitTestable(),
            findsOneWidget);
      });
    }
  }

  testWidgets(
      'Stored chat renders themed answer without copy or pronunciation actions',
      (tester) async {
    final storage = UserScopedStorage();
    await storage.run(() async => (await storage.open()).setString(
        'studydeck_ai_tutor_chat_history_v1',
        jsonEncode([
          {
            'id': 'user-fixture',
            'text': 'Explain this tense.',
            'isUser': true,
            'timestamp': '2026-12-16T01:00:00Z'
          },
          {
            'id': 'ai-fixture',
            'text':
                '## Present simple\nUse it for **habits**, *routines* and `facts`.\n- I study every day.',
            'isUser': false,
            'timestamp': '2026-12-16T01:00:01Z'
          },
        ])));
    await render(tester, dark: true);
    expect(find.text('Bạn'), findsOneWidget);
    expect(find.text('Present simple'), findsOneWidget);
    expect(find.text('Sao chép'), findsNothing);
    expect(find.text('Phát âm'), findsNothing);
    expect(find.byIcon(Icons.copy_outlined), findsNothing);
    expect(find.byIcon(Icons.volume_up_outlined), findsNothing);
    final answer = tester.widget<Text>(find.byWidgetPredicate((widget) =>
        widget is Text &&
        widget.textSpan?.toPlainText() ==
            'Use it for habits, routines and facts.'));
    final paragraph = answer.textSpan! as TextSpan;
    expect(paragraph.style!.fontFamily, 'BeVietnamPro');
    expect(paragraph.style!.fontSize,
        AppTheme.darkTheme.textTheme.bodyLarge!.fontSize);
    expect(paragraph.style!.color, AppTheme.darkTheme.colorScheme.onSurface);
    final spans = paragraph.children!.cast<TextSpan>();
    for (final span in spans.where((span) => span.style != null)) {
      expect(span.style!.fontSize, isNull,
          reason: 'Emphasis must inherit body size rather than shrink text.');
      expect(span.style!.fontFamily, isNull,
          reason: 'Vietnamese examples must retain the shared app font.');
    }
    final code = spans.singleWhere((span) => span.text == 'facts');
    expect(code.style!.backgroundColor,
        AppTheme.darkTheme.colorScheme.primaryContainer);
    expect(
        code.style!.color, AppTheme.darkTheme.colorScheme.onPrimaryContainer);
    await tester.tap(find.byTooltip('Gợi ý câu hỏi'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Học từ vựng IELTS'));
    await tester.tap(find.text('Học từ vựng IELTS'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Hướng dẫn tôi học từ vựng IELTS theo chủ đề.');
    expect(find.text('Present simple'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('RAG history stays local when ordinary chat is reopened', () async {
    final calls = <(String, Map<String, dynamic>)>[];
    final gateway = AiGateway.forTesting(
      userId: () => UserScope.instance.owner,
      transport: (operation, input) async {
        calls.add((operation, input));
        return const AiGatewayReply(200, {'output': {'text': 'Reply'}});
      },
    );
    final tutor = GeminiAiTutorService.forTesting(gateway);
    await tutor.sendMessage(userText: 'Ordinary first');
    await tutor.sendMessage(
      userText: 'Materials question',
      modeTag: 'studydeck_materials',
    );
    expect(calls[1].$1, 'rag_chat');
    expect(calls[1].$2['history'], isEmpty);

    final reopened = GeminiAiTutorService.forTesting(gateway);
    await reopened.sendMessage(userText: 'Ordinary next');
    expect(calls[2].$1, 'chat');
    expect(calls[2].$2['history'], [
      {'role': 'user', 'text': 'Ordinary first'},
      {'role': 'assistant', 'text': 'Reply'},
    ]);
    expect(reopened.messages.map((m) => m.text), contains('Materials question'));
  });

  test('Materials rejects unsupported prose before saving history', () async {
    var output = <String, dynamic>{};
    final gateway = AiGateway.forTesting(
      userId: () => UserScope.instance.owner,
      transport: (_, __) async => AiGatewayReply(200, {'output': output}),
    );
    final tutor = GeminiAiTutorService.forTesting(gateway);
    const source = {
      'id': 'sd-grammar-tense-01',
      'title': 'Present Perfect và Past Simple',
      'revision': 1,
      'excerpt': 'I visited my aunt yesterday.',
    };
    for (final fields in <Map<String, dynamic>>[
      {},
      {'grounding': 'unsupported', 'citations': [source]},
      {'grounding': 'insufficient_evidence'},
      {'grounding': 'reference_used'},
      {'grounding': 'reference_used', 'citations': [{...source, 'excerpt': ''}]},
    ]) {
      output = {'text': 'Invented', ...fields};
      final reply = await tutor.sendMessage(
        userText: 'Question',
        modeTag: 'studydeck_materials',
      );
      expect(reply, startsWith('Mình chưa tìm thấy'));
      expect(tutor.messages.last.citations, isEmpty);
    }
    output = {
      'text': 'Exact quote',
      'grounding': 'reference_used',
      'citations': [source],
    };
    await tutor.sendMessage(userText: 'Past Simple?', modeTag: 'studydeck_materials');
    final reopened = GeminiAiTutorService.forTesting(gateway);
    await reopened.loadHistory();
    expect(reopened.messages.map((m) => m.text), isNot(contains('Invented')));
    expect(reopened.messages.last.citations.single.excerpt, source['excerpt']);
  });

  testWidgets('Học liệu mode has a visible status and can be turned off', (
    tester,
  ) async {
    await render(tester, ragAccessCheck: () async => true);
    final suggestion = find.text('Hỏi theo học liệu StudyDeck');
    final preferences = await SharedPreferences.getInstance();
    final keysBefore = preferences.getKeys().toSet();
    await tester.ensureVisible(suggestion);
    await tester.tap(suggestion);
    await tester.pumpAndSettle();
    expect(find.text('Đang hỏi theo học liệu StudyDeck'), findsOneWidget);
    await tester.tap(find.text('Tắt'));
    await tester.pumpAndSettle();
    expect(find.text('Đang hỏi theo học liệu StudyDeck'), findsNothing);
    expect(preferences.getKeys(), unorderedEquals(keysBefore));
  });

  testWidgets('Pilot entry is hidden when the server denies access', (tester) async {
    await render(tester, ragAccessCheck: () async => false);
    expect(find.text('Hỏi theo học liệu StudyDeck'), findsNothing);
    expect(find.text('Giải thích ngữ pháp'), findsOneWidget);
  });

  testWidgets('Stored RAG citations open the server-provided excerpt', (
    tester,
  ) async {
    const excerpt = 'I visited my aunt yesterday.';
    final storage = UserScopedStorage();
    await storage.run(
      () async => (await storage.open()).setString(
        'studydeck_ai_tutor_chat_history_v1',
        jsonEncode([
          {
            'id': 'ai-grounded',
            'text': 'Dùng Past Simple với yesterday.',
            'isUser': false,
            'timestamp': '2026-12-16T01:00:01Z',
            'modeTag': 'studydeck_materials',
            'citations': [
              {
                'id': 'sd-grammar-tense-01',
                'title': 'Present Perfect và Past Simple',
                'revision': 1,
                'excerpt': excerpt,
              },
              {
                'id': 'bad-source',
                'title': 'Không hiển thị',
                'revision': 1,
                'excerpt': 'Unknown source.',
              },
            ],
          },
        ]),
      ),
    );
    await render(tester);
    expect(find.text('Không hiển thị'), findsNothing);
    expect(find.text(excerpt), findsNothing);
    await tester.tap(find.text('Present Perfect và Past Simple'));
    await tester.pumpAndSettle();
    expect(find.text(excerpt), findsOneWidget);
    await tester.tap(find.byTooltip('Lịch sử hội thoại'));
    await tester.pumpAndSettle();
    expect(find.text('Present Perfect và Past Simple'), findsWidgets);
    UserScope.instance.selectForTesting('other-learner');
    await tester.pumpAndSettle();
    expect(find.text('Chưa có tin nhắn đã lưu.'), findsOneWidget);
    expect(find.text('Present Perfect và Past Simple'), findsNothing);
    expect(find.text(excerpt), findsNothing);
  });

  testWidgets(
      'Vietnamese IME composition, diacritics and newlines survive rebuilds',
      (tester) async {
    await render(tester);
    final input = find.byType(TextField);
    await tester.tap(input);
    await tester.showKeyboard(input);
    final field = tester.widget<TextField>(input);
    expect(field.hintLocales, const [Locale('vi'), Locale('en')]);
    expect(field.inputFormatters, isNull);
    expect(field.textInputAction, TextInputAction.newline);
    const composing = TextEditingValue(
      text: 'Mình muốn hỏi tiếng Vie',
      selection: TextSelection.collapsed(offset: 22),
      composing: TextRange(start: 19, end: 22),
    );
    tester.testTextInput.updateEditingValue(composing);
    await tester.pump();
    expect(field.controller!.value, composing);
    const committed =
        'Mình muốn hỏi tiếng Việt.\nSửa câu “I’m learning English” giúp mình nhé!';
    tester.testTextInput.updateEditingValue(const TextEditingValue(
      text: committed,
      selection: TextSelection.collapsed(offset: committed.length),
    ));
    await tester.pump();
    expect(field.controller!.text, committed);
    expect(field.controller!.value.composing, TextRange.empty);
    await tester.tap(find.byKey(const ValueKey('ai-chat-submit')));
    await tester.pumpAndSettle();
    expect(field.controller!.text, committed,
        reason: 'Failed send must preserve Vietnamese text for retry.');
    expect(tester.takeException(), isNull);
  });
}
