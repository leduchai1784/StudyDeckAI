import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/features/skills/reading/screens/cloud_reading_screen.dart';
import 'package:studydeck_ai/features/skills/reading/screens/reading_original_practice_screen.dart';

import 'cloud_reading_screen_test.dart' show FixtureReadingService;

void main() {
  for (final width in [320.0, 390.0]) {
    testWidgets('catalog Reading practice is scored and retryable at $width',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final service = FixtureReadingService()..fail = width == 320;
      await tester.pumpWidget(MaterialApp(
        home: CloudReadingScreen(service: service),
        builder: (_, child) => MediaQuery(
          data: MediaQueryData.fromView(tester.view).copyWith(
            textScaler: TextScaler.linear(width == 320 ? 1.4 : 1.0),
          ),
          child: child!,
        ),
      ));
      await tester.pumpAndSettle();
      if (service.fail) {
        expect(find.text('Không thể tải danh sách Reading.'), findsOneWidget);
      } else {
        expect(find.text('Cambridge 10 · Test 1'), findsOneWidget);
      }

      Future<void> tap(Finder finder) async {
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Future<void> tapInList(Finder finder) async {
        await tester.scrollUntilVisible(
          finder,
          160,
          scrollable: find
              .descendant(
                  of: find.byType(ListView), matching: find.byType(Scrollable))
              .first,
        );
        await tester.pumpAndSettle();
        await tap(finder.hitTestable());
      }

      await tap(find.byKey(const ValueKey('reading-original-entry')));
      expect(find.text('A library for bicycles'), findsOneWidget);
      await tap(find.byKey(const ValueKey('reading-original-questions')));
      final correct =
          find.byKey(const ValueKey('reading-original-answer-0-1'));
      final wrong = find.byKey(const ValueKey('reading-original-answer-1-0'));
      await tapInList(correct);
      expect(tester.widget<ChoiceChip>(correct).selected, isTrue);
      await tap(find.byKey(const ValueKey('reading-original-passage')));
      expect(find.text('A library for bicycles'), findsOneWidget);
      expect(find.textContaining('Đáp án:'), findsNothing);
      await tap(find.byKey(const ValueKey('reading-original-questions')));
      expect(tester.widget<ChoiceChip>(correct).selected, isTrue);
      await tap(find.text('Câu tiếp').hitTestable());
      await tapInList(wrong);
      await tap(find.text('Câu trước').hitTestable());
      expect(tester.widget<ChoiceChip>(correct).selected, isTrue);
      for (var i = 0; i < 5; i++) {
        await tap(find.text('Câu tiếp').hitTestable());
      }
      await tap(find.text('Nộp bài').hitTestable());
      expect(find.text('Còn 4 câu bỏ trống.'), findsOneWidget);
      await tap(find.text('Làm tiếp'));
      expect(find.text('Tổng kết bài đọc'), findsNothing);

      await tap(find.text('Nộp bài').hitTestable());
      await tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.text('Nộp bài')));
      expect(find.text('Tổng kết bài đọc'), findsOneWidget);
      expect(find.text('Đúng 1/6 câu'), findsOneWidget);
      expect(find.text('Sai 1 • Bỏ trống 4'), findsOneWidget);
      expect(find.text('Câu 1 · Đúng'), findsOneWidget);
      expect(find.text('Đáp án: Twelve'), findsOneWidget);
      final listScroll = find
          .descendant(
              of: find.byType(ListView), matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(find.text('Câu 2 · Sai'), 120,
          scrollable: listScroll);
      expect(find.text('Đáp án: The bicycle key'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Câu 6 · Bỏ trống'), 120,
          scrollable: listScroll);
      expect(find.text('Đáp án: Không có thông tin'), findsOneWidget);
      await tapInList(find.text('Luyện lại'));
      expect(find.text('A library for bicycles'), findsOneWidget);
      await tap(find.byKey(const ValueKey('reading-original-questions')));
      expect(tester.widget<ChoiceChip>(correct).selected, isFalse);
      expect(find.textContaining('Đã trả lời 0/6'), findsOneWidget);
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
      expect(service.detailCalls, 0);
      await tap(find.byTooltip('Quay lại'));
      expect(find.byKey(const ValueKey('reading-original-entry')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('native keyboard traversal can select a Reading option',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(home: ReadingOriginalPracticeScreen()),
    );
    await tester.tap(find.byKey(const ValueKey('reading-original-questions')));
    await tester.pumpAndSettle();

    const choiceKey = ValueKey('reading-original-answer-0-0');
    Key? focusedChoice() => FocusManager.instance.primaryFocus?.context
        ?.findAncestorWidgetOfExactType<ChoiceChip>()
        ?.key;
    for (var i = 0; i < 12 && focusedChoice() != choiceKey; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
    }
    expect(focusedChoice(), choiceKey);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(find.byKey(choiceKey)).selected, isTrue);
  });
}
