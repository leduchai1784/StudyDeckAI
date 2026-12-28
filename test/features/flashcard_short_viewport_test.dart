import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/flashcard/screens/flashcard_review_screen.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_study_card.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_mode_bottom_bar.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_study_modes_modal.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_cloze_view.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_listening_view.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_quiz_view.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_settings_bottom_sheet.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_typing_view.dart';
import 'package:studydeck_ai/models/edu_word.dart';

void main() {
  final word = EduWord(
    id: 42,
    title: 'Open word 1',
    viword: 'Nghĩa thử nghiệm',
    description: 'A synthetic practice definition with several lines to read.',
    videscription:
        'Giải nghĩa thử nghiệm dài hơn để kiểm tra cuộn nội dung của thẻ.',
    transcription: '/test/',
    partOfSpeech: 'noun',
    example: 'A longer synthetic practice example for the back of the card.',
    exampleVi: 'Một ví dụ thử nghiệm để kiểm tra bố cục mặt sau của thẻ.',
    level: 'A1',
  );

  setUpAll(() async {
    final fonts = FontLoader('BeVietnamPro');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      fonts.addFont(rootBundle.load(
          'assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
    }
    await fonts.load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('short-card-test-owner');
  });

  tearDown(() => UserScope.instance.selectForTesting(null));

  Future<void> capture(WidgetTester tester, GlobalKey boundary, String name)
      async {
    const directory = String.fromEnvironment('FLASHCARD_SHORT_CAPTURE_DIR');
    if (directory.isEmpty) return;
    await tester.pump();
    await tester.runAsync(() async {
      final image = await (boundary.currentContext!.findRenderObject()!
              as RenderRepaintBoundary)
          .toImage(pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await Directory(directory).create(recursive: true);
      await File('$directory/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  void viewport(WidgetTester tester, Size size) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
  }

  Widget app({required Widget child, required double scale}) => MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, view) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
          ),
          child: view!,
        ),
        home: child,
      );

  void expectHeader(WidgetTester tester) {
    final speaker = find.byTooltip('Phát âm');
    final bookmark = find.byTooltip('Yêu thích');
    expect(speaker.hitTestable(), findsOneWidget);
    expect(bookmark.hitTestable(), findsOneWidget);
    expect(tester.getRect(speaker).right,
        lessThanOrEqualTo(tester.getRect(bookmark).left));
    // Flutter IconButton uses the dedicated semantics tooltip field.
    // Confirm the accessible control name and actual activation action.
    for (final (finder, name) in [
      (speaker, 'Phát âm'),
      (bookmark, 'Yêu thích'),
    ]) {
      final data = tester.getSemantics(finder).getSemanticsData();
      expect('${data.label} ${data.tooltip}', contains(name));
      expect(data.hasAction(ui.SemanticsAction.tap), isTrue);
    }
  }

  for (final (size, scale) in [
    (const Size(320, 640), 1.0),
    (const Size(320, 640), 1.3),
    (const Size(390, 844), 1.0),
    (const Size(390, 844), 1.5),
  ]) {
    testWidgets('Study route at $size / text scale $scale', (tester) async {
      viewport(tester, size);
      final semantics = tester.ensureSemantics();
      try {
        final boundary = GlobalKey();
        final spoken = <Object?>[];
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        const channel = MethodChannel('flutter_tts');
        messenger.setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'speak') spoken.add(call.arguments);
          return 1;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

        // The real study screen/controls with one synthetic, locally provided
        // word. No Cloud catalog/account, real audio, or grading is used.
        await tester.pumpWidget(RepaintBoundary(
          key: boundary,
          child: app(
            scale: scale,
            child: FlashcardReviewScreen(
              level: 'A1',
              levelTitle: 'Ôn đến hạn',
              mode: 'review_all',
              cefrPractice: true,
              customWords: [word],
            ),
          ),
        ));
        await tester.pumpAndSettle();

        final card = find.byType(FlashcardStudyCard);
        final front = find.text(word.title);
        final stem = '${size.width.toInt()}-${size.height.toInt()}-$scale';
        expect(tester.takeException(), isNull);
        expect(card, findsOneWidget);
        expect(front.hitTestable(), findsOneWidget);
        expectHeader(tester);
        expect(find.text('0/1 từ đã học'), findsOneWidget);
        expect(find.text('Đang xem 1/1'), findsOneWidget);
        expect(find.text('Chưa nhớ').hitTestable(), findsOneWidget);
        expect(find.text('Đã nhớ').hitTestable(), findsOneWidget);
        expect(find.text('Đổi chế độ').hitTestable(), findsOneWidget);
        expect(find.text('Đang học: Thẻ ghi nhớ'), findsOneWidget);
        await capture(tester, boundary, '$stem-front');

        await tester.tap(find.byTooltip('Phát âm'));
        await tester.pumpAndSettle();
        expect(spoken, isNotEmpty);
        await tester.tap(find.byTooltip('Yêu thích'));
        await tester.pumpAndSettle();
        expect(find.text('Lưu vào bộ thẻ'), findsOneWidget);
        await tester.enterText(find.byKey(const ValueKey('save-word-new-name')), 'Bộ từ thử');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Lưu từ'));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.bookmark_rounded), findsOneWidget);
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        await tester.tap(front.hitTestable());
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text(word.viword), findsOneWidget);
        expectHeader(tester);
        expect(find.byIcon(Icons.bookmark_rounded), findsOneWidget);
        await capture(tester, boundary, '$stem-back');

        // The long explanation and example can be reached with the header
        // still fixed and its actions still available.
        final example = find.text('VÍ DỤ:');
        await tester.ensureVisible(example);
        await tester.pumpAndSettle();
        expect(example.hitTestable(), findsOneWidget);
        expectHeader(tester);

        final flipBack = find.text('Chạm để quay lại mặt trước');
        await tester.ensureVisible(flipBack);
        await tester.pumpAndSettle();
        await tester.tap(flipBack.hitTestable());
        await tester.pumpAndSettle();
        expect(front.hitTestable(), findsOneWidget);
        expectHeader(tester);
        expect(find.text('0/1 từ đã học'), findsOneWidget);
        expect(find.text('Đang xem 1/1'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      } finally {
        semantics.dispose();
      }
    });
  }

  testWidgets('Card at a directly constrained 108 dp remains scrollable',
      (tester) async {
    viewport(tester, const Size(320, 640));
    final semantics = tester.ensureSemantics();
    try {
      var flipped = false;
      var speaks = 0;
      var favorites = 0;
      await tester.pumpWidget(app(
        scale: 1.3,
        child: Scaffold(
          body: Center(
            child: SizedBox(
              width: 284,
              height: 108,
              child: StatefulBuilder(
                builder: (context, setState) => FlashcardStudyCard(
                  word: word,
                  isStarred: favorites.isOdd,
                  isFlipped: flipped,
                  flipAnimation: AlwaysStoppedAnimation(flipped ? 1 : 0),
                  onFlip: () => setState(() => flipped = !flipped),
                  onSpeak: () => speaks++,
                  onToggleStar: () => setState(() => favorites++),
                ),
              ),
            ),
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
      expectHeader(tester);
      await tester.tap(find.byTooltip('Phát âm'));
      await tester.tap(find.byTooltip('Yêu thích'));
      await tester.pump();
      expect(speaks, 1);
      expect(favorites, 1);
      expect(flipped, isFalse);
      final frontHint = find.text('Chạm bất kỳ đâu trên thẻ để lật');
      await tester.ensureVisible(frontHint);
      await tester.pumpAndSettle();
      expectHeader(tester);
      await tester.tap(frontHint.hitTestable());
      await tester.pumpAndSettle();
      expect(flipped, isTrue);
      expectHeader(tester);
      final backHint = find.text('Chạm để quay lại mặt trước');
      await tester.ensureVisible(backHint);
      await tester.pumpAndSettle();
      await tester.tap(backHint.hitTestable());
      await tester.pumpAndSettle();
      expect(flipped, isFalse);
      expect(tester.takeException(), isNull);
    } finally {
      semantics.dispose();
    }
  });

  // Exercise real drag offsets instead of only inspecting ScrollPhysics:
  // an explicit BouncingScrollPhysics used to expose blank space at an edge,
  // even after the app-level iOS scrolling behavior had been clamped.
  Future<void> expectBoundedContent(
    WidgetTester tester, {
    bool requireOverflow = false,
  }) async {
    final scroll = find.byType(SingleChildScrollView).first;
    final position = tester
        .state<ScrollableState>(find.descendant(
          of: scroll,
          matching: find.byType(Scrollable),
        ).first)
        .position;
    final min = position.minScrollExtent;
    final max = position.maxScrollExtent;
    if (requireOverflow) expect(max, greaterThan(min));
    position.jumpTo(min);
    await tester.pump();
    var gesture = await tester.startGesture(tester.getCenter(scroll));
    await gesture.moveBy(const Offset(0, 80));
    await gesture.moveBy(const Offset(0, 80));
    await tester.pump();
    final draggedTop = position.pixels;
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 600));
    expect(draggedTop, closeTo(min, 0.01),
        reason: 'content must stay inside its top edge during the drag');
    if (max > min) {
      position.jumpTo(min);
      await tester.pump();
      gesture = await tester.startGesture(tester.getCenter(scroll));
      await gesture.moveBy(const Offset(0, -60));
      await gesture.moveBy(const Offset(0, -60));
      await tester.pump();
      final moved = position.pixels;
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 600));
      expect(moved, greaterThan(min),
          reason: 'long content must still be scrollable');
      position.jumpTo(max);
      await tester.pump();
      gesture = await tester.startGesture(tester.getCenter(scroll));
      await gesture.moveBy(const Offset(0, -80));
      await gesture.moveBy(const Offset(0, -80));
      await tester.pump();
      final draggedBottom = position.pixels;
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 600));
      expect(draggedBottom, closeTo(max, 0.01),
          reason: 'content must stay inside its bottom edge during the drag');
    }
    expect(tester.widget<SingleChildScrollView>(scroll).physics,
        isA<ClampingScrollPhysics>());
    position.jumpTo(min);
    await tester.pump();
  }

  final longFixtureWord = EduWord(
    id: 81,
    title: 'spring',
    viword: 'Mùa xuân',
    description: List.filled(24, 'Synthetic test explanation.').join(' '),
    videscription: List.filled(24, 'Giải nghĩa dùng cho kiểm thử.').join(' '),
    transcription: '/sprɪŋ/',
    example: 'Flowers bloom in spring. ${List.filled(48, 'Synthetic test example.').join(' ')}',
    exampleVi: 'Ví dụ dùng cho kiểm thử.',
    level: 'A1',
    partOfSpeech: 'n.',
  );
  final distractors = [
    for (final (id, title, meaning) in [
      (82, 'summer', 'Mùa hè'),
      (83, 'autumn', 'Mùa thu'),
      (84, 'winter', 'Mùa đông'),
    ])
      EduWord(
        id: id,
        title: title,
        viword: meaning,
        description: '',
        videscription: '',
        transcription: '',
        example: '',
        level: 'A1',
      ),
  ];

  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
      Future<void> show(WidgetTester tester, Widget body) async {
        await tester.pumpWidget(MaterialApp(
          theme: (brightness == Brightness.light
                  ? AppTheme.lightTheme
                  : AppTheme.darkTheme)
              .copyWith(platform: TargetPlatform.iOS),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.5),
            ),
            child: child!,
          ),
          home: Scaffold(body: body),
        ));
        await tester.pump();
      }

      for (final kind in ['typing', 'listening', 'cloze', 'quiz']) {
        testWidgets('Bounded $kind content both faces $width $brightness',
            (tester) async {
          viewport(tester, Size(width, width == 320 ? 640 : 844));
          final answers = <bool>[];
          final view = switch (kind) {
            'typing' => FlashcardTypingView(
                word: longFixtureWord,
                cefrLayout: true,
                onAnswer: answers.add,
                onSpeak: () {},
              ),
            'listening' => FlashcardListeningView(
                word: longFixtureWord,
                cefrLayout: true,
                onAnswer: answers.add,
                onPlayAudio: (_) async => 'Fixture playback',
              ),
            'cloze' => FlashcardClozeView(
                word: longFixtureWord,
                cefrLayout: true,
                onAnswer: answers.add,
                onSpeak: () {},
              ),
            _ => FlashcardQuizView(
                currentWord: longFixtureWord,
                allWords: [longFixtureWord, ...distractors],
                onAnswer: answers.add,
                onSpeak: () {},
              ),
          };
          await show(tester, view);
          await expectBoundedContent(tester);
          if (kind == 'quiz') {
            final option = find.text(longFixtureWord.viword);
            await tester.ensureVisible(option);
            await tester.pump();
            await tester.tap(option);
          } else {
            await tester.enterText(find.byType(TextField), longFixtureWord.title);
            await tester.pump();
            await tester.tap(find.text('Kiểm tra'));
          }
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));
          expect(answers, isEmpty);
          await expectBoundedContent(tester, requireOverflow: true);
          final next = find.text('Tiếp tục');
          expect(next.hitTestable(), findsOneWidget);
          await tester.tap(next);
          await tester.pump();
          expect(answers, [true]);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        });
      }

      testWidgets('Bounded study card both frames $width $brightness',
          (tester) async {
        viewport(tester, Size(width, 640));
        for (final height in [108.0, 380.0]) {
          var flipped = false;
          await show(tester, Center(
            child: SizedBox(
              width: width - 36,
              height: height,
              child: StatefulBuilder(
                builder: (context, setState) => FlashcardStudyCard(
                  word: longFixtureWord,
                  isStarred: false,
                  isFlipped: flipped,
                  flipAnimation: AlwaysStoppedAnimation(flipped ? 1 : 0),
                  onFlip: () => setState(() => flipped = !flipped),
                  onSpeak: () {},
                  onToggleStar: () {},
                ),
              ),
            ),
          ));
          await expectBoundedContent(tester);
          final front = find.text(longFixtureWord.title);
          await tester.ensureVisible(front);
          await tester.pump();
          await tester.tap(front);
          await tester.pump();
          expect(flipped, isTrue);
          await expectBoundedContent(tester, requireOverflow: true);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        }
      });

      testWidgets('Bounded settings scroll $width $brightness', (tester) async {
        viewport(tester, Size(width, 400));
        var toggles = 0;
        await show(tester, FlashcardSettingsBottomSheet(
          onShuffle: () {},
          isFrontVietnamese: false,
          onChangeFrontLanguage: (_) {},
          showIpa: true,
          onToggleShowIpa: (_) => toggles++,
          showExample: true,
          onToggleShowExample: (_) {},
        ));
        await expectBoundedContent(tester, requireOverflow: true);
        final ipa = find.byType(Switch).first;
        await tester.ensureVisible(ipa);
        await tester.pump();
        await tester.tap(ipa);
        await tester.pump();
        expect(toggles, 1);
        expect(tester.takeException(), isNull);
      });
    }
  }

  // IELTS and personal Flashcard use the non-CEFR grid. Inspect the actual
  // rendered glyph, its fill, the selected mark and the selected border.
  double contrast(Color first, Color second) {
    final luminance = [first.computeLuminance(), second.computeLuminance()]
      ..sort();
    return (luminance.last + .05) / (luminance.first + .05);
  }

  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
      for (final ielts in [false, true]) {
        testWidgets(
            'Mode grid seven icon/check/border contrasts $width $brightness ielts=$ielts',
            (tester) async {
          viewport(tester, Size(width, width == 320 ? 640 : 844));
          final theme = brightness == Brightness.dark
              ? AppTheme.darkTheme
              : AppTheme.lightTheme;
          final selected = <FlashcardStudyMode>[];
          FlashcardStudyMode? returned;
          await tester.pumpWidget(MaterialApp(
            theme: theme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                  textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: Builder(builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  returned = await FlashcardStudyModesModal.show(
                    context: context,
                    currentMode: FlashcardStudyMode.flipCard,
                    ieltsPractice: ielts,
                    onSelectMode: selected.add,
                  );
                },
                child: const Text('Open mode chooser'),
              ),
            )),
          ));
          await tester.tap(find.text('Open mode chooser'));
          await tester.pumpAndSettle();

          final failures = <String>[];
          void check(String label, Color ink, Color fill,
              {double minimum = 3}) {
            final ratio = contrast(ink, fill);
            if (ratio < minimum) {
              failures.add('$label: ${ratio.toStringAsFixed(2)} < $minimum');
            }
          }

          Color actualIconFill(Finder glyph, Color expected) {
            final parent = find.ancestor(
              of: glyph,
              matching: find.byWidgetPredicate((widget) =>
                  widget is Container &&
                  widget.decoration is BoxDecoration &&
                  (widget.decoration! as BoxDecoration).color == expected),
            );
            expect(parent, findsOneWidget);
            return (tester.widget<Container>(parent).decoration!
                    as BoxDecoration)
                .color!;
          }

          for (final mode in FlashcardStudyMode.values) {
            final tile = find.byKey(ValueKey('flashcard-mode-${mode.name}'));
            await tester.ensureVisible(tile);
            await tester.pumpAndSettle();
            expect(tile.hitTestable(), findsOneWidget);
            final glyph = find.descendant(
                of: tile, matching: find.byIcon(mode.icon));
            expect(glyph, findsOneWidget);
            final fill = actualIconFill(glyph, mode.color);
            check('${mode.name} icon', tester.widget<Icon>(glyph).color!, fill);

            await tester.tap(tile);
            await tester.pumpAndSettle();
            final mark = find.descendant(
                of: tile, matching: find.byIcon(Icons.check));
            expect(mark, findsOneWidget);
            check('${mode.name} selected mark',
                tester.widget<Icon>(mark).color!,
                actualIconFill(mark, mode.color));
            final decoration = tester.widget<AnimatedContainer>(
                find.descendant(
                    of: tile, matching: find.byType(AnimatedContainer)))
                .decoration! as BoxDecoration;
            final effectiveFill = Color.alphaBlend(
                decoration.color!, theme.colorScheme.surface);
            check('${mode.name} selected outline',
                decoration.border!.top.color, effectiveFill);
            expect(selected, isEmpty,
                reason: 'selection alone is not confirmation');
          }
          final start = find.byKey(const ValueKey('flashcard-mode-start'));
          expect(start.hitTestable(), findsOneWidget);
          final button = tester.widget<ElevatedButton>(start);
          final label = tester.widget<Text>(
              find.descendant(of: start, matching: find.byType(Text)));
          check('primary action label', label.style!.color!,
              button.style!.backgroundColor!.resolve({})!, minimum: 4.5);
          await tester.tap(start);
          await tester.pumpAndSettle();
          expect(selected, [FlashcardStudyMode.mixed]);
          expect(returned, FlashcardStudyMode.mixed);
          expect(tester.takeException(), isNull);
          expect(failures, isEmpty,
              reason: 'rendered non-text contrast and CTA readability');
        });
      }
    }
  }
}
