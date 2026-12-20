import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/features/skills/reading/screens/reading_local_qa_screen.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    testWidgets('original Reading QA scores correct, wrong and blank at $width',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        const MaterialApp(home: ReadingLocalQaScreen()),
      );

      final scrollable = find.byType(Scrollable);
      Future<void> tapVisible(Finder finder) async {
        await tester.scrollUntilVisible(finder, 170, scrollable: scrollable);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      expect(find.text('A repair table at the market'), findsOneWidget);
      expect(find.textContaining('Đáp án:'), findsNothing);

      await tapVisible(find.byKey(const ValueKey('reading-local-qa-0-no')));
      await tapVisible(find.byKey(const ValueKey('reading-local-qa-0-yes')));
      await tapVisible(find.byKey(const ValueKey('reading-local-qa-1-yes')));
      expect(find.textContaining('Đáp án:'), findsNothing);
      await tapVisible(find.text('Nộp bài'));

      expect(find.text('Tổng kết bài đọc'), findsOneWidget);
      expect(find.text('Đúng 1/3 câu'), findsOneWidget);
      expect(find.text('Sai 1 • Bỏ trống 1'), findsOneWidget);
      expect(find.text('Câu 1: Đúng'), findsOneWidget);
      expect(find.text('Câu 2: Sai'), findsOneWidget);
      expect(find.text('Đáp án: Sai'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Câu 3: Bỏ trống'), 150,
          scrollable: scrollable);
      expect(find.text('Đáp án: Không có thông tin'), findsOneWidget);
      expect(find.textContaining('tình nguyện viên'), findsOneWidget);
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);

      await tapVisible(find.text('Làm lại'));
      expect(find.text('Luyện đọc thử'), findsOneWidget);
      expect(find.textContaining('Đáp án:'), findsNothing);
      await tester.scrollUntilVisible(find.text('Đã trả lời 0/3 câu'), 170,
          scrollable: scrollable);
      expect(find.text('Đã trả lời 0/3 câu'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
