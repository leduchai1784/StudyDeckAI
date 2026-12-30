import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_history_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tutor_chat_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/services/gemini_ai_tutor_service.dart';
import 'package:studydeck_ai/features/ai_tutor/services/tutor_request_session.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('history-owner');
    final service = GeminiAiTutorService();
    await service.saveDocumentExchange(
        question: 'Synthetic saved document question',
        answer: 'Synthetic saved partial answer',
        filename: 'saved-fixture.docx',
        incomplete: true,
        timestamp: DateTime.utc(2026, 12, 30),
        revision: 0);
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  Future<void> render(WidgetTester tester, Widget screen) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final router =
        GoRouter(routes: [GoRoute(path: '/', builder: (_, __) => screen)]);
    addTearDown(router.dispose);
    await tester.pumpWidget(
        MaterialApp.router(routerConfig: router, theme: AppTheme.lightTheme));
    await tester.pumpAndSettle();
  }

  testWidgets(
      'new chat restores document text, filename, incomplete flag and clear removes it',
      (tester) async {
    final session = TutorRequestSession();
    addTearDown(session.dispose);
    await render(tester,
        AiTutorChatScreen(unifiedComposer: true, requestSession: session));
    expect(find.text('Synthetic saved partial answer'), findsOneWidget);
    expect(find.text('Tài liệu · saved-fixture.docx'), findsWidgets);
    expect(find.text('Câu trả lời chưa đầy đủ do đạt giới hạn độ dài.'),
        findsOneWidget);
    expect(session.file, isNull);
    await tester.tap(find.byTooltip('Lịch sử hội thoại'));
    await tester.pumpAndSettle();
    expect(find.text('Synthetic saved partial answer'), findsWidgets);
    Navigator.of(tester.element(find.text('Lịch sử hội thoại').last)).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Xóa lịch sử hội thoại'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Xóa lịch sử'));
    await tester.pumpAndSettle();
    expect(find.text('Synthetic saved partial answer'), findsNothing);
    final restored = GeminiAiTutorService();
    await restored.loadHistory();
    expect(restored.messages, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'history page restores document metadata and hides it on account change',
      (tester) async {
    await render(tester, const AiHistoryScreen());
    expect(find.text('Synthetic saved partial answer'), findsOneWidget);
    expect(find.text('Tài liệu · saved-fixture.docx'), findsWidgets);
    expect(find.text('Câu trả lời chưa đầy đủ do đạt giới hạn độ dài.'),
        findsOneWidget);
    UserScope.instance.selectForTesting('other-owner');
    await tester.pumpAndSettle();
    expect(find.text('Synthetic saved partial answer'), findsNothing);
    expect(find.text('Tài liệu · saved-fixture.docx'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
