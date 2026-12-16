import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tutor_chat_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('chat-layout-fixture');
  });

  Future<void> render(WidgetTester tester,
      {bool dark = false, double scale = 1, double keyboard = 0}) async {
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const AiTutorChatScreen())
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
      'Stored chat renders readable roles, formatted answer and actions',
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
                '## Present simple\nUse it for **habits**.\n- I study every day.',
            'isUser': false,
            'timestamp': '2026-12-16T01:00:01Z'
          },
        ])));
    await render(tester, dark: true);
    expect(find.text('Bạn'), findsOneWidget);
    expect(find.text('Present simple'), findsOneWidget);
    expect(find.text('Sao chép'), findsOneWidget);
    expect(find.text('Phát âm'), findsOneWidget);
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
}
