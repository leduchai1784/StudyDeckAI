import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/skills/writing/models/writing_model.dart';
import 'package:studydeck_ai/features/skills/writing/screens/writing_tests_list_screen.dart';

WritingPrompt item(String id, WritingTaskType type) => WritingPrompt(
    id: id,
    taskType: type,
    category: type == WritingTaskType.task1
        ? WritingCategory.map
        : WritingCategory.opinion,
    categoryLabel: 'Reference',
    title: id,
    promptText: 'Prompt for $id',
    sampleEssayBand8: 'Study reference');

double _ratio(Color a, Color b) {
  final x = a.computeLuminance() + 0.05;
  final y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

void _readable(Color foreground, Color background, String label) {
  expect(_ratio(foreground, background), greaterThanOrEqualTo(4.5),
      reason: '$label: $foreground on $background');
}

void main() {
  for (final width in [320.0, 390.0]) {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('Writing filters, categories and action contrast at $width $mode',
          (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final problem = WritingPrompt(
          id: 'Problem task',
          taskType: WritingTaskType.task2,
          category: WritingCategory.problemSolution,
          categoryLabel: 'Problem solution',
          title: 'Problem task',
          promptText: 'Prompt for problem',
          sampleEssayBand8: 'Reference',
        );
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: mode,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(width == 320 ? 1.5 : 1)),
            child: child!,
          ),
          home: WritingTestsListScreen(loadPrompts: () async => [
            item('Opinion task', WritingTaskType.task2),
            item('Map task', WritingTaskType.task1),
            problem,
          ]),
        ));
        await tester.pumpAndSettle();
        Color boxFill(Finder box) =>
            (tester.widget<Container>(box).decoration! as BoxDecoration).color!;
        Color boxText(Finder box) => tester.widget<Text>(
            find.descendant(of: box, matching: find.byType(Text)).first
          ).style!.color!;
        final track = find.byKey(const ValueKey('writing-task-tabs-track'));
        final all = find.byKey(const ValueKey('writing-task-tab-0'));
        final task2 = find.byKey(const ValueKey('writing-task-tab-2'));
        _readable(boxText(all), boxFill(all), 'selected tab');
        _readable(boxText(task2), boxFill(track), 'unselected tab');
        // A fixed light foreground on a fixed light badge failed in dark mode.
        for (final id in ['Opinion task', 'Map task', 'Problem task']) {
          final tag = find.byKey(ValueKey('writing-prompt-category-$id'));
          expect(tag, findsOneWidget);
          _readable(boxText(tag), boxFill(tag), 'category $id');
        }
        await tester.tap(task2);
        await tester.pumpAndSettle();
        _readable(boxText(task2), boxFill(task2), 'selected Task 2');
        final categoryAll =
            find.byKey(const ValueKey('writing-category-all'));
        final selectedChip = tester.widget<ChoiceChip>(categoryAll);
        expect(selectedChip.selected, isTrue);
        _readable(selectedChip.labelStyle!.color!, selectedChip.selectedColor!,
            'active category');
        final opinion =
            find.byKey(const ValueKey('writing-category-opinion'));
        final unselectedChip = tester.widget<ChoiceChip>(opinion);
        _readable(unselectedChip.labelStyle!.color!,
            unselectedChip.backgroundColor!, 'inactive category');
        await tester.ensureVisible(opinion);
        await tester.tap(opinion);
        await tester.pumpAndSettle();
        expect(find.text('Problem task'), findsNothing);
        final filtered = tester.widget<ChoiceChip>(opinion);
        expect(filtered.selected, isTrue);
        _readable(filtered.labelStyle!.color!, filtered.selectedColor!,
            'filtered category');
        final actionLabel = find.text('Vào viết bài');
        final button = find.ancestor(
          of: actionLabel,
          matching: find.byWidgetPredicate((w) => w is ElevatedButton),
        );
        final style = tester.widget<ElevatedButton>(button).style!;
        final background = style.backgroundColor!.resolve({})!;
        _readable(tester.widget<Text>(actionLabel).style!.color!, background,
            'action label');
        _readable(style.foregroundColor!.resolve({})!, background,
            'action foreground');
        final icon = tester.widget<Icon>(
            find.descendant(of: button, matching: find.byIcon(Icons.edit_rounded)));
        _readable(icon.color!, background, 'action icon');
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('aligns the Writing duration and action at ${width.toInt()}dp',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Widget writingApp({TransitionBuilder? builder}) => MaterialApp(
            builder: builder,
            home: WritingTestsListScreen(
              loadPrompts: () async => [
                item('A long Writing task title about public transportation',
                    WritingTaskType.task2),
              ],
            ),
          );

      await tester.pumpWidget(writingApp());
      await tester.pumpAndSettle();
      expect(find.text('Luyện viết IELTS'), findsOneWidget);
      final duration = find.text('40 phút');
      final action = find.text('Vào viết bài');
      final footer =
          find.ancestor(of: action, matching: find.byType(OverflowBar));
      final durationRow =
          find.ancestor(of: duration, matching: find.byType(Row)).first;
      final actionButton = find.ancestor(
          of: action, matching: find.byWidgetPredicate((w) => w is ElevatedButton));
      void expectFooterLayout() {
        final footerRect = tester.getRect(footer);
        final timerRect = tester.getRect(durationRow);
        final actionRect = tester.getRect(actionButton);
        final spacing = tester.widget<OverflowBar>(footer).spacing;
        expect(timerRect.overlaps(actionRect), isFalse);
        expect(actionRect.right, closeTo(footerRect.right, 1));
        if (timerRect.width + actionRect.width + spacing <= footerRect.width) {
          expect(timerRect.center.dy, closeTo(actionRect.center.dy, 1));
          expect(timerRect.left, closeTo(footerRect.left, 1));
        } else {
          expect(timerRect.bottom, lessThan(actionRect.top));
        }
      }

      expectFooterLayout();

      await tester.pumpWidget(writingApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
      ));
      await tester.pumpAndSettle();
      expect(duration, findsOneWidget);
      expect(action, findsOneWidget);
      expectFooterLayout();
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
      'loads Cloud-supplied prompts, filters both tasks, hides fake statistics',
      (tester) async {
    final completer = Completer<List<WritingPrompt>>();
    await tester.pumpWidget(MaterialApp(
        home: WritingTestsListScreen(loadPrompts: () => completer.future)));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    completer.complete([
      item('Map task', WritingTaskType.task1),
      item('Education essay', WritingTaskType.task2)
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Map task'), findsOneWidget);
    expect(find.text('Education essay'), findsOneWidget);
    expect(find.textContaining('lượt viết'), findsNothing);
    expect(find.text('Writing Builder'), findsNothing);
    await tester.tap(find.text('Task 1'));
    await tester.pumpAndSettle();
    expect(find.text('Education essay'), findsNothing);
    expect(find.textContaining('Đề chưa có hình'), findsOneWidget);
    await tester.tap(find.text('Task 2'));
    await tester.pumpAndSettle();
    expect(find.text('Map task'), findsNothing);
    expect(find.text('Education essay'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'missing');
    await tester.pumpAndSettle();
    expect(find.textContaining('Không tìm thấy'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'download failure shows retry and recovers without fixture fallback',
      (tester) async {
    var calls = 0;
    await tester.pumpWidget(
        MaterialApp(home: WritingTestsListScreen(loadPrompts: () async {
      if (calls++ == 0) throw StateError('offline');
      return [item('Loaded from retry', WritingTaskType.task2)];
    })));
    await tester.pumpAndSettle();
    expect(find.text('Chưa tải được đề Writing.'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Loaded from retry'), findsOneWidget);
    expect(calls, 2);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Empty injected catalogue reloads without a search miss',
      (tester) async {
    var calls = 0;
    await tester.pumpWidget(MaterialApp(
        home: WritingTestsListScreen(loadPrompts: () async {
      if (calls++ == 0) return [];
      return [item('Available after reload', WritingTaskType.task2)];
    })));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có đề Writing'), findsOneWidget);
    expect(find.text('Không tìm thấy đề thi phù hợp'), findsNothing);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Available after reload'), findsOneWidget);
    expect(calls, 2);
    expect(tester.takeException(), isNull);
  });

}
