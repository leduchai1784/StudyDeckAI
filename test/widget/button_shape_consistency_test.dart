import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/flashcard/widgets/cefr_exercise_controls.dart';

void main() {
  testWidgets('app and CEFR button styles share the same corner radius',
      (tester) async {
    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: Builder(builder: (context) {
          final active = Theme.of(context);
          for (final style in [
            active.filledButtonTheme.style!,
            active.outlinedButtonTheme.style!,
            active.elevatedButtonTheme.style!,
            active.textButtonTheme.style!,
            active.iconButtonTheme.style!,
            cefrHubButtonStyle(context),
            cefrHubButtonStyle(context, compact: true),
          ]) {
            for (final states in [
              <WidgetState>{},
              {WidgetState.disabled},
              {WidgetState.pressed},
            ]) {
              final shape = style.shape!.resolve(states)!;
              expect(shape, isA<RoundedRectangleBorder>());
              expect((shape as RoundedRectangleBorder).borderRadius,
                  const BorderRadius.all(Radius.circular(AppRadius.button)));
            }
          }
          return const SizedBox.shrink();
        }),
      ));
      expect(tester.takeException(), isNull);
    }
  });
}
