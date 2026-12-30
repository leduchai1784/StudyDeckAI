import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tutor_chat_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/services/private_document_ai_service.dart';
import 'package:studydeck_ai/features/ai_tutor/services/private_document_lookup.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('private-ai-owner');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));
  Future<void> render(WidgetTester tester, PrivateDocumentAiService service,
      {double width = 390, bool dark = false}) async {
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = GoRouter(routes: [
      GoRoute(
          path: '/',
          builder: (_, __) => AiTutorChatScreen(
                unifiedComposer: true,
                documentAiService: service,
                privateDocumentPicker: () async => PrivateDocumentInput(
                    'large-layout.docx', Uint8List.fromList([80, 75, 3, 4])),
                privateDocumentParser: (_) =>
                    throw StateError('Local parser must not run'),
              ))
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      routerConfig: router,
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Tải tài liệu .txt/.docx'));
    await tester.pumpAndSettle();
    expect(find.text('large-layout.docx'), findsOneWidget);
    await tester.enterText(
        find.byType(TextField), 'Explain the attached document');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('ai-chat-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Gửi tài liệu đến DeepSeek?'), findsOneWidget);
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets(
          'raw attachment requires consent and displays provider answer $width dark=$dark',
          (tester) async {
        var calls = 0;
        final service = PrivateDocumentAiService.forTesting(
            transport: (file, question, _) async {
          calls++;
          expect(file.filename, 'large-layout.docx');
          expect(question, 'Explain the attached document');
          return {
            'text': 'Synthetic DeepSeek file answer',
            'model': 'deepseek-flash',
            'cleanupPending': false
          };
        });
        await render(tester, service, width: width, dark: dark);
        expect(calls, 0);
        await tester.ensureVisible(find.text('Gửi đến DeepSeek'));
        await tester.tap(find.text('Gửi đến DeepSeek'));
        await tester.pumpAndSettle();
        expect(calls, 1);
        expect(find.text('Synthetic DeepSeek file answer'), findsOneWidget);
        expect(find.text('DeepSeek · Trả lời theo tài liệu'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
  testWidgets('cancel leaves draft and file intact without a provider request',
      (tester) async {
    var calls = 0;
    final service =
        PrivateDocumentAiService.forTesting(transport: (_, __, ___) async {
      calls++;
      return {};
    });
    await render(tester, service);
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(calls, 0);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Explain the attached document');
    expect(find.text('large-layout.docx'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
      'owner switch hides a late DeepSeek answer and the original filename',
      (tester) async {
    final done = Completer<Map<String, dynamic>>();
    final service = PrivateDocumentAiService.forTesting(
        transport: (_, __, ___) => done.future);
    await render(tester, service);
    await tester.tap(find.text('Gửi đến DeepSeek'));
    await tester.pump();
    UserScope.instance.selectForTesting('other-owner');
    done.complete({
      'text': 'Private old owner response',
      'model': 'deepseek-flash',
      'cleanupPending': false
    });
    await tester.pumpAndSettle();
    expect(find.text('Private old owner response'), findsNothing);
    expect(find.text('large-layout.docx'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
