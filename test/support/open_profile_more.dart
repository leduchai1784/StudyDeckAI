import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> tapProfileDestination(WidgetTester tester, String label) async {
  final target = find.text(label);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)));
  }
  await tester.pumpAndSettle();
}

/// Exercise the actual compact history destination and its skill selector.
Future<void> openProfileSkillHistory(WidgetTester tester) async {
  await tapProfileDestination(tester, 'Lịch sử bài làm');
  await tapProfileDestination(tester, 'Theo kỹ năng');
}

/// Day activity lives inside the calendar, not a duplicate Profile row.
Future<void> openProfileStudyDays(WidgetTester tester) async {
  final calendar = find.byTooltip('Xem lịch học');
  await tester.ensureVisible(calendar);
  await tester.pumpAndSettle();
  await tester.tap(calendar);
  await tester.pumpAndSettle();
  await tapProfileDestination(tester, 'Danh sách ngày học');
}
