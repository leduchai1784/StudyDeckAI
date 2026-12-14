import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tutor_chat_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_error.dart';
import 'package:studydeck_ai/features/ai_tutor/services/gemini_ai_tutor_service.dart';

void main() {
  setUp(() => UserScope.instance.selectForTesting('owner-a'));
  testWidgets(
      'Unavailable backend preserves input, exposes retry and stores no success',
      (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues(
        {'mastery': 7, 'history': 'previous'});
    final service = GeminiAiTutorService();
    await service.clearHistory();
    final prefs = await SharedPreferences.getInstance();
    final before = {for (final key in prefs.getKeys()) key: prefs.get(key)};
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const AiTutorChatScreen())
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    final input = find.byType(TextField);
    await tester.enterText(input, 'My original question');
    await tester.pump();
    final submit = find.byKey(const ValueKey('ai-chat-submit'));
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text(const AiException(AiErrorCode.serviceUnavailable).message),
        findsOneWidget);
    expect(tester.widget<TextField>(input).controller!.text,
        'My original question');
    expect(service.messages, isEmpty);
    expect({for (final key in prefs.getKeys()) key: prefs.get(key)}, before);
    expect(submit, findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text(const AiException(AiErrorCode.serviceUnavailable).message),
        findsOneWidget);
    expect(service.messages, isEmpty);
    expect({for (final key in prefs.getKeys()) key: prefs.get(key)}, before);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
