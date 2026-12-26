import 'package:studydeck_ai/core/widgets/custom_loading.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/reading/models/cloud_reading_models.dart';
import 'package:studydeck_ai/features/skills/reading/screens/cloud_reading_screen.dart';
import 'package:studydeck_ai/services/reading_catalog_service.dart';

class FixtureReadingService extends ReadingCatalogService {
  bool fail = false, empty = false;
  String? alternatives;
  int detailCalls = 0;
  static const item = ReadingCatalogItem(
      id: 'synthetic',
      title: 'Synthetic title',
      book: 10,
      number: 1,
      questionCount: 4);
  @override
  Future<List<ReadingCatalogItem>> listTests({int offset = 0}) async {
    if (fail) throw Exception('Fixture unavailable');
    return empty ? [] : [item];
  }

  @override
  Future<List<ReadingCatalogPassage>> loadTest(ReadingCatalogItem test) async {
    detailCalls++;
    return [
      for (var i = 1; i <= 3; i++)
        ReadingCatalogPassage(
          id: 'p$i',
          title: 'Fixture passage $i',
          part: i,
          html: '<p>Fixture body $i</p><script>must-not-display</script>',
          questions: i == 1
              ? [
                  {
                    'question_number': 1,
                    'group_id': '',
                    'question_type': 'ynng',
                    'group_html': '<p>First instructions</p>',
                    'question_text': '',
                    'question_html': ''
                  },
                  {
                    'question_number': 2,
                    'group_id': '',
                    'group_html': '<p>Second instructions</p>',
                    'question_text': 'Second public question',
                    'question_html': ''
                  },
                ]
              : [
                  {
                    'question_number': i + 1,
                    'question_type': alternatives == null ? 'ynng' : 'multiple-choice',
                    'question_html': alternatives,
                    'group_html': i == 2
                        ? '<p>YES if supported<br/>NO if contradicted<br/>NOT GIVEN if unclear</p>'
                        : '<p>YES if supported<br/>NO if contradicted</p>',
                    'question_text': 'Fixture prompt $i'
                  }
                ],
        )
    ];
  }
}

class _TypedReadingService extends ReadingCatalogService {
  static const item = ReadingCatalogItem(
    id: 'typed-preview',
    title: 'Typed public fixture',
    book: 11,
    number: 2,
    questionCount: 8,
  );

  @override
  Future<List<ReadingCatalogItem>> listTests({int offset = 0}) async => [item];

  @override
  Future<List<ReadingCatalogPassage>> loadTest(ReadingCatalogItem test) async =>
      const [
        ReadingCatalogPassage(
          id: 'typed-p1',
          title: 'Public library',
          part: 1,
          html: '<p>A short synthetic passage.</p>',
          questions: [
            {
              'question_number': 1,
              'question_type': 'fill-blank',
              'question_text': 'The library opens at ____ every morning.',
              'group_html': '<p>ONE WORD ONLY</p>',
              'group_id': 'single',
            },
            {
              'question_number': 2,
              'question_type': 'fill-blank',
              'group_id': 'table',
              'group_html': '<p>Complete the table.</p><table>'
                  '<tr><th>Place</th><th>Time</th></tr>'
                  '<tr><td>Library</td><td>2. ____</td></tr>'
                  '<tr><td>Garden</td><td>3. ____</td></tr></table>',
            },
            {
              'question_number': 3,
              'question_type': 'fill-blank',
              'group_id': 'table',
            },
            {
              'question_number': 4,
              'question_type': 'matching-heading',
              'group_id': 'headings',
              'group_html': '<p>List of Headings<br/>i. Gardens<br/>ii. Libraries</p>',
              'question_text': 'Paragraph A',
            },
          ],
        ),
        ReadingCatalogPassage(
          id: 'typed-p2',
          title: 'Public activity',
          part: 2,
          html: 'Part two',
          questions: [
            {
              'question_number': 5,
              'question_type': 'multiple-choice',
              'question_text': 'Which activity?',
              'question_html': 'A. Read<br/>B. Walk<br/>C. Sing<br/>D. Write',
            },
            {
              'question_number': 6,
              'question_type': 'matching-info',
              'question_text': 'Which class?',
              'group_html': 'Choose the group.<br/>A. Art<br/>B. Music',
            },
          ],
        ),
        ReadingCatalogPassage(
          id: 'typed-p3',
          title: 'Unknown source structure',
          part: 3,
          html: 'Part three',
          questions: [
            {
              'question_number': 7,
              'question_type': 'fill-blank',
              'group_html': '<table><tr><td colspan="2">Incomplete</td></tr></table>',
            },
            {
              'question_number': 8,
              'question_type': 'multiple-choice',
              'question_text': 'Choose two',
              'question_html': 'A. Read<br/>B. Walk<br/>C. Sing<br/>D. Write',
              'block_config': {
                'studydeck_question': {'displayType': 'multi-choice-2'},
              },
            },
          ],
        ),
      ];
}

void main() {
  for (final width in [320, 390]) {
    for (final complete in [false, true]) {
      testWidgets('Public alternatives complete=$complete at $width dp',
          (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width.toDouble(), 700);
        addTearDown(tester.view.reset);
        final service = FixtureReadingService()
          ..alternatives = 'A. Red<br/>B. Blue<br/>C. Green'
              '${complete ? "<br/>D. Orange" : ""}';
        await tester.pumpWidget(MaterialApp(home: CloudReadingScreen(service: service)));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cambridge IELTS 10'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Xem đề'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Part 2'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Câu hỏi'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Nộp'), findsNothing);
        expect(find.textContaining('0/0'), findsNothing);
        expect(find.text('Xem tổng kết'), findsNothing);
        if (complete) {
          final option = find.widgetWithText(ChoiceChip, 'B. Blue');
          await tester.ensureVisible(option);
          await tester.pumpAndSettle();
          await tester.tap(option);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Xem lại lựa chọn'));
          await tester.pumpAndSettle();
          expect(find.text('B'), findsOneWidget);
          expect(find.text('Không chấm điểm hoặc lưu tiến độ.'), findsOneWidget);
        } else {
          expect(find.widgetWithText(ChoiceChip, 'B. Blue'), findsNothing);
          expect(find.text('Xem lại lựa chọn'), findsNothing);
          expect(find.text('Xem trước · Không chấm điểm'), findsOneWidget);
        }
      });
    }
  }

  testWidgets('Only complete public YES / NO instructions enable selection',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        home: CloudReadingScreen(
            service: FixtureReadingService(),
            initialTestId: FixtureReadingService.item.id)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Part 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Câu hỏi'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ChoiceChip, 'YES'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'NO'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'NOT GIVEN'), findsOneWidget);
    await tester.tap(find.text('YES'));
    await tester.pumpAndSettle();
    expect(find.text('Xem lại lựa chọn'), findsOneWidget);
  });

  for (final (width, dark) in [(320.0, false), (390.0, true)]) {
    testWidgets('Type-aware Reading preview remains local at $width dark=$dark',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      UserScope.instance.selectForTesting('reading-preview-a');
      addTearDown(() => UserScope.instance.selectForTesting(null));
      await tester.pumpWidget(MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
        home: CloudReadingScreen(
          service: _TypedReadingService(),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cambridge IELTS 11'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xem đề'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Câu hỏi'));
      await tester.pumpAndSettle();
      Finder answer(int n) => find.byKey(
          ValueKey('preview-answer-$n-${UserScope.instance.generation}'));
      final questionList = find.byKey(
          const PageStorageKey('reading-questions-typed-p1'));
      final scroll = find.descendant(
          of: questionList, matching: find.byType(Scrollable)).first;
      await tester.scrollUntilVisible(answer(1), 100, scrollable: scroll);
      expect(find.text('The library opens at '), findsOneWidget);
      await tester.enterText(answer(1), 'nine');
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(answer(2), 100, scrollable: scroll);
      expect(find.byType(Table), findsOneWidget);
      await tester.enterText(answer(2), 'morning');
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      final heading = find.widgetWithText(ChoiceChip, 'ii. Libraries');
      await tester.scrollUntilVisible(heading, 100, scrollable: scroll);
      await Scrollable.ensureVisible(tester.element(heading), alignment: .5);
      await tester.pumpAndSettle();
      expect(heading.hitTestable(), findsOneWidget);
      await tester.tap(heading);
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(heading).selected, isTrue);
      await tester.tap(find.text('Part 2'));
      await tester.pumpAndSettle();
      expect(find.text('Câu 5'), findsOneWidget);
      expect(find.text('B. Walk'), findsOneWidget);
      await tester.tap(find.text('Part 3'));
      await tester.pumpAndSettle();
      expect(find.text('Chỉ xem'), findsNWidgets(2));
      expect(find.byType(TextFormField), findsNothing);
      expect(find.widgetWithText(ChoiceChip, 'B. Walk'), findsNothing);

      await tester.tap(find.text('Part 1'));
      await tester.pumpAndSettle();
      final p1Scroll = find.descendant(
          of: questionList, matching: find.byType(Scrollable)).first;
      tester.state<ScrollableState>(p1Scroll).position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.ensureVisible(answer(1));
      expect(find.text('nine'), findsOneWidget);
      expect(find.textContaining('Nộp'), findsNothing);
      expect(find.text('Xem trước · Không chấm điểm'), findsOneWidget);
      UserScope.instance.selectForTesting('reading-preview-b');
      await tester.pumpAndSettle();
      tester.state<ScrollableState>(p1Scroll).position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.ensureVisible(answer(1));
      expect(find.text('nine'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('Home suggestion opens the selected real catalog item',
      (tester) async {
    final service = FixtureReadingService();
    await tester.pumpWidget(MaterialApp(
        home: CloudReadingScreen(
            service: service, initialTestId: FixtureReadingService.item.id)));
    await tester.pumpAndSettle();
    expect(service.detailCalls, 1);
    expect(find.text('Passage 1: Fixture passage 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('real-source path can search, open, read groups and return',
      (tester) async {
    final service = FixtureReadingService();
    await tester
        .pumpWidget(MaterialApp(home: CloudReadingScreen(service: service)));
    expect(find.byType(CustomLoading), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Cambridge IELTS 10'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'not-a-test');
    await tester.pumpAndSettle();
    expect(find.text('Chưa có bài Reading phù hợp.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Cambridge 10');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cambridge IELTS 10'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xem đề'));
    await tester.pumpAndSettle();
    expect(service.detailCalls, 1);
    expect(find.text('Fixture body 1'), findsOneWidget);
    expect(find.textContaining('must-not-display'), findsNothing);
    await tester.tap(find.text('Câu hỏi'));
    await tester.pumpAndSettle();
    expect(find.text('First instructions'), findsOneWidget);
    expect(find.text('Second instructions'), findsOneWidget);
    expect(
        find.text('Nguồn chưa có nội dung riêng cho câu này.'), findsOneWidget);
    expect(find.text('Nộp bài'), findsNothing);
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    expect(find.text('Test 1'), findsOneWidget);
    await tester.tap(find.byTooltip('Quay lại'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Cambridge 10');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'catalog error retries and empty catalog does not show mock tests',
      (tester) async {
    final service = FixtureReadingService()..fail = true;
    await tester
        .pumpWidget(MaterialApp(home: CloudReadingScreen(service: service)));
    expect(find.byType(CustomLoading), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Không thể tải danh sách Reading.'), findsOneWidget);
    service
      ..fail = false
      ..empty = true;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có đề Reading'), findsOneWidget);
    expect(find.text('Chưa có bài Reading phù hợp.'), findsNothing);
    expect(find.text('Cambridge IELTS 10'), findsNothing);
  });
}
