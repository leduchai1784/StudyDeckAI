import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/grammar/widgets/grammar_learnhub_lesson.dart';
import 'package:studydeck_ai/features/grammar/widgets/grammar_learnhub_question.dart';
import 'package:studydeck_ai/features/grammar/widgets/grammar_learnhub_results.dart';
import 'package:studydeck_ai/shared/widgets/learn_hub.dart';

void main() {
  Widget page(Widget child, {bool dark = false, double scale = 1}) =>
      MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Scaffold(
              body: SingleChildScrollView(
                  padding: const EdgeInsets.all(16), child: child)),
        ),
      );

  testWidgets('Hint needs explicit copy and owner-controlled expansion',
      (tester) async {
    var toggles = 0;
    Future<void> show(String? hint, bool visible) =>
        tester.pumpWidget(page(GrammarQuestionCard(
            prompt: 'The library is ___ today.',
            hint: hint,
            hintVisible: visible,
            onToggleHint: () => toggles++)));
    await show('  ', true);
    expect(find.byType(TextButton), findsNothing);
    const hint = 'Tìm hai đối tượng được so sánh.';
    await show(hint, false);
    expect(find.byIcon(Icons.lightbulb_outline_rounded), findsOneWidget);
    expect(tester.getSize(find.byType(TextButton)).height,
        greaterThanOrEqualTo(48));
    await tester.tap(find.text('Gợi ý'));
    await tester.pump();
    expect(toggles, 1);
    expect(find.text(hint), findsNothing);
    await show(hint, true);
    expect(find.text(hint), findsOneWidget);
    await tester.tap(find.text('Ẩn gợi ý'));
    expect(toggles, 2);
  });

  for (final dark in [true, false]) {
    testWidgets('Selected is sky, results use text and icons, dark=$dark',
        (tester) async {
      var taps = 0;
      Future<void> show(GrammarOptionState state) => tester.pumpWidget(page(
          GrammarOptionTile(
              label: 'A', answer: 'quieter', state: state, onTap: () => taps++),
          dark: dark));
      await show(GrammarOptionState.selected);
      final tile = find.byType(GrammarOptionTile);
      expect(
          tester
              .widget<Material>(
                  find.descendant(of: tile, matching: find.byType(Material)))
              .color,
          LearnHub.sky);
      expect(
          tester.widget<Text>(find.text('quieter')).style!.color, LearnHub.ink);
      expect(
          tester
              .widget<Semantics>(find.byWidgetPredicate(
                  (w) => w is Semantics && w.properties.label == 'A. quieter'))
              .properties
              .selected,
          isTrue);
      expect(find.text('Đáp án đúng'), findsNothing);
      await tester.tap(find.text('quieter'));
      expect(taps, 1);
      await show(GrammarOptionState.selectedWrong);
      expect(find.byIcon(Icons.cancel_outlined), findsOneWidget);
      expect(find.text('Chưa đúng'), findsOneWidget);
      await tester.tap(find.text('quieter'));
      await show(GrammarOptionState.correct);
      expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
      expect(find.text('Đáp án đúng'), findsOneWidget);
      await tester.tap(find.text('quieter'));
      expect(taps, 1);
    });
  }

  testWidgets('Lesson, summary and retry wrap at 320dp with double text',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const title = 'So sánh hai địa điểm';
    await tester.pumpWidget(page(
        const Column(children: [
          GrammarLessonHeader(title: title, subtitle: 'Comparative adjectives'),
          GrammarSummaryCard(title: title, correct: 2, total: 3, wrongCount: 1),
          GrammarWrongReview(
              position: 1,
              total: 1,
              question: GrammarQuestionCard(
                  prompt: 'The library is ___ on Tuesdays than on Saturdays.'),
              options: [
                GrammarOptionTile(
                    label: 'A',
                    answer: 'more quieter',
                    state: GrammarOptionState.selectedWrong,
                    onTap: null)
              ],
              feedback: Text('Dùng quieter than.')),
        ]),
        scale: 2));
    expect(find.text('Đúng 2/3 câu'), findsOneWidget);
    expect(find.text('1 câu chưa đúng'), findsOneWidget);
    expect(find.text('Dùng quieter than.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(page(const GrammarSummaryCard(
        title: title, correct: 3, total: 3, wrongCount: 0)));
    expect(find.text('Bạn đã làm đúng tất cả'), findsOneWidget);
  });

  testWidgets('Incomplete or empty results never imply a perfect score',
      (tester) async {
    for (final (correct, total) in [(0, 0), (0, 3), (2, 3)]) {
      await tester.pumpWidget(page(GrammarSummaryCard(
          title: 'So sánh', correct: correct, total: total, wrongCount: 0)));
      expect(find.text('Chưa có kết quả đầy đủ.'), findsOneWidget);
      expect(find.text('Bạn đã làm đúng tất cả'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.textContaining('Đúng '), findsNothing);
    }
  });
}
