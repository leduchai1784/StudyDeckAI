import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/flashcard/screens/personal_decks_screen.dart';
import 'package:studydeck_ai/shared/widgets/studydeck_policy.dart';
import 'package:studydeck_ai/shared/widgets/confirm_sign_out.dart';

void main() {
  for (final dark in [false, true]) {
    for (final width in [320, 390]) {
      testWidgets('Policy, sign out and deck editor dark=$dark width=$width',
          (t) async {
        SharedPreferences.setMockInitialValues({});
        UserScope.instance.selectForTesting('layout');
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(width.toDouble(), width == 320 ? 568 : 844);
        addTearDown(t.view.reset);
        await t.pumpWidget(MaterialApp(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            home: const PersonalDecksScreen()));
        await t.pumpAndSettle();
        final context = t.element(find.byType(PersonalDecksScreen));
        for (final policy in StudyDeckPolicy.values) {
          policy.show(context);
          await t.pumpAndSettle();
          await t.ensureVisible(find.text('Đã hiểu'));
          await t.pumpAndSettle();
          await t.tap(find.text('Đã hiểu'));
          await t.pumpAndSettle();
          expect(find.text('Đã hiểu'), findsNothing);
        }
        confirmSignOut(context);
        await t.pumpAndSettle();
        await t.tap(find.text('Hủy'));
        await t.pumpAndSettle();
        expect(find.text('Đăng xuất?'), findsNothing);
        await t.tap(find.byTooltip('Tạo Deck mới'));
        await t.pumpAndSettle();
        t.view.viewInsets = const FakeViewPadding(bottom: 280);
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextField).first, 'English');
        await t.pumpAndSettle();
        await t.ensureVisible(find.text('Tạo Bộ Thẻ Mới'));
        await t.pumpAndSettle();
        expect(t.getBottomLeft(find.text('Tạo Bộ Thẻ Mới')).dy,
            lessThanOrEqualTo(t.view.physicalSize.height - 280));
        expect(t.takeException(), isNull);
      });
    }
  }
}
