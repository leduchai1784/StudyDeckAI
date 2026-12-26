import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/models/material_progress.dart';
import 'package:studydeck_ai/shared/widgets/material_progress_widgets.dart';

double _contrast(Color first, Color second) {
  final a = first.computeLuminance(), b = second.computeLuminance();
  return a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
}

void main() {
  for (final dark in [false, true]) {
    for (final width in [320.0, 390.0]) {
      testWidgets(
          'module card progress preserves known counts and visible track dark=$dark width=$width',
          (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final theme = dark ? AppTheme.darkTheme : AppTheme.lightTheme;
        final colors = theme.colorScheme;
        Future<void> render(MaterialModuleProgress module) async {
          await tester.pumpWidget(MaterialApp(
              theme: theme,
              builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                      textScaler: TextScaler.linear(width == 320 ? 1.5 : 1)),
                  child: child!),
              home: Scaffold(
                  body: SingleChildScrollView(
                      child: ModuleProgressCard(
                          data: module, onTap: () {})))));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }

        for (final module in MaterialModule.values) {
          MaterialActivity activity(String id, MaterialProgressStatus status,
                  int done) =>
              MaterialActivity(
                  id: id, module: module, title: 'Fixture lesson',
                  status: status, done: done, total: 1);
          await render(MaterialModuleProgress(module, [
            activity('complete', MaterialProgressStatus.completed, 1),
            activity('new', MaterialProgressStatus.notStarted, 0),
          ]));
          final progress = find.byType(LinearProgressIndicator);
          final bar = tester.widget<LinearProgressIndicator>(progress);
          expect(bar.value, .5);
          expect(find.text('50%'), findsOneWidget);
          expect(bar.color, materialArea(module).foregroundFor(tester.element(progress)));
          expect(bar.backgroundColor,
              dark ? colors.surfaceContainerHighest : colors.outlineVariant);
          if (dark) {
            expect(_contrast(bar.color!, bar.backgroundColor!),
                greaterThanOrEqualTo(3), reason: module.name);
          }

          await render(MaterialModuleProgress(module, [
            activity('zero', MaterialProgressStatus.notStarted, 0),
          ]));
          expect(tester.widget<LinearProgressIndicator>(progress).value, 0);
          expect(find.text('0%'), findsOneWidget);

          await render(MaterialModuleProgress(module, const []));
          expect(progress, findsNothing);
          expect(find.text('Chưa xác định tiến độ'), findsOneWidget);
          expect(find.text('0%'), findsNothing);
        }
      });
    }
  }
}
