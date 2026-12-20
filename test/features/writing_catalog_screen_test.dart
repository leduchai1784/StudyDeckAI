import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
void main() {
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
      expect(tester.getCenter(duration).dy,
          closeTo(tester.getCenter(action).dy, 1));
      expect(tester.getTopRight(duration).dx,
          lessThan(tester.getTopLeft(action).dx));

      await tester.pumpWidget(writingApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(1.5)),
          child: child!,
        ),
      ));
      await tester.pumpAndSettle();
      expect(duration, findsOneWidget);
      expect(action, findsOneWidget);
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
}
