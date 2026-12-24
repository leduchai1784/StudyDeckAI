import 'package:studydeck_ai/core/widgets/custom_loading.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
        await tester.tap(find.text('Cambridge 10 · Test 1'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Câu hỏi'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Nộp'), findsNothing);
        expect(find.textContaining('0/0'), findsNothing);
        expect(find.text('Xem tổng kết'), findsNothing);
        if (complete) {
          final option = find.widgetWithText(ChoiceChip, 'B').first;
          await tester.ensureVisible(option);
          await tester.pumpAndSettle();
          await tester.tap(option);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Xem lại lựa chọn'));
          await tester.pumpAndSettle();
          expect(find.text('B'), findsOneWidget);
          expect(find.text('Không chấm điểm hoặc lưu tiến độ.'), findsOneWidget);
        } else {
          expect(find.byType(ChoiceChip), findsNothing);
          expect(find.text('Xem lại lựa chọn'), findsNothing);
          expect(find.textContaining('Đề chỉ xem'), findsOneWidget);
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
    await tester.tap(find.text('Câu hỏi'));
    await tester.pumpAndSettle();
    expect(find.byType(ChoiceChip), findsNWidgets(3));
    expect(find.text('Chỉ xem'), findsNWidgets(3));
    await tester.tap(find.text('YES'));
    await tester.pumpAndSettle();
    expect(find.text('Xem lại lựa chọn'), findsOneWidget);
  });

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
    expect(find.text('Cambridge 10 · Test 1'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'not-a-test');
    await tester.pumpAndSettle();
    expect(find.text('Chưa có bài Reading phù hợp.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Cambridge 10');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cambridge 10 · Test 1'));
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
    expect(find.byType(TextField), findsOneWidget);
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
    expect(find.text('Cambridge 10 · Test 1'), findsNothing);
  });
}
