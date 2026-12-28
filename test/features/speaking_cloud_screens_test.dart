import 'speaking_cloud_fixture.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_hub_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_part1_compulsory_screen.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_part2_3_screen.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_forecast_repository.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_part1_topics_screen.dart';

void main() {
  var unavailable = true;
  useSpeakingFixture(fault: () => unavailable ? 'unready' : 'none');
  testWidgets('Speaking reports Cloud failure and retries without mock topics',
      (tester) async {
    await tester.runAsync(() async {
      await tester
          .pumpWidget(const MaterialApp(home: SpeakingPart1TopicsScreen()));
      try {
        await SpeakingForecastRepository.ensureLoaded();
      } catch (_) {}
    });
    await tester.pumpAndSettle();
    expect(find.text('Không thể tải chủ đề Speaking.'), findsOneWidget);
    expect(SpeakingForecastRepository.getAllTopics(), isEmpty);
    unavailable = false;
    await tester.runAsync(() async {
      await tester.tap(find.text('Thử lại'));
      await SpeakingForecastRepository.ensureLoaded();
    });
    await tester.pumpAndSettle();
    expect(find.text('Không thể tải chủ đề Speaking.'), findsNothing);
    expect(SpeakingForecastRepository.getAllTopics().length, 112);
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'not-a-speaking-topic');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
  testWidgets('Hub counts only verified Part 1 data and refresh on return',
      (tester) async {
    unavailable = true;
    SpeakingForecastRepository.clearCache();
    await tester.runAsync(() async {
      await tester.pumpWidget(const MaterialApp(home: SpeakingHubScreen()));
      try {
        await SpeakingForecastRepository.ensureLoaded();
      } catch (_) {}
    });
    await tester.pumpAndSettle();
    expect(find.text('StudyDeck · Khởi động nói'), findsNothing);
    expect(find.text('Vòng quay chủ đề'), findsNothing);
    expect(find.text('Luyện Shadowing'), findsNothing);
    expect(find.text('2 chủ đề · 21 câu'), findsNothing);
    expect(find.text('44 chủ đề · 196 câu'), findsNothing);
    // Start the Navigator future in the widget test zone. Catalog transport
    // alone needs real async, not the route-result continuation.
    await tester.tap(find.text('Part 1 · Luyện theo chủ đề'));
    await tester.runAsync(() async {
      await tester.pump();
      try {
        await SpeakingForecastRepository.ensureLoaded();
      } catch (_) {}
    });
    await tester.pumpAndSettle();
    expect(find.text('Không thể tải chủ đề Speaking.'), findsOneWidget);
    unavailable = false;
    await tester.runAsync(() async {
      await tester.tap(find.text('Thử lại'));
      await SpeakingForecastRepository.ensureLoaded();
    });
    await tester.pumpAndSettle();
    expect(SpeakingForecastRepository.getAllTopics(), hasLength(112));
    expect(find.text('44 chủ đề · Quý 3/2026'), findsOneWidget);
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    // Flush the real async route completion as well, then render the rebuild.
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.byType(SpeakingPart1TopicsScreen), findsNothing);
    expect(find.byType(SpeakingHubScreen), findsOneWidget);
    expect(find.text('StudyDeck · Khởi động nói'), findsNothing);
    expect(find.text('Vòng quay chủ đề'), findsNothing);
    expect(find.text('Luyện Shadowing'), findsNothing);
    expect(find.text('2 chủ đề · 21 câu'), findsOneWidget);
    expect(find.text('44 chủ đề · 196 câu'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
      testWidgets('Speaking catalog CTA, empty and detailed contrast $width $brightness',
          (tester) async {
        unavailable = false;
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final theme = brightness == Brightness.dark
            ? AppTheme.darkTheme : AppTheme.lightTheme;
        void readable(Color foreground, Color background, double minimum) {
          final values = [foreground.computeLuminance(), background.computeLuminance()]..sort();
          expect((values.last + 0.05) / (values.first + 0.05),
              greaterThanOrEqualTo(minimum));
        }
        Color backgroundOf(Finder target) {
          final boxes = tester.widgetList<Container>(find.ancestor(
              of: target, matching: find.byType(Container)));
          return boxes.map((box) => box.color ??
              (box.decoration is BoxDecoration
                  ? (box.decoration as BoxDecoration).color : null))
              .whereType<Color>().first;
        }
        Future<void> mount(Widget screen) async {
          await tester.runAsync(() async {
            await tester.pumpWidget(MaterialApp(theme: theme, home: screen));
            await SpeakingForecastRepository.ensureLoaded();
          });
          await tester.pumpAndSettle();
        }
        for (final screen in [const SpeakingPart1CompulsoryScreen(),
            const SpeakingPart1TopicsScreen(), const SpeakingPart23Screen()]) {
          await mount(screen);
          final cta = find.text('Luyện tập').first;
          final button = find.ancestor(of: cta, matching: find.byType(ElevatedButton));
          final style = tester.widget<ElevatedButton>(button).style!;
          final background = style.backgroundColor!.resolve({})!;
          readable(tester.widget<Text>(cta).style!.color!, background, 4.5);
          readable(style.foregroundColor!.resolve({})!, background, 3);
          if (screen is SpeakingPart23Screen) {
            final detail = find.text('Xem đề').first;
            await tester.ensureVisible(detail);
            await tester.tap(detail);
            await tester.pumpAndSettle();
            final question = find.byKey(const ValueKey('speaking-part23-question-number-1'));
            await tester.ensureVisible(question);
            readable(tester.widget<Text>(question).style!.color!, backgroundOf(question), 4.5);
            Navigator.of(tester.element(question)).pop();
            await tester.pumpAndSettle();
          }
          if (screen is! SpeakingPart1CompulsoryScreen) {
            final search = find.byType(TextField);
            await tester.ensureVisible(search);
            await tester.enterText(search, 'not-a-speaking-topic');
            FocusManager.instance.primaryFocus?.unfocus();
            await tester.pumpAndSettle();
            final empty = find.textContaining('Không tìm thấy chủ đề nào');
            readable(tester.widget<Text>(empty).style!.color!, backgroundOf(empty), 4.5);
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        }
      });
    }
  }

}
