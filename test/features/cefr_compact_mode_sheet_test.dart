import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_mode_bottom_bar.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_study_modes_modal.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    testWidgets('CEFR mode sheet equal seven tiles and pinned controls at $width',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
      addTearDown(tester.view.reset);
      final selected = <FlashcardStudyMode>[];
      FlashcardStudyMode? returned;
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(width == 320 ? 1.5 : 1)),
          child: child!,
        ),
        home: Builder(builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              returned = await FlashcardStudyModesModal.show(
                context: context,
                currentMode: FlashcardStudyMode.flipCard,
                cefrPractice: true,
                onSelectMode: selected.add,
              );
            },
            child: const Text('Mở chế độ'),
          ),
        )),
      ));
      await tester.tap(find.text('Mở chế độ'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('cefr-mode-sheet')), findsOneWidget);
      final close = find.byTooltip('Đóng');
      final start = find.byKey(const ValueKey('cefr-mode-start'));
      expect(close.hitTestable(), findsOneWidget);
      expect(start.hitTestable(), findsOneWidget);
      final sizes = <Size>[];
      for (final mode in FlashcardStudyMode.values) {
        final tile = find.byKey(ValueKey('cefr-mode-${mode.name}'));
        await tester.ensureVisible(tile);
        await tester.pumpAndSettle();
        expect(tile.hitTestable(), findsOneWidget);
        sizes.add(tester.getSize(tile));
        expect(close.hitTestable(), findsOneWidget);
        expect(start.hitTestable(), findsOneWidget);
      }
      for (final size in sizes) {
        expect(size.width, closeTo(sizes.first.width, 0.1));
        expect(size.height, closeTo(sizes.first.height, 0.1));
      }
      expect(find.text('Luyện phát âm AI'), findsNothing);
      expect(find.text('Chấm điểm IPA real-time'), findsNothing);
      final pronunciation =
          find.byKey(const ValueKey('cefr-mode-pronunciation'));
      await tester.ensureVisible(pronunciation);
      await tester.pumpAndSettle();
      await tester.tap(pronunciation.hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Bắt đầu với Phát âm'), findsOneWidget);
      expect(selected, isEmpty);
      await tester.tap(start);
      await tester.pumpAndSettle();
      expect(returned, FlashcardStudyMode.pronunciation);
      expect(selected, [FlashcardStudyMode.pronunciation]);

      await tester.tap(find.text('Mở chế độ'));
      await tester.pumpAndSettle();
      final typing = find.byKey(const ValueKey('cefr-mode-typing'));
      await tester.ensureVisible(typing);
      await tester.tap(typing);
      await tester.pumpAndSettle();
      await tester.tap(close);
      await tester.pumpAndSettle();
      expect(returned, isNull);
      expect(selected, [FlashcardStudyMode.pronunciation]);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('CEFR pronunciation label is truthful and legacy copy unchanged',
      (tester) async {
    Widget bar({required bool cefr, bool mixed = false}) => MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(
        body: FlashcardModeBottomBar(
          currentMode: mixed
              ? FlashcardStudyMode.mixed
              : FlashcardStudyMode.pronunciation,
          currentSubMode: mixed ? FlashcardStudyMode.pronunciation : null,
          cefrLayout: cefr,
          onChangeMode: () {},
        ),
      ),
    );
    expect(FlashcardStudyMode.pronunciation.cefrDescription(web: true),
        'Thu âm, nghe lại');
    expect(FlashcardStudyMode.pronunciation.cefrDescription(web: false),
        'Chỉ hiện điểm khi chấm được');
    await tester.pumpWidget(bar(cefr: true));
    expect(find.text('Đang học: Phát âm'), findsOneWidget);
    expect(find.textContaining('AI'), findsNothing);
    await tester.pumpWidget(bar(cefr: true, mixed: true));
    expect(find.text('Đang học: Tổng hợp • Phát âm'), findsOneWidget);
    await tester.pumpWidget(bar(cefr: false));
    expect(find.text('Đang học: Phát âm AI'), findsOneWidget);
    await tester.pumpWidget(bar(cefr: false, mixed: true));
    expect(find.text('Đang học: Tổng hợp • Phát âm AI'), findsOneWidget);
    expect(FlashcardStudyMode.quiz.title, 'Quiz trắc nghiệm');
    expect(tester.takeException(), isNull);
  });
}
