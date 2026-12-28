import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Open the temporary legacy-access group, while keeping the real compact
/// landing as the initial state under test.
Future<void> openProfileMore(WidgetTester tester) async {
  if (find.text('Lộ trình & học liệu').evaluate().isNotEmpty) return;
  final more = find.byKey(const ValueKey('profile-legacy-more'));
  await tester.ensureVisible(more);
  await tester.pumpAndSettle();
  await tester.tap(more);
  // Give fixture SDK requests real async time before settling animations.
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)));
  }
  await tester.pumpAndSettle();
}
