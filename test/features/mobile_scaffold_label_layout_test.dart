import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/shared/layouts/mobile_scaffold.dart';

void main() {
  const labels = ['Trang chủ', 'Học tập', 'AI', 'Cá nhân'];
  const paths = ['/home', '/learning', '/ai', '/profile'];

  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 1.3, 1.5]) {
      for (final dark in [false, true]) {
        testWidgets('Shell labels at $width dp, $scale scale, dark=$dark',
            (tester) async {
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.runAsync(() async {
            final font = FontLoader('BeVietnamPro');
            for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
              font.addFont(rootBundle
                  .load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
            }
            await font.load();
          });
          final router = GoRouter(
            initialLocation: paths.first,
            routes: [
              StatefulShellRoute.indexedStack(
                builder: (_, __, shell) =>
                    MobileScaffold(navigationShell: shell),
                branches: [
                  for (final path in paths)
                    StatefulShellBranch(routes: [
                      GoRoute(
                        path: path,
                        builder: (_, __) => Center(child: Text('Page $path')),
                      ),
                    ]),
                ],
              ),
            ],
          );
          addTearDown(router.dispose);
          await tester.pumpWidget(MaterialApp.router(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            routerConfig: router,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
          ));
          await tester.pumpAndSettle();
          final bar = find.byType(NavigationBar);
          expect(bar, findsOneWidget);
          final barRect = tester.getRect(bar);
          expect(find.byType(NavigationDestination), findsNWidgets(4));
          final slotWidth = barRect.width / labels.length;
          double? baseline;
          for (var index = 0; index < labels.length; index++) {
            final label = find.descendant(
              of: bar,
              matching: find.text(labels[index]),
            );
            expect(label, findsOneWidget);
            final rect = tester.getRect(label);
            final slotLeft = barRect.left + slotWidth * index;
            // Keep a visible gutter within every destination even at the
            // accessibility scaling that crowded the Android walkthrough.
            expect(rect.left, greaterThanOrEqualTo(slotLeft + 4 - 0.01),
                reason: '${labels[index]} left inset');
            expect(rect.right,
                lessThanOrEqualTo(slotLeft + slotWidth - 4 + 0.01),
                reason: '${labels[index]} right inset');
            final rendered = tester.widget<Text>(label).style!.fontSize!;
            final labelScaler = MediaQuery.textScalerOf(tester.element(label));
            if (scale > 1) {
              expect(labelScaler.scale(rendered), greaterThan(12),
                  reason: 'Large text must remain larger than the base size');
            }
            final paragraph = tester.renderObject<RenderParagraph>(label);
            expect(paragraph.didExceedMaxLines, isFalse);
            final line = paragraph.getBoxesForSelection(
              TextSelection(baseOffset: 0, extentOffset: labels[index].length),
            );
            expect(line, isNotEmpty);
            for (final box in line) {
              expect(box.top, closeTo(line.first.top, 0.5),
                  reason: 'Label must stay on one aligned line');
            }
            baseline ??= rect.top;
            expect(rect.top, closeTo(baseline, 0.5));
            final destination =
                find.byType(NavigationDestination).at(index);
            expect(tester.getSize(destination).shortestSide,
                greaterThanOrEqualTo(48));
            expect(rect.top, greaterThan(barRect.top));
            expect(rect.bottom, lessThanOrEqualTo(barRect.bottom));
          }
          for (var index = 1; index < labels.length; index++) {
            await tester.tap(find.descendant(
                of: bar, matching: find.text(labels[index])));
            await tester.pumpAndSettle();
            expect(router.state.uri.path, paths[index]);
            expect(tester.widget<NavigationBar>(bar).selectedIndex, index);
            expect(find.text('Page ${paths[index]}'), findsOneWidget);
          }
          await tester.tap(find.descendant(
              of: bar, matching: find.text(labels.first)));
          await tester.pumpAndSettle();
          expect(router.state.uri.path, paths.first);
          expect(tester.widget<NavigationBar>(bar).selectedIndex, 0);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        });
      }
    }
  }
}
