import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:studydeck_ai/app/routes/user_routes.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/ai_tutor/screens/ai_tool_detail_screen.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_forecast_repository.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_hub_screen.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_part1_compulsory_screen.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_part1_topics_screen.dart';

import 'speaking_cloud_fixture.dart';

void main() {
  useSpeakingFixture();
  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      for (final competing in [false, true]) {
        testWidgets(
            'Speaking hub opens first child only $width dark=$dark competing=$competing',
            (tester) async {
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester
              .runAsync(() => SpeakingForecastRepository.ensureLoaded());
          final router =
              GoRouter(initialLocation: '/speaking', routes: userRoutes);
          addTearDown(router.dispose);
          await tester.pumpWidget(MaterialApp.router(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
          ));
          await tester.pumpAndSettle();
          final basic = find.widgetWithText(InkWell, 'Part 1 · Chủ đề cơ bản');
          final topics =
              find.widgetWithText(InkWell, 'Part 1 · Luyện theo chủ đề');
          await tester.ensureVisible(basic);
          await tester.pumpAndSettle();
          expect(basic.hitTestable(), findsOneWidget);
          if (competing) expect(topics.hitTestable(), findsOneWidget);
          final first = tester.getCenter(basic);
          final second = competing ? tester.getCenter(topics) : first;
          await tester.tapAt(first);
          await tester.tapAt(second);
          await tester.pumpAndSettle();
          expect(find.byType(SpeakingPart1CompulsoryScreen), findsOneWidget);
          expect(find.byType(SpeakingPart1TopicsScreen), findsNothing);
          await tester.tap(find.byTooltip('Quay lại'));
          await tester.pumpAndSettle();
          expect(find.byType(SpeakingHubScreen), findsOneWidget);
          expect(find.byType(SpeakingPart1CompulsoryScreen), findsNothing);
          await tester.ensureVisible(topics);
          await tester.pumpAndSettle();
          await tester.tap(topics.hitTestable());
          await tester.pumpAndSettle();
          expect(find.byType(SpeakingPart1TopicsScreen), findsOneWidget);
          await tester.tap(find.byTooltip('Quay lại'));
          await tester.pumpAndSettle();
          expect(find.byType(SpeakingHubScreen), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        });
      }
    }
  }
  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets('Speaking AI launch one Back at $width dark=$dark',
          (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.runAsync(() => SpeakingForecastRepository.ensureLoaded());
        final router =
            GoRouter(initialLocation: '/speaking', routes: userRoutes);
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
        ));
        await tester.pumpAndSettle();
        final tile = find.widgetWithText(InkWell, 'Chấm Speaking AI');
        await tester.ensureVisible(tile);
        await tester.pumpAndSettle();
        expect(tile.hitTestable(), findsOneWidget);
        await tester.tap(tile);
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(
            tester
                .widget<AiToolDetailScreen>(find.byType(AiToolDetailScreen))
                .tool,
            AiTool.speaking);
        expect(
            find.textContaining(
                'Chấm điểm và phản hồi bài nói bằng AI chưa khả dụng'),
            findsOneWidget);
        await tester.tap(find.byTooltip('Quay lại'));
        await tester.pumpAndSettle();
        expect(find.byType(SpeakingHubScreen), findsOneWidget);
        expect(find.byType(AiToolDetailScreen), findsNothing);
        await tester.ensureVisible(tile);
        await tester.pumpAndSettle();
        await tester.tap(tile.hitTestable());
        await tester.pumpAndSettle();
        expect(find.byType(AiToolDetailScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
}
