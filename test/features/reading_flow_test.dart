import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/learning/widgets/learning_overview.dart';
import 'package:studydeck_ai/features/skills/reading/models/cloud_reading_models.dart';
import 'package:studydeck_ai/features/skills/reading/screens/cloud_reading_screen.dart';
import 'package:studydeck_ai/services/reading_catalog_service.dart';

class _Catalog extends ReadingCatalogService {
  @override
  Future<List<ReadingCatalogItem>> listTests({int offset = 0}) async => [
        const ReadingCatalogItem(
          id: 'offline',
          title: 'A garden by the river',
          book: 10,
          number: 1,
          questionCount: 4,
        ),
      ];

  @override
  Future<List<ReadingCatalogPassage>> loadTest(
    ReadingCatalogItem test,
  ) async =>
      [
        const ReadingCatalogPassage(
          id: 'a',
          title: 'The garden',
          part: 1,
          html:
              '<p>In May, students planted a garden beside the river. They water the plants every morning.</p>',
          questions: [
            {
              'question_number': 1,
              'question_type': 'tfng',
              'group_id': 'garden',
              'group_html':
                  '<p>Write<br/><strong>TRUE</strong>&nbsp;if the statement agrees<br/><strong>FALSE</strong>&nbsp;if it contradicts<br/><strong>NOT GIVEN</strong>&nbsp;if there is no information</p>',
              'question_text': 'The garden is near a river.',
            },
            {
              'question_number': 2,
              'question_type': 'tfng',
              'group_id': 'garden',
              'question_text': 'The students water the garden at night.',
            },
          ],
        ),
        for (var i = 2; i <= 3; i++)
          ReadingCatalogPassage(
            id: 'p$i',
            title: 'Part $i',
            part: i,
            html: 'A summer project.',
            questions: [
              {
                'question_number': i + 1,
                'question_type': i == 3 ? 'fill-blank' : 'tfng',
                'group_id': 'garden',
                'question_text': i == 3
                    ? 'The project started in ____.'
                    : 'The project started in June.',
                'block_config': {
                  'featureOptions': ['Option A', 'Option B'],
                  if (i == 3)
                    'studydeck_question': {
                      'displayType': 'sentence-completion'
                    },
                },
              },
            ],
          ),
      ];
}

void main() {
  setUpAll(() async {
    await (FontLoader('BeVietnamPro')
          ..addFont(
            rootBundle.load(
              'assets/fonts/be_vietnam_pro/BeVietnamPro-Regular.ttf',
            ),
          ))
        .load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  for (final width in [320, 390]) {
    testWidgets('Reading tile to local review and back at $width dp', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(
        width.toDouble(),
        width == 320 ? 700 : 844,
      );
      addTearDown(tester.view.reset);
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, state) => const LearningOverview()),
          GoRoute(
            path: '/reading',
            builder: (_, state) => CloudReadingScreen(service: _Catalog()),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          routerConfig: router,
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tester.enterText(find.byType(TextField), 'Reading');
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tap(find.text('Đọc hiểu'));
      const title = 'Cambridge 10 · Test 1';
      await tap(find.text(title));
      expect(find.textContaining('In May'), findsOneWidget);
      expect(find.text('The garden is near a river.'), findsNothing);
      await tap(find.text('Part 3'));
      expect(
        tester.getTopLeft(find.text('Passage 3: Part 3')).dy,
        lessThan(260),
      );
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Part 3'))
            .selected,
        isTrue,
      );
      await tap(find.text('Câu hỏi'));
      expect(find.text('Part 3'), findsNothing);
      expect(find.textContaining('In May'), findsNothing);
      expect(find.text('TRUE'), findsNWidgets(2));
      await tap(find.byType(ChoiceChip).at(1));
      expect(
        tester.widget<ChoiceChip>(find.byType(ChoiceChip).at(1)).selected,
        isTrue,
      );
      await tap(find.byType(ChoiceChip).first);
      expect(
        tester.widget<ChoiceChip>(find.byType(ChoiceChip).at(1)).selected,
        isFalse,
      );
      await tap(find.text('Bài đọc'));
      await tap(find.text('Câu hỏi'));
      expect(
        tester.widget<ChoiceChip>(find.byType(ChoiceChip).first).selected,
        isTrue,
      );
      final questionScroll = find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .last;
      for (final number in [3]) {
        final title = 'Câu $number';
        await tester.scrollUntilVisible(
          find.text(title),
          100,
          scrollable: questionScroll,
        );
        final question = find.ancestor(
          of: find.text(title),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Column &&
                widget.children.any(
                  (child) => child is Text && child.data == title,
                ),
          ),
        );
        expect(
          find.descendant(of: question, matching: find.text('Chỉ xem')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: question, matching: find.byType(ChoiceChip)),
          findsNothing,
        );
        expect(find.text('Option A'), findsNothing);
      }
      final typed = find.byType(TextFormField);
      await tester.scrollUntilVisible(typed, 100, scrollable: questionScroll);
      await tester.enterText(typed, 'June');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tap(find.text('Bài đọc'));
      await tap(find.text('Part 1'));
      await tap(find.text('Câu hỏi'));
      await tester.scrollUntilVisible(typed, 100, scrollable: questionScroll);
      expect(
        tester.widget<EditableText>(find.descendant(of: typed, matching: find.byType(EditableText))).controller.text,
        'June',
      );
      expect(find.text('Còn 1 câu trống'), findsOneWidget);
      await tap(find.text('Nộp bài'));
      expect(find.text('Tổng kết bài đọc'), findsOneWidget);
      expect(find.text('2/3'), findsOneWidget);
      expect(find.text('Câu chỉ xem'), findsOneWidget);
      expect(find.textContaining('Chưa có đáp án đối chiếu'), findsWidgets);
      expect(find.text('Nộp bài'), findsNothing);
      await tap(find.text('Xem lại câu hỏi'));
      await tester.scrollUntilVisible(typed, 100, scrollable: questionScroll);
      expect(
        tester.widget<EditableText>(find.descendant(of: typed, matching: find.byType(EditableText))).readOnly,
        isTrue,
      );
      await tester.scrollUntilVisible(
        find.text('Câu 1'),
        -100,
        scrollable: questionScroll,
      );
      final selected = tester.widget<ChoiceChip>(find.byType(ChoiceChip).first);
      expect(selected.selected, isTrue);
      expect(selected.onSelected, isNull);
      await tap(find.text('Xem tổng kết'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        tester.widget<ChoiceChip>(find.byType(ChoiceChip).first).selected,
        isTrue,
      );
      await tap(find.text('Xem tổng kết'));
      await tap(find.text('Làm lại'));
      expect(find.text('Còn 3 câu trống'), findsOneWidget);
      await tap(find.text('Nộp bài'));
      expect(find.text('0/3'), findsOneWidget);
      await tap(find.text('Về danh sách đề'));
      expect(find.byType(TextField), findsOneWidget);
      await tap(find.text(title));
      await tap(find.text('Câu hỏi'));
      expect(
        tester.widget<ChoiceChip>(find.byType(ChoiceChip).first).selected,
        isFalse,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
