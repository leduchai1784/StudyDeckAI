import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/shared/widgets/foundation_buttons.dart';

List<SemanticsData> _semantics(WidgetTester tester) {
  final root = tester.binding.renderViews.single.owner!.semanticsOwner!
      .rootSemanticsNode!;
  final result = <SemanticsData>[];
  void walk(SemanticsNode node) {
    result.add(node.getSemanticsData());
    node.visitChildren((child) {
      walk(child);
      return true;
    });
  }

  walk(root);
  return result;
}

void main() {
  for (final secondary in [false, true]) {
    for (final width in [320.0, 390.0]) {
      testWidgets(
          '${secondary ? 'secondary' : 'primary'} button has one action role at $width',
          (tester) async {
        final semantics = tester.ensureSemantics();
        try {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 640);
          addTearDown(tester.view.reset);
          var calls = 0;
          Widget action(String label, VoidCallback? onPressed,
                  {bool loading = false}) =>
              secondary
                  ? SecondaryButton(
                      label: label, onPressed: onPressed, loading: loading)
                  : PrimaryButton(
                      label: label, onPressed: onPressed, loading: loading);

          await tester.pumpWidget(MaterialApp(
            theme: width == 320 ? AppTheme.darkTheme : AppTheme.lightTheme,
            builder: (_, child) => MediaQuery(
              data: MediaQueryData.fromView(tester.view).copyWith(
                  textScaler: TextScaler.linear(width == 320 ? 1.5 : 1)),
              child: child!,
            ),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    action('Bắt đầu', () => calls++),
                    action('Không khả dụng', null),
                    action('Xác nhận', () => calls++, loading: true),
                  ],
                ),
              ),
            ),
          ));
          await tester.pump();
          final nodes = _semantics(tester);
          final buttons =
              nodes.where((node) => node.flagsCollection.isButton).toList();
          expect(buttons, hasLength(3),
              reason: 'Each Material control must expose only one button node');
          SemanticsData labelled(String label) =>
              buttons.singleWhere((node) => node.label.contains(label));
          final enabled = labelled('Bắt đầu');
          final disabled = labelled('Không khả dụng');
          final loading = labelled('Xác nhận');
          expect(enabled.flagsCollection.isEnabled, ui.Tristate.isTrue);
          expect(enabled.hasAction(ui.SemanticsAction.tap), isTrue);
          for (final node in [disabled, loading]) {
            expect(node.flagsCollection.isEnabled, ui.Tristate.isFalse);
            expect(node.hasAction(ui.SemanticsAction.tap), isFalse);
          }
          expect(nodes.any((node) =>
              node.flagsCollection.isLiveRegion &&
              node.label.contains('Xác nhận') &&
              node.label.contains('Đang tải')), isTrue);
          await tester.tap(find.text('Bắt đầu'));
          await tester.tap(find.text('Không khả dụng'), warnIfMissed: false);
          final loadingFinder =
              find.byType(secondary ? OutlinedButton : FilledButton).last;
          await tester.tap(loadingFinder, warnIfMissed: false);
          await tester.pump();
          expect(calls, 1);
          for (final button in find.byType(
              secondary ? OutlinedButton : FilledButton).evaluate()) {
            final render = button.renderObject as RenderBox;
            expect(render.size.height, greaterThanOrEqualTo(48));
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        } finally {
          semantics.dispose();
        }
      });
    }
  }
}
