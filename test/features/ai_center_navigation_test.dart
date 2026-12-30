import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_history_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tool_detail_screen.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_rule_suggestion.dart';
import 'package:studydeck_ai/services/entry_check_recommendation.dart';
import 'package:studydeck_ai/services/first_lesson_service.dart';
import 'package:studydeck_ai/features/ai_tutor/widgets/ai_center_overview.dart';
import 'package:studydeck_ai/features/profile/screens/material_roadmap_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('ai-ui-owner-a');
  });

  GoRouter routes() => GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const AiCenterOverview()),
        GoRoute(
            path: '/ai/history', builder: (_, __) => const AiHistoryScreen()),
        GoRoute(
            path: '/ai/tools/:tool',
            builder: (_, state) => AiToolDetailScreen(
                tool: AiTool.fromPath(state.pathParameters['tool']),
                // Controlled route data: exercise the actual detail/open
                // lifecycle without creating a provider request.
                ruleSuggestionLoader: (_) async => const AiRuleSuggestion(
                  recommendation: EntryCheckRecommendation(
                    FirstLessonSuggestion(id: 'nav-grammar-fixture',
                        title: 'Bài ngữ pháp đã xác minh',
                        route: '/grammar/lesson',
                        extra: {'lessonId': 'nav-grammar-fixture'}),
                    'Gợi ý theo chủ điểm hiện có.',
                  ),
                ))),
        GoRoute(
            path: '/grammar/lesson', builder: (_, state) {
          final arguments = state.extra! as Map;
          expect(arguments['lessonId'], 'nav-grammar-fixture');
          expect((arguments['launchLease'] as UserLease).isCurrent, isTrue);
          return const Text('Destination /grammar/lesson');
        }),
        for (final path in [
          '/ai-tutor/chat',
          '/writing',
          '/speaking',
          '/learning',
          '/profile/roadmap'
        ])
          GoRoute(path: path, builder: (_, __) => Text('Destination $path')),
      ]);

  for (final tool in AiTool.values) {
    testWidgets(
        'AI ${tool.name} opens truthful detail then existing destination',
        (tester) async {
      final router = routes();
      addTearDown(router.dispose);
      await tester.pumpWidget(
          MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router));
      await tester.pumpAndSettle();
      if (tool == AiTool.writing || tool == AiTool.speaking) {
        // These existing direct routes remain supported, not overview cards.
        unawaited(router.push<void>('/ai/tools/${tool.name}'));
        await tester.pumpAndSettle();
      } else {
        final card = find.text(
            tool == AiTool.agent ? 'Lộ trình học' : 'Gợi ý bài học');
        await tester.ensureVisible(card);
        await tester.tap(card);
        await tester.pumpAndSettle();
      }
      expect(find.byType(AiToolDetailScreen), findsOneWidget);
      expect(
          tester
              .widget<AiToolDetailScreen>(find.byType(AiToolDetailScreen))
              .tool,
          tool);
      if (tool == AiTool.agent) {
        expect(find.text('Gợi ý theo quy tắc'), findsOneWidget);
        expect(
            find.text('Gợi ý theo quy tắc, tự cập nhật sau khi học; chưa lưu thành lịch.'),
            findsOneWidget);
        expect(find.textContaining('AI Agent tự động chưa khả dụng'), findsNothing);
        expect(find.text('Xem gợi ý hôm nay'), findsOneWidget);
        expect(tester.widget<MaterialRoadmapScreen>(
            find.byType(MaterialRoadmapScreen)).agentFocused, isTrue);
        expect(find.text('Xem tính năng lộ trình AI'), findsNothing);
        router.pop();
        await tester.pumpAndSettle();
        expect(find.byType(AiCenterOverview), findsOneWidget);
        return;
      }
      if (tool == AiTool.recommendation) {
        expect(find.textContaining('chưa khả dụng'), findsNothing);
        expect(find.text('Tự chọn học liệu'), findsNothing);
        final findAction = find.text('Tìm bài gợi ý');
        await tester.ensureVisible(findAction);
        await tester.tap(findAction);
        await tester.pumpAndSettle();
        expect(find.text('Bài phù hợp nhất'), findsOneWidget);
        expect(find.text('Bài ngữ pháp đã xác minh'), findsOneWidget);
        final open = find.text('Học ngay');
        await tester.ensureVisible(open);
        await tester.tap(open);
        await tester.pumpAndSettle();
        expect(find.text('Destination /grammar/lesson'), findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();
        expect(find.byType(AiToolDetailScreen), findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();
        expect(find.byType(AiCenterOverview), findsOneWidget);
        return;
      }
      expect(find.textContaining('chưa khả dụng', findRichText: true),
          findsWidgets);
      final cta = find.byType(FilledButton);
      await tester.ensureVisible(cta);
      await tester.tap(cta);
      await tester.pumpAndSettle();
      expect(
          find.text('Destination ${switch (tool) {
            AiTool.agent => '/profile/roadmap',
            AiTool.writing => '/writing',
            AiTool.speaking => '/speaking',
            _ => '/learning'
          }}'),
          findsOneWidget);
    });
  }

  testWidgets('History is separate; empty state opens chat without submitting',
      (tester) async {
    final router = routes();
    addTearDown(router.dispose);
    await tester.pumpWidget(
        MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Lịch sử hội thoại'), findsNothing);
    unawaited(router.push<void>('/ai/history'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có tin nhắn đã lưu'), findsOneWidget);
    await tester.tap(find.text('Tiếp tục hội thoại'));
    await tester.pumpAndSettle();
    expect(find.text('Destination /ai-tutor/chat'), findsOneWidget);
  });

  testWidgets(
      'History displays actual stored messages and clears on account switch',
      (tester) async {
    final storage = UserScopedStorage();
    await storage.run(() async => (await storage.open()).setString(
        'studydeck_ai_tutor_chat_history_v1',
        jsonEncode([
          {
            'id': 'one',
            'text': 'Private fixture question',
            'isUser': true,
            'timestamp': '2026-12-16T01:00:00.000Z',
            'modeTag': 'general'
          },
        ])));
    await tester.pumpWidget(
        MaterialApp(theme: AppTheme.lightTheme, home: const AiHistoryScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Private fixture question'), findsOneWidget);
    UserScope.instance.selectForTesting('ai-ui-owner-b');
    await tester.pumpAndSettle();
    expect(find.text('Private fixture question'), findsNothing);
  });

  for (final dark in [false, true]) {
    for (final tool in <AiTool?>[...AiTool.values, null]) {
      testWidgets('AI detail $tool fits 320dp 2x dark=$dark', (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder: (_, child) => MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: child!),
          home: AiToolDetailScreen(tool: tool),
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }
}
