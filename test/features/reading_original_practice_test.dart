import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/skills/reading/screens/cloud_reading_screen.dart';
import 'package:studydeck_ai/features/skills/reading/screens/reading_original_practice_screen.dart';

import 'cloud_reading_screen_test.dart' show FixtureReadingService;

void main() {
  for (final (width, dark) in [(320.0, false), (390.0, true)]) {
    testWidgets('Default Reading never substitutes an archived exercise $width $dark', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      for (final service in [FixtureReadingService()..fail = true,
          FixtureReadingService()..empty = true, FixtureReadingService()]) {
        await tester.pumpWidget(MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          home: CloudReadingScreen(key: UniqueKey(), service: service),
        ));
        await tester.pumpAndSettle();
        for (final key in ['reading-original-entry','reading-original-extended-entry','reading-original-typed-entry']) {
          expect(find.byKey(ValueKey(key)), findsNothing);
        }
        if (!service.fail && !service.empty) {
          expect(find.byKey(const ValueKey('reading-book-10')), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      }
    });
  }

  void expectContrast(LinearProgressIndicator bar) {
    expect(bar.color, isNotNull);
    expect(bar.backgroundColor, isNotNull);
    final fill = bar.color!.computeLuminance();
    final track = bar.backgroundColor!.computeLuminance();
    final contrast = fill > track ? (fill + .05) / (track + .05) : (track + .05) / (fill + .05);
    expect(contrast, greaterThanOrEqualTo(3));
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
    testWidgets('catalog Reading practice is scored and retryable at $width (dark=$dark)',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final service = FixtureReadingService()..fail = width == 320;
      await tester.pumpWidget(MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        home: CloudReadingScreen(archivedFixtureSizes: const {6, 15, 40}, service: service),
        builder: (_, child) => MediaQuery(
          data: MediaQueryData.fromView(tester.view).copyWith(
            textScaler: const TextScaler.linear(1.5),
          ),
          child: child!,
        ),
      ));
      await tester.pumpAndSettle();
      if (service.fail) {
        expect(find.text('Không thể tải danh sách Reading.'), findsOneWidget);
      } else {
        expect(find.text('Cambridge IELTS 10'), findsOneWidget);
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
      final passageList = find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first;
      await tester.drag(find.byType(ListView), const Offset(0, -280));
      await tester.pumpAndSettle();
      final passageOffset = tester.state<ScrollableState>(passageList).position.pixels;
      if (tester.state<ScrollableState>(passageList).position.maxScrollExtent > 0) {
        expect(passageOffset, greaterThan(0));
      }
      await tap(find.byKey(const ValueKey('reading-original-questions')));
      final correct =
          find.byKey(const ValueKey('reading-original-answer-0-1'));
      final wrong = find.byKey(const ValueKey('reading-original-answer-1-0'));
      await tapInList(correct);
      final selected = tester.widget<ChoiceChip>(correct);
      expect(selected.selected, isTrue);
      expect(selected.selectedColor, AppColors.sky);
      expect(selected.checkmarkColor, AppColors.ink);
      expectContrast(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)));
      await tap(find.byKey(const ValueKey('reading-original-passage')));
      expect(tester.state<ScrollableState>(passageList).position.pixels,
          closeTo(passageOffset, 5));
      tester.state<ScrollableState>(passageList).position.jumpTo(0);
      await tester.pumpAndSettle();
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
      expect(find.text('17%'), findsOneWidget);
      expectContrast(tester.widget<LinearProgressIndicator>(
          find.byKey(const ValueKey('reading-original-score-progress'))));
      Future<void> openReview(int index) async =>
          tapInList(find.byKey(ValueKey('reading-original-review-question-$index')));
      await openReview(0);
      expect(find.text('Câu 1 · Đúng'), findsOneWidget);
      expectContrast(tester.widget<LinearProgressIndicator>(
          find.byKey(const ValueKey('reading-original-focused-progress'))));
      expect(find.text('Đáp án: Twelve'), findsOneWidget);
      await tapInList(find.text('Xem đoạn bài đọc'));
      expect(find.text('A library for bicycles'), findsOneWidget);
      await tap(find.byTooltip('Quay lại'));
      expect(find.text('Câu 1 · Đúng'), findsOneWidget);
      final next = find.text('Câu tiếp theo').hitTestable();
      // Deliver two taps before the next question has painted. Both callbacks
      // belong to the same rendered review question.
      await tester.tap(next);
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(find.text('Câu 2 · Sai'), findsOneWidget);
      await tap(find.byTooltip('Quay lại'));
      await openReview(1);
      expect(find.text('Câu 2 · Sai'), findsOneWidget);
      expect(find.text('Đáp án: The bicycle key'), findsOneWidget);
      await tap(find.byTooltip('Quay lại'));
      await openReview(4);
      expect(find.text('Câu 5 · Bỏ trống'), findsOneWidget);
      await tester.tap(next);
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(find.text('Câu 6 · Bỏ trống'), findsOneWidget);
      expect(find.text('Đáp án: Không có thông tin'), findsOneWidget);
      final finish = find.text('Về tổng kết').hitTestable();
      await tester.tap(finish);
      await tester.tap(finish);
      await tester.pumpAndSettle();
      expect(find.text('Tổng kết bài đọc'), findsOneWidget);
      // The summary intentionally restores its previous deep scroll offset.
      // Bring the score card back into the viewport before verifying it.
      final score = find.text('Đúng 1/6 câu');
      await tester.scrollUntilVisible(
        score,
        -160,
        scrollable: find
            .descendant(of: find.byType(ListView), matching: find.byType(Scrollable))
            .first,
      );
      await tester.pumpAndSettle();
      expect(score, findsOneWidget);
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
