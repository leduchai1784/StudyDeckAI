import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/shared/widgets/studydeck_logo_header.dart';

double _contrast(Color first, Color second) {
  final a = first.computeLuminance(), b = second.computeLuminance();
  return a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
}

void main() {
  for (final dark in [false, true]) {
    for (final width in [320.0, 390.0]) {
      testWidgets('full logo fallback on light backing contrasts dark=$dark width=$width',
          (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final theme = dark ? AppTheme.darkTheme : AppTheme.lightTheme;
        Widget host(Widget child) => MaterialApp(
            theme: theme,
            builder: (context, body) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(width == 320 ? 1.5 : 1)),
                child: body!),
            home: Scaffold(body: child));
        await tester.pumpWidget(host(const StudyDeckLogoHeader()));
        await tester.pumpAndSettle();
        final logo = tester.widget<Image>(find.byType(Image).first);
        // Same light backing as onboarding; call the real asset-error
        // callback with a synthetic failure, without touching logo assets.
        await tester.pumpWidget(host(Container(
            color: AppColors.background,
            child: Builder(builder: (context) => logo.errorBuilder!(
                context, StateError('fixture full logo unavailable'), null)))));
        await tester.pumpAndSettle();
        final label = find.text('StudyDeck');
        final foreground = tester.widget<RichText>(
            find.descendant(of: label, matching: find.byType(RichText)))
            .text.style!.color!;
        final container =
            tester.element(label).findAncestorWidgetOfExactType<Container>()!;
        final background = (container.decoration! as BoxDecoration).color!;
        expect(background, theme.scaffoldBackgroundColor);
        expect(_contrast(foreground, background), greaterThanOrEqualTo(4.5));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
