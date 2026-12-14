import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/flashcard/screens/create_flashcard_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('keyboard-sizing-test');
  });
  for (final size in const [
    Size(320, 568),
    Size(360, 640),
    Size(360, 800),
    Size(375, 812),
    Size(390, 844),
    Size(412, 915),
    Size(430, 932),
    Size(800, 1280)
  ]) {
    for (final scale in [1.0, 1.3, 1.5, 2.0]) {
      testWidgets('Create card keyboard and safe area $size scale $scale',
          (tester) async {
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = size * 2;
        tester.view.padding = const FakeViewPadding(top: 48, bottom: 48);
        tester.view.viewPadding = const FakeViewPadding(top: 48, bottom: 48);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPadding);
        addTearDown(tester.view.resetViewPadding);
        addTearDown(tester.view.resetViewInsets);
        await tester.runAsync(() async {
          await tester.pumpWidget(MaterialApp(
              theme: AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!),
              home: const CreateFlashcardScreen()));
          await Future<void>.delayed(const Duration(milliseconds: 80));
        });
        await tester.pumpAndSettle();
        final field = find.byType(TextFormField).last;
        tester.view.viewInsets = const FakeViewPadding(bottom: 560);
        await tester.pumpAndSettle();
        await tester.ensureVisible(field);
        await tester.pumpAndSettle();
        await tester.enterText(field,
            'Ví dụ tiếng Việt dài trong ô nhập liệu khi bàn phím đang mở.');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final rect = tester.getRect(field);
        expect(rect.bottom, lessThanOrEqualTo(size.height - 280 + 1));
        expect(rect.top, greaterThanOrEqualTo(24));
      });
    }
  }
}
