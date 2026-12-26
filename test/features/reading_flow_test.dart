import 'package:flutter/foundation.dart' show kIsWeb;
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
            questionCount: 4)
      ];

  @override
  Future<List<ReadingCatalogPassage>> loadTest(ReadingCatalogItem test) async =>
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
                'question_text': 'The garden is near a river.'
              },
              {
                'question_number': 2,
                'question_type': 'tfng',
                'group_id': 'garden',
                'question_text': 'The students water the garden at night.'
              },
            ]),
        for (var i = 2; i <= 3; i++)
          ReadingCatalogPassage(
              id: 'p$i',
              title: 'Part $i',
              part: i,
              html: 'A summer project.',
              questions: [
                {
                  'question_number': i + 1,
                  'question_type': 'tfng',
                  'group_id': 'garden',
                  'question_text': 'The project started in June.',
                  'block_config': {
                    'featureOptions': ['Option A', 'Option B']
                  }
                }
              ])
      ];
}

void main() {
  setUpAll(() async {
    if (kIsWeb) return; // Web uses the browser test font loader.
    await (FontLoader('BeVietnamPro')
          ..addFont(rootBundle
              .load('assets/fonts/be_vietnam_pro/BeVietnamPro-Regular.ttf')))
        .load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  for (final (width, scale, dark) in [
    (320, 1.0, false), (390, 1.0, false),
    (320, 1.5, true), (390, 1.5, true),
  ]) {
    testWidgets('Reading tile to local review and back at $width dp $scale dark=$dark',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize =
          Size(width.toDouble(), width == 320 ? 700 : 844);
      addTearDown(tester.view.reset);
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, state) => const LearningOverview()),
        GoRoute(
            path: '/reading',
            builder: (_, state) => CloudReadingScreen(service: _Catalog())),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          routerConfig: router));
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
      const book = 'Cambridge IELTS 10';
      await tap(find.text(book));
      await tap(find.text('Xem đề'));
      expect(find.textContaining('In May'), findsOneWidget);
      expect(find.text('The garden is near a river.'), findsNothing);
      await tap(find.text('Part 3'));
      expect(tester.getTopLeft(find.text('Passage 3: Part 3')).dy,
          lessThan(360));
      expect(
          tester.widget<ChoiceChip>(
              find.widgetWithText(ChoiceChip, 'Part 3')).selected,
          isTrue);
      await tap(find.text('Câu hỏi'));
      expect(find.text('Part 3'), findsOneWidget);
      expect(find.textContaining('In May'), findsNothing);
      expect(find.text('Chỉ xem'), findsOneWidget);
      expect(find.text('Option A'), findsNothing);
      await tap(find.text('Part 1'));
      final questions = find.byKey(const PageStorageKey('reading-questions-a'));
      final questionScroll = find.descendant(
          of: questions, matching: find.byType(Scrollable)).first;
      Finder question(int number) =>
          find.byKey(ValueKey('preview-question-$number'));
      Finder choice(int number, String label) => find.descendant(
        of: question(number),
        matching: find.widgetWithText(ChoiceChip, label),
      );
      await tester.scrollUntilVisible(question(2), 100, scrollable: questionScroll);
      expect(choice(2, 'TRUE'), findsOneWidget);
      await tester.scrollUntilVisible(question(1), -100, scrollable: questionScroll);
      expect(choice(1, 'TRUE'), findsOneWidget);
      final firstTrue = choice(1, 'TRUE');
      final firstFalse = choice(1, 'FALSE');
      await tap(firstFalse);
      expect(tester.widget<ChoiceChip>(firstFalse).selected, isTrue);
      await tap(firstTrue);
      expect(tester.widget<ChoiceChip>(firstFalse).selected, isFalse);
      await tap(find.text('Bài đọc'));
      await tap(find.text('Part 2'));
      await tap(find.text('Câu hỏi'));
      expect(find.text('Câu 3'), findsOneWidget);
      expect(find.text('Chỉ xem'), findsOneWidget);
      expect(find.text('Option A'), findsNothing);
      await tap(find.text('Part 1'));
      expect(tester.widget<ChoiceChip>(firstTrue).selected, isTrue);
      await tap(find.text('Xem lại lựa chọn'));
      expect(find.text('Lựa chọn của bạn'), findsOneWidget);
      expect(find.textContaining('Tổng kết'), findsNothing);
      expect(find.text('1/2'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('Câu chỉ xem'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Chưa trả lời'), 100,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('Chưa trả lời'), findsOneWidget);
      expect(find.text('Nộp bài'), findsNothing);
      await tap(find.text('Xem lại câu hỏi'));
      expect(tester.widget<ChoiceChip>(firstTrue).selected,
          isTrue);
      await tap(find.text('Xem lại lựa chọn'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(firstTrue).selected,
          isTrue);
      await tap(find.text('Xem lại lựa chọn'));
      await tap(find.text('Về danh sách đề'));
      expect(find.text('Xem đề'), findsOneWidget);
      await tap(find.byTooltip('Quay lại'));
      expect(find.byType(TextField), findsOneWidget);
      await tap(find.text(book));
      await tap(find.text('Xem đề'));
      await tap(find.text('Câu hỏi'));
      expect(tester.widget<ChoiceChip>(firstTrue).selected,
          isFalse);
      expect(tester.takeException(), isNull);
    });
  }
}
