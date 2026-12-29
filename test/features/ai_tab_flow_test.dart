import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/ai_tutor/models/chat_message_model.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_history_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tool_detail_screen.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';

final excerpt = 'I visited my aunt yesterday. ' * 30;
String quote(String text) => TutorGroundedReply.quotePrefix + text;

Future<void> seed(String text, {bool relatedSource = false}) async {
  final storage = UserScopedStorage();
  await storage.run(
    () async => (await storage.open()).setString(
      'studydeck_ai_tutor_chat_history_v1',
      jsonEncode([
        {
          'id': 'fixture',
          'text': relatedSource ? text : quote(text),
          'timestamp': '2026-01-01T00:00:00Z',
          'isUser': false,
          'modeTag': 'studydeck_materials',
          'citations': [
            {
              'id': 'sd-grammar-tense-01',
              'title': 'Past Simple',
              'revision': 1,
              'excerpt': relatedSource ? excerpt : text,
            },
          ],
        },
      ]),
    ),
  );
}

void main() {
  final scope = UserScope.instance;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    scope.selectForTesting('first');
  });
  testWidgets('History follows the active account through logout and relogin', (
    tester,
  ) async {
    await seed('First answer');
    scope.selectForTesting('second');
    await seed('Second answer');
    scope.selectForTesting('first');
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.lightTheme, home: const AiHistoryScreen()),
    );
    await tester.pumpAndSettle();
    expect(find.text(quote('First answer')), findsOneWidget);
    scope.selectForTesting(null);
    await tester.pumpAndSettle();
    expect(find.text(quote('First answer')), findsNothing);
    expect(find.text('Đăng nhập để xem lịch sử hội thoại của bạn.'),
        findsOneWidget);
    expect(find.text('Chưa có tin nhắn đã lưu'), findsNothing);
    expect(find.text('Tiếp tục hội thoại'), findsNothing);
    scope.selectForTesting('second');
    await tester.pumpAndSettle();
    expect(find.text(quote('First answer')), findsNothing);
    expect(find.text(quote('Second answer')), findsOneWidget);
    expect(find.text('Tiếp tục hội thoại'), findsOneWidget);
  });

  testWidgets('Expired read cannot overwrite a newer account or show retry', (
    tester,
  ) async {
    await seed('First answer');
    scope.selectForTesting('second');
    await seed('Second answer');
    scope.selectForTesting('first');
    final release = Completer<void>();
    final pending = expectLater(
      UserScopedStorage().run(() => release.future),
      throwsA(isA<UserScopeException>()),
    );
    await tester.pump();
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.lightTheme, home: const AiHistoryScreen()),
    );
    await tester.pump();
    expect(find.text('Tiếp tục hội thoại'), findsNothing);
    scope.selectForTesting('second');
    await tester.pumpAndSettle();
    release.complete();
    await pending;
    await tester.pumpAndSettle();
    expect(find.text('Thử lại'), findsNothing);
    expect(find.text(quote('First answer')), findsNothing);
    expect(find.text(quote('Second answer')), findsOneWidget);
  });

  testWidgets('History can retry after local storage recovers', (tester) async {
    scope.selectForTesting('retry-owner');
    final prefs = await SharedPreferences.getInstance();
    final key = UserScopedStorage().namespace!;
    await prefs.setString(key, 'invalid');
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.lightTheme, home: const AiHistoryScreen()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Thử lại'), findsOneWidget);
    await prefs.remove(key);
    await seed('Recovered');
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text(quote('Recovered')), findsOneWidget);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets(
      'AI tab at $width opens tools, saved answer and source, then returns',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, width == 320 ? 568 : 844);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await seed(TutorGroundedReply.relatedExcerpt, relatedSource: true);
        final router = GoRouter(
          initialLocation: '/learning',
          routes: userRoutes,
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(width == 320 ? 1.5 : 1)),
              child: child!,
            ),
          ),
        );
        await tester.pumpAndSettle();
        Future<void> tap(Finder target) async {
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          await tester.tap(target);
          await tester.pumpAndSettle();
        }

        Future<void> back() async {
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        }

        await tap(find.text('AI'));
        expect(find.byType(NavigationDestination), findsNWidgets(4));
        await tap(find.text('Mở hội thoại'));
        expect(find.byType(TextField), findsOneWidget);
        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        addTearDown(tester.view.resetViewInsets);
        await tester.enterText(
            find.byType(TextField), 'Một câu hỏi dài\nDòng hai\nDòng ba');
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('ai-chat-submit')).hitTestable(),
            findsOneWidget);
        tester.testTextInput.hide();
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        await back();
        expect(find.byTooltip('Lịch sử hội thoại'), findsNothing);
        await tap(find.text('Mở hội thoại'));
        await tap(find.byTooltip('Lịch sử hội thoại'));
        expect(find.text('Lịch sử hội thoại'), findsOneWidget);
        await back();
        await back();
        unawaited(router.push<void>('/ai/history'));
        await tester.pumpAndSettle();
        expect(find.text(TutorGroundedReply.relatedExcerpt), findsOneWidget);
        await tap(find.text('Tiếp tục hội thoại'));
        await tap(find.text('Past Simple'));
        expect(find.text(excerpt), findsOneWidget);
        await back();
        expect(find.byType(AiHistoryScreen), findsOneWidget);
        await back();
        for (final tool in AiTool.values) {
          if (tool == AiTool.writing || tool == AiTool.speaking) {
            // Legacy direct routes stay covered without obsolete cards.
            unawaited(router.push<void>('/ai/tools/${tool.name}'));
            await tester.pumpAndSettle();
          } else {
            await tap(find.text(
                tool == AiTool.agent ? 'Lộ trình học' : 'Gợi ý bài học'));
          }
          expect(
            tester
                .widget<AiToolDetailScreen>(find.byType(AiToolDetailScreen))
                .tool,
            tool,
          );
          if (tool == AiTool.agent) {
            expect(find.text('Gợi ý theo quy tắc'), findsOneWidget);
            expect(find.text('Xem gợi ý hôm nay'), findsOneWidget);
            expect(tester.widget<MaterialRoadmapScreen>(
                find.byType(MaterialRoadmapScreen)).agentFocused, isTrue);
            expect(find.text('Xem tính năng lộ trình AI'), findsNothing);
          }
          await back();
        }
        expect(
          tester
              .widget<NavigationBar>(find.byType(NavigationBar))
              .selectedIndex,
          2,
        );
      },
    );
  }
}
