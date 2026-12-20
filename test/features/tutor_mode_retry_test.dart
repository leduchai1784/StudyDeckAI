import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tutor_chat_screen.dart';

void main() {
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
          builder: (_, __) => AiTutorChatScreen(ragAccessCheck: () async => true),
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
}
