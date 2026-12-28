import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_study_card.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_settings_bottom_sheet.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_mode_bottom_bar.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_study_modes_modal.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_typing_view.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_quiz_view.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_listening_view.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_cloze_view.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_pronunciation_view.dart';
import 'package:studydeck_ai/models/edu_word.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance() + 0.05;
  final y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

void _readable(Color fg, Color bg, String label, {double minimum = 4.5}) {
  expect(_contrast(fg, bg), greaterThanOrEqualTo(minimum),
      reason: '$label: $fg on $bg');
}

void main() {
  final sampleWord = EduWord(
    id: 1,
    title: 'Spring',
    viword: 'Mùa xuân',
    description: 'The season between winter and summer',
    videscription: 'Mùa giữa mùa đông và mùa hè',
    transcription: '/sprɪŋ/',
    example: 'Flowers bloom in spring.',
    level: 'A1',
    partOfSpeech: 'n.',
  );

  final otherWords = [
    EduWord(
      id: 2,
      title: 'Summer',
      viword: 'Mùa hè',
      description: 'The warmest season',
      videscription: 'Mùa nóng nhất',
      transcription: '/ˈsʌm.ər/',
      example: 'It is hot in summer.',
      level: 'A1',
    ),
    EduWord(
      id: 3,
      title: 'Autumn',
      viword: 'Mùa thu',
      description: 'The season before winter',
      videscription: 'Mùa trước mùa đông',
      transcription: '/ˈɔː.təm/',
      example: 'Leaves fall in autumn.',
      level: 'A1',
    ),
    EduWord(
      id: 4,
      title: 'Winter',
      viword: 'Mùa đông',
      description: 'The coldest season',
      videscription: 'Mùa lạnh nhất',
      transcription: '/ˈwɪn.tər/',
      example: 'Snow falls in winter.',
      level: 'A1',
    ),
  ];


  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
      final theme = brightness == Brightness.light
          ? AppTheme.lightTheme
          : AppTheme.darkTheme;

      Future<void> mount(WidgetTester t, Widget body) async {
        await t.pumpWidget(MaterialApp(
          theme: theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(width == 320 ? 1.5 : 1)),
            child: child!,
          ),
          home: Scaffold(body: body),
        ));
        await t.pump();
      }

      Color renderedText(WidgetTester t, Finder label) => t
          .widget<RichText>(find.descendant(
              of: label, matching: find.byType(RichText)).first)
          .text.style!.color!;

      void checkAction(WidgetTester t, String label, bool enabled) {
        final text = find.text(label);
        expect(text, findsOneWidget);
        final button = t.widget<ElevatedButton>(
            find.ancestor(of: text, matching: find.byWidgetPredicate(
                (w) => w is ElevatedButton)));
        expect(button.onPressed != null, enabled);
        final states = enabled ? <WidgetState>{} : {WidgetState.disabled};
        final fill = button.style!.backgroundColor!.resolve(states)!;
        _readable(renderedText(t, text), fill,
            '$label ${enabled ? 'active' : 'disabled'}');
      }

      testWidgets('Study card token and all seven mode labels $width $brightness',
          (t) async {
        await t.binding.setSurfaceSize(Size(width, 800));
        addTearDown(() => t.binding.setSurfaceSize(null));
        await mount(t, FlashcardStudyCard(
          word: sampleWord,
          isStarred: false,
          isFlipped: false,
          flipAnimation: const AlwaysStoppedAnimation(0.0),
          onFlip: () {},
          onSpeak: () {},
          onToggleStar: () {},
        ));
        final pos = find.byKey(const ValueKey('flashcard-pos-badge'));
        final posBackground =
            (t.widget<Container>(pos).decoration! as BoxDecoration).color!;
        _readable(renderedText(t, find.text('n.')), posBackground, 'POS');
        for (final mode in FlashcardStudyMode.values) {
          await mount(t, FlashcardModeBottomBar(
            currentMode: mode,
            cefrLayout: true,
            onChangeMode: () {},
          ));
          _readable(renderedText(t, find.textContaining('Đang học:')),
              theme.colorScheme.surface, 'mode ${mode.name}');
          final iconBox = find.byKey(const ValueKey('flashcard-mode-icon'));
          final iconFill =
              (t.widget<Container>(iconBox).decoration! as BoxDecoration).color!;
          final icon = t.widget<Icon>(
              find.descendant(of: iconBox, matching: find.byType(Icon)));
          _readable(icon.color!, iconFill, 'mode icon ${mode.name}', minimum: 3);
          expect(t.takeException(), isNull);
        }
        await t.pumpWidget(const SizedBox.shrink());
      });

      for (final kind in ['typing', 'listening', 'cloze']) {
        testWidgets('CEFR $kind answer/CTA contrasts $width $brightness',
            (t) async {
          await t.binding.setSurfaceSize(Size(width, 800));
          addTearDown(() => t.binding.setSurfaceSize(null));
          final answers = <bool>[];
          final view = switch (kind) {
            'typing' => FlashcardTypingView(
                word: sampleWord, cefrLayout: true,
                onAnswer: answers.add, onSpeak: () {}),
            'listening' => FlashcardListeningView(
                word: sampleWord, cefrLayout: true,
                onAnswer: answers.add, onPlayAudio: (_) async => 'Giọng đọc mẫu kiểm thử'),
            _ => FlashcardClozeView(
                word: sampleWord, cefrLayout: true,
                onAnswer: answers.add, onSpeak: () {}),
          };
          await mount(t, view);
          checkAction(t, 'Kiểm tra', false);
          await t.enterText(find.byType(TextField), 'sxxxxx');
          await t.pump();
          await t.pump(const Duration(milliseconds: 500));
          checkAction(t, 'Kiểm tra', true);
          if (kind == 'typing') {
            final slot = find.widgetWithText(AnimatedContainer, 's');
            final fill =
                (t.widget<AnimatedContainer>(slot).decoration! as BoxDecoration)
                    .color!;
            _readable(renderedText(t, find.descendant(
                of: slot, matching: find.text('s'))),
                Color.alphaBlend(fill, theme.colorScheme.surface), 'typed letter');
          }
          await t.ensureVisible(find.text('Kiểm tra'));
          await t.tap(find.text('Kiểm tra'));
          await t.pump();
          await t.pump(const Duration(milliseconds: 500));
          checkAction(t, 'Tiếp tục', true);
          expect(answers, isEmpty);
          await t.tap(find.byKey(ValueKey('flashcard_${kind}_card')));
          await t.pump();
          await t.pump(const Duration(milliseconds: 500));
          for (final letter in ['s', 'x']) {
            final slot = find.widgetWithText(AnimatedContainer, letter).first;
            final fill = (t.widget<AnimatedContainer>(slot).decoration
                as BoxDecoration).color;
            _readable(renderedText(t, find.descendant(
                of: slot, matching: find.text(letter))),
                Color.alphaBlend(fill ?? Colors.transparent,
                    theme.colorScheme.surface), 'graded $letter');
          }
          await t.tap(find.text('Tiếp tục'));
          await t.pump();
          expect(answers, [false]);
          expect(t.takeException(), isNull);
          await t.pumpWidget(const SizedBox.shrink());
        });
      }

      testWidgets('Quiz answer and continuation contrast $width $brightness',
          (t) async {
        await t.binding.setSurfaceSize(Size(width, 800));
        addTearDown(() => t.binding.setSurfaceSize(null));
        final answers = <bool>[];
        await mount(t, FlashcardQuizView(
          currentWord: sampleWord,
          allWords: [sampleWord, ...otherWords],
          onAnswer: answers.add,
          onSpeak: () {},
        ));
        await t.ensureVisible(find.text('Mùa hè'));
        await t.tap(find.text('Mùa hè'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 500));
        checkAction(t, 'Tiếp tục', true);
        expect(answers, isEmpty);
        await t.tap(find.text('Tiếp tục'));
        await t.pump();
        expect(answers, [false]);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox.shrink());
      });
    }
  }

  group('Flashcard Mode Bottom Bar Tests', () {
    testWidgets('Renders current mode title and triggers onChangeMode', (tester) async {
      bool changed = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FlashcardModeBottomBar(
              currentMode: FlashcardStudyMode.flipCard,
              onChangeMode: () {
                changed = true;
              },
            ),
          ),
        ),
      );

      expect(find.text('Chế độ luyện tập'), findsOneWidget);
      expect(find.text('Đang học: Lật thẻ (SRS)'), findsOneWidget);
      expect(find.text('Đổi chế độ'), findsOneWidget);

      await tester.tap(find.text('Đổi chế độ'));
      expect(changed, isTrue);
    });

    testWidgets('Renders mixed mode with currentSubMode label', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FlashcardModeBottomBar(
              currentMode: FlashcardStudyMode.mixed,
              currentSubMode: FlashcardStudyMode.quiz,
              onChangeMode: () {},
            ),
          ),
        ),
      );

      expect(find.text('Chế độ luyện tập'), findsOneWidget);
      expect(find.text('Đang học: Tổng hợp • Quiz'), findsOneWidget);
    });
  });

  group('Shared mode-picker CTA regression', () {
    for (final width in [320.0, 390.0]) {
      for (final brightness in Brightness.values) {
        for (final ielts in [false, true]) {
          testWidgets('visible mode action at $width $brightness ielts=$ielts',
              (tester) async {
            tester.view.devicePixelRatio = 1;
            tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
            addTearDown(tester.view.reset);
            final theme = brightness == Brightness.dark
                ? AppTheme.darkTheme : AppTheme.lightTheme;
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
                  child: const Text('Open study modes'),
                ),
              )),
            ));
            await tester.tap(find.text('Open study modes'));
            await tester.pumpAndSettle();
            Finder start = find.text('Bắt đầu với Lật thẻ');
            // Regress the real button contrast, not just presence of its string.
            final label = tester.widget<Text>(start);
            final button = find.ancestor(of: start, matching: find.byType(ElevatedButton));
            final cta = tester.widget<ElevatedButton>(button);
            final ink = label.style!.color!;
            final fill = cta.style!.backgroundColor!.resolve({})!;
            _readable(ink, fill, 'mode picker CTA');
            expect(ink, theme.colorScheme.onPrimary);
            expect(cta.onPressed, isNotNull);
            expect(start.hitTestable(), findsOneWidget);
            expect(find.byTooltip('Đóng').hitTestable(), findsOneWidget);

            expect(find.text('10/10 lượt'), findsNothing);
            expect(find.text('AI Pro'), findsNothing);
            expect(find.text('Miễn phí'), findsNothing);
            expect(find.text('Chọn phương pháp học bạn muốn'), findsNothing);
            final title = find.text('Chế độ luyện tập');
            final top = tester.getRect(title);
            final bottom = tester.getRect(button);
            final grid = find.byKey(const ValueKey('flashcard-mode-scroll'));
            expect(grid, findsOneWidget);
            for (var drag = 0; drag < 3; drag++) {
              await tester.drag(grid, const Offset(0, -100));
              await tester.pumpAndSettle();
              expect(tester.getRect(title), top);
              expect(tester.getRect(button), bottom);
              expect(start.hitTestable(), findsOneWidget);
            }
            await tester.drag(grid, const Offset(0, 100));
            await tester.pumpAndSettle();
            expect(tester.getRect(title), top);
            expect(tester.getRect(button), bottom);
            for (final mode in FlashcardStudyMode.values) {
              expect(find.byKey(ValueKey('flashcard-mode-${mode.name}')), findsOneWidget);
            }
            final mixed = find.text('Tổng hợp');
            await tester.ensureVisible(mixed);
            await tester.pumpAndSettle();
            expect(mixed.hitTestable(), findsOneWidget);
            await tester.tap(mixed);
            await tester.pumpAndSettle();
            start = find.text('Bắt đầu với Tổng hợp');
            expect(start.hitTestable(), findsOneWidget);
            expect(find.byTooltip('Đóng').hitTestable(), findsOneWidget);
            expect(selected, isEmpty);
            await tester.tap(start);
            await tester.pumpAndSettle();
            expect(returned, FlashcardStudyMode.mixed);
            expect(selected, [FlashcardStudyMode.mixed]);
            await tester.tap(find.text('Open study modes'));
            await tester.pumpAndSettle();
            await tester.drag(find.text('Chế độ luyện tập'), const Offset(0, 600));
            await tester.pumpAndSettle();
            expect(returned, isNull);
            expect(selected, [FlashcardStudyMode.mixed]);
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  });

  group('Flashcard Study Modes Modal Tests', () {
    for (final brightness in Brightness.values) {
      testWidgets('CEFR start action has readable foreground in $brightness',
          (tester) async {
        final theme = brightness == Brightness.light
            ? AppTheme.lightTheme
            : AppTheme.darkTheme;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: FlashcardStudyModesModal(
                currentMode: FlashcardStudyMode.quiz,
                cefrPractice: true,
                onSelectMode: (_) {},
              ),
            ),
          ),
        );
        expect(find.text('Đang dùng'), findsNothing);
        expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
        final selectedTile = find.ancestor(
          of: find.text('Luyện từ'),
          matching: find.byWidgetPredicate(
            (widget) => widget is Semantics && widget.properties.selected == true,
          ),
        );
        expect(selectedTile, findsOneWidget);
        final label = find.text('Bắt đầu với Luyện từ');
        await tester.ensureVisible(label);
        await tester.pumpAndSettle();
        final ink = tester.widget<Text>(label).style!.color!;
        final cta = tester.widget<ElevatedButton>(find.ancestor(
          of: label,
          matching: find.byType(ElevatedButton),
        ));
        final fill = cta.style!.backgroundColor!.resolve({})!;
        expect(ink, theme.colorScheme.onPrimary);
        expect(fill, theme.colorScheme.primary);
        final values = [ink.computeLuminance(), fill.computeLuminance()]..sort();
        expect((values.last + .05) / (values.first + .05),
            greaterThanOrEqualTo(4.5));
      });
    }

    for (final width in [320.0, 390.0]) {
      testWidgets('CEFR sheet fits $width dp with text scaled 2×', (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: FlashcardStudyModesModal(
              currentMode: FlashcardStudyMode.quiz,
              cefrPractice: true,
              onSelectMode: (_) {},
            ),
          ),
        ));
        final title = find.text('Chế độ luyện tập');
        final close = find.byTooltip('Đóng');
        expect(tester.getRect(close).left, greaterThan(tester.getRect(title).left));
        expect(tester.getRect(close).width, greaterThanOrEqualTo(48));
        await tester.ensureVisible(find.text('Bắt đầu với Luyện từ'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('Displays seven study modes and allows selecting mixed mode', (tester) async {
      FlashcardStudyMode? selectedMode;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FlashcardStudyModesModal(
              currentMode: FlashcardStudyMode.flipCard,
              onSelectMode: (mode) {
                selectedMode = mode;
              },
            ),
          ),
        ),
      );

      expect(find.text('Chế độ luyện tập'), findsOneWidget);
      expect(find.text('Lật thẻ'), findsOneWidget);
      expect(find.text('Gõ từ'), findsOneWidget);
      expect(find.text('Quiz trắc nghiệm'), findsOneWidget);
      expect(find.text('Luyện nghe'), findsOneWidget);
      expect(find.text('Điền vào chỗ trống'), findsOneWidget);
      expect(find.text('Luyện phát âm AI'), findsOneWidget);
      expect(find.text('Card Blast'), findsNothing);
      expect(FlashcardStudyMode.values, hasLength(7));
      expect(find.text('Tổng hợp'), findsOneWidget);

      // Cuộn tới và chọn chế độ Tổng hợp
      final mixedOption = find.text('Tổng hợp');
      await tester.ensureVisible(mixedOption);
      await tester.pumpAndSettle();
      await tester.tap(mixedOption);
      await tester.pumpAndSettle();

      // Nút bắt đầu cập nhật tên chế độ
      final startBtn = find.text('Bắt đầu với Tổng hợp');
      expect(startBtn, findsOneWidget);
      await tester.ensureVisible(startBtn);
      await tester.pumpAndSettle();
      await tester.tap(startBtn);
      expect(selectedMode, equals(FlashcardStudyMode.mixed));
    });
  });

  group('Flashcard Typing View Tests', () {
    testWidgets('Gives hint and checks correct answer with 3D flip to back face', (tester) async {
      bool? isCorrect;
      bool spoke = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FlashcardTypingView(
              word: sampleWord,
              onAnswer: (correct) => isCorrect = correct,
              onSpeak: () => spoke = true,
            ),
          ),
        ),
      );

      expect(find.text('Mùa xuân'), findsOneWidget);

      // Bấm nút Gợi ý: Hiển thị mờ chữ đầu ('S') và chữ cuối ('g')
      await tester.tap(find.text('Gợi ý'));
      await tester.pump();
      expect(find.widgetWithText(AnimatedContainer, 'S'), findsOneWidget);
      expect(find.widgetWithText(AnimatedContainer, 'g'), findsOneWidget);

      // Thử chạm vào ô bất kỳ: vẫn nhập tuần tự
      await tester.tap(find.widgetWithText(AnimatedContainer, 'g'));
      await tester.pump();

      // Gõ đáp án đúng theo thứ tự
      await tester.enterText(find.byType(TextField), 'spring');
      await tester.pump();

      // Bấm Kiểm tra và chờ animation lật thẻ 3D hoàn tất
      await tester.tap(find.text('Kiểm tra'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(spoke, isTrue);
      expect(find.text('Chính xác!'), findsOneWidget);
      expect(find.text('Tiếp tục'), findsOneWidget);

      // Kiểm tra các thành phần trên Mặt Sau
      expect(find.text('TIẾNG ANH'), findsOneWidget);
      expect(find.text('Spring'), findsOneWidget);
      expect(find.text('Sửa'), findsNothing);
      expect(find.text('Thêm ảnh'), findsNothing);
      expect(find.text('Thêm ghi chú'), findsNothing);
      expect(find.text('Chạm để lật lại'), findsNothing);

      // Thử chạm vào thẻ để lật lại mặt trước (không còn focus ô nhập)
      await tester.tap(find.byKey(const ValueKey('flashcard_typing_card')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Mùa xuân'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);

      // Chạm vào thẻ lần nữa để lật lại mặt sau
      await tester.tap(find.byKey(const ValueKey('flashcard_typing_card')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Spring'), findsOneWidget);

      // Bấm nút Tiếp tục để hoàn tất và chuyển thẻ
      await tester.tap(find.text('Tiếp tục'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(isCorrect, isTrue);
    });

    testWidgets('Checks incorrect answer flips to back with correct word info and highlights per-letter match', (tester) async {
      bool? isCorrect;
      bool spoke = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FlashcardTypingView(
              word: sampleWord,
              onAnswer: (correct) => isCorrect = correct,
              onSpeak: () => spoke = true,
            ),
          ),
        ),
      );

      // Gõ đáp án: 'sxxxx' ('s' đúng, các chữ sau sai)
      await tester.enterText(find.byType(TextField), 'sxxxx');
      await tester.pump();

      // Bấm Kiểm tra: Lật thẻ sang mặt sau ngay lập tức
      await tester.tap(find.text('Kiểm tra'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(spoke, isTrue);
      expect(find.text('Đáp án: Spring'), findsOneWidget);
      expect(find.text('Tiếp tục'), findsOneWidget);

      // Mặt sau hiển thị kiến thức chi tiết của từ đúng
      expect(find.text('TIẾNG ANH'), findsOneWidget);
      expect(find.text('Spring'), findsOneWidget);
      expect(find.text('"Flowers bloom in spring."'), findsOneWidget);

      // Lật lại mặt trước để kiểm tra: chữ cái 's' đúng và 'x' sai
      await tester.tap(find.byKey(const ValueKey('flashcard_typing_card')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Mùa xuân'), findsOneWidget);
      expect(find.widgetWithText(AnimatedContainer, 's'), findsOneWidget);

      // Bấm Tiếp tục
      await tester.tap(find.text('Tiếp tục'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(isCorrect, isFalse);
    });
  });

  group('Flashcard Quiz View Tests', () {
    testWidgets('Selects correct option directly and flips to back with success banner', (tester) async {
      bool? isCorrect;
      bool spoke = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FlashcardQuizView(
              currentWord: sampleWord,
              allWords: [sampleWord, ...otherWords],
              onAnswer: (correct) => isCorrect = correct,
              onSpeak: () => spoke = true,
            ),
          ),
        ),
      );

      expect(find.text('Spring'), findsOneWidget);
      expect(find.text('Mùa xuân'), findsOneWidget);

      // Bấm vào đáp án đúng "Mùa xuân"
      await tester.tap(find.text('Mùa xuân'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(spoke, isTrue);
      expect(find.text('Chính xác!'), findsOneWidget);
      expect(find.text('Tiếp tục'), findsOneWidget);

      // Mặt sau hiển thị chi tiết từ vựng
      expect(find.text('TIẾNG ANH'), findsOneWidget);
      expect(find.text('"Flowers bloom in spring."'), findsOneWidget);

      // Bấm Tiếp tục
      await tester.tap(find.text('Tiếp tục'));
      await tester.pump();
      expect(isCorrect, isTrue);
    });

    testWidgets('Selects wrong option, marks red and green, flips to back with correct answer banner', (tester) async {
      bool? isCorrect;
      bool spoke = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FlashcardQuizView(
              currentWord: sampleWord, // correctAnswer = 'Mùa xuân'
              allWords: [sampleWord, ...otherWords], // otherWords: 'Mùa hè', 'Mùa thu', 'Mùa đông'
              onAnswer: (correct) => isCorrect = correct,
              onSpeak: () => spoke = true,
            ),
          ),
        ),
      );

      // Bấm vào một đáp án sai ('Mùa hè')
      await tester.tap(find.text('Mùa hè'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Lập tức phát âm, lật thẻ sang mặt sau với banner đáp án đúng tiếng Việt
      expect(spoke, isTrue);
      expect(find.text('Đáp án: Mùa xuân'), findsOneWidget);
      expect(find.text('Tiếp tục'), findsOneWidget);

      // Bấm Tiếp tục -> isCorrect là false do đã trả lời sai
      await tester.tap(find.text('Tiếp tục'));
      await tester.pump();
      expect(isCorrect, isFalse);
    });
  });

  group('Flashcard Listening View Tests', () {
    for (final cefr in [true, false]) {
      testWidgets('Hint display casing is CEFR-only: $cefr', (tester) async {
        final word = EduWord(
          id: 44,
          title: 'tube',
          viword: 'ống',
          description: 'A hollow cylinder',
          videscription: '',
          transcription: '/tjuːb/',
          example: '',
          level: 'A2',
        );
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: FlashcardListeningView(
              word: word,
              cefrLayout: cefr,
              onAnswer: (_) {},
              onPlayAudio: (_) async => 'Giọng đọc mẫu kiểm thử',
            ),
          ),
        ));
        final hint = cefr ? find.byTooltip('Gợi ý') : find.text('Gợi ý');
        await tester.tap(hint);
        await tester.pump();
        expect(find.text(cefr ? 'Ống' : 'ống'), findsOneWidget);
        expect(find.text(cefr ? 'ống' : 'Ống'), findsNothing);
        expect(word.viword, 'ống');
        expect(word.title, 'tube');
        expect(word.transcription, '/tjuːb/');
      });
    }

    for (final width in [320.0, 390.0]) {
      testWidgets('CEFR listening has two truthful playback actions at $width',
          (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
        addTearDown(tester.view.reset);
        final rates = <double>[];
        final answers = <bool>[];
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(width == 320 ? 1.5 : 1)),
            child: child!,
          ),
          home: Scaffold(
            body: FlashcardListeningView(
              word: sampleWord,
              cefrLayout: true,
              onAnswer: answers.add,
              onPlayAudio: (rate) async {
                rates.add(rate);
                return 'Giọng đọc mẫu kiểm thử';
              },
            ),
          ),
        ));
        await tester.pump();
        expect(rates, [0.5]);
        final waveform = find.byIcon(Icons.graphic_eq_rounded);
        await tester.ensureVisible(waveform);
        await tester.tap(waveform, warnIfMissed: false);
        await tester.pump();
        expect(rates, [0.5], reason: 'Decorative waveform must not play twice');
        expect(find.text('Nghe 1.0x'), findsNothing);
        expect(find.text('Chậm 0.75x'), findsNothing);
        final normal = find.text('Nghe');
        final slow = find.text('Nghe chậm');
        expect(normal, findsOneWidget);
        expect(slow, findsOneWidget);
        await tester.ensureVisible(normal);
        await tester.tap(normal);
        await tester.pump();
        await tester.ensureVisible(slow);
        await tester.tap(slow);
        await tester.pump();
        expect(rates, [0.5, 0.5, 0.375]);
        expect(answers, isEmpty);
        await tester.tap(find.byTooltip('Gợi ý'));
        await tester.pump();
        expect(find.text('Mùa xuân'), findsOneWidget);
        await tester.enterText(find.byType(TextField),
            width == 320 ? 'spring' : 'winter');
        await tester.pump();
        await tester.ensureVisible(find.text('Kiểm tra'));
        await tester.tap(find.text('Kiểm tra'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(rates.last, 0.5);
        expect(answers, isEmpty);
        await tester.tap(find.text('Tiếp tục'));
        await tester.pump();
        expect(answers, [width == 320]);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }

    testWidgets('listening cannot award a result before checked current-word playback',
        (tester) async {
      final pending = <Completer<String?>>[];
      final answers = <bool>[];
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: FlashcardListeningView(
            word: sampleWord,
            cefrLayout: true,
            onAnswer: answers.add,
            onPlayAudio: (_) {
              final call = Completer<String?>();
              pending.add(call);
              return call.future;
            },
          ),
        ),
      ));
      await tester.pump();
      final check = find.widgetWithText(ElevatedButton, 'Kiểm tra');
      await tester.enterText(find.byType(TextField), 'spring');
      await tester.pump();
      expect(tester.widget<ElevatedButton>(check).onPressed, isNull);
      pending.single.complete(null);
      await tester.pump();
      expect(tester.widget<ElevatedButton>(check).onPressed, isNull);
      expect(find.textContaining('Chưa phát được'), findsOneWidget);
      final play = find.text('Nghe');
      await tester.ensureVisible(play);
      await tester.tap(play);
      await tester.pump();
      expect(tester.widget<ElevatedButton>(check).onPressed, isNull);
      pending.last.complete('Giọng tổng hợp Mỹ (StudyDeck)');
      await tester.pump();
      expect(tester.widget<ElevatedButton>(check).onPressed, isNotNull);
      expect(find.text('Giọng tổng hợp Mỹ (StudyDeck)'), findsOneWidget);
      await tester.ensureVisible(check);
      await tester.tap(check);
      await tester.pump();
      pending.last.complete('Giọng tổng hợp Mỹ (StudyDeck)');
      await tester.pump(const Duration(milliseconds:500));
      await tester.tap(find.text('Tiếp tục'));
      await tester.pump();
      expect(answers,[true]);
      expect(tester.takeException(),isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Plays audio and validates listening input with 3D flip and continue button', (tester) async {
      bool? isCorrect;
      double? playedRate;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FlashcardListeningView(
              word: sampleWord,
              onAnswer: (correct) => isCorrect = correct,
              onPlayAudio: (rate) async {
                playedRate = rate;
                return 'Giọng đọc mẫu kiểm thử';
              },
            ),
          ),
        ),
      );

      // Tự động play khi init
      expect(playedRate, equals(0.5));
      expect(find.text('Luyện nghe chính tả'), findsOneWidget);

      // Bấm nút chậm 0.75x
      await tester.tap(find.text('Chậm 0.75x'));
      await tester.pump();
      expect(playedRate, equals(0.375));

      // Bấm nút gợi ý
      await tester.tap(find.text('Gợi ý'));
      await tester.pump();
      expect(find.text('Mùa xuân'), findsOneWidget);

      // Gõ đáp án và nộp
      await tester.enterText(find.byType(TextField), 'spring');
      await tester.pump();
      await tester.tap(find.text('Kiểm tra'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Chính xác!'), findsOneWidget);
      expect(find.text('Tiếp tục'), findsOneWidget);

      await tester.tap(find.text('Tiếp tục'));
      await tester.pump();
      expect(isCorrect, isTrue);
    });
  });

  group('Flashcard Cloze View Tests', () {
    testWidgets('Generates cloze sentence and checks answer with 3D flip and continue button', (tester) async {
      bool? isCorrect;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FlashcardClozeView(
              word: sampleWord,
              onAnswer: (correct) => isCorrect = correct,
              onSpeak: () {},
            ),
          ),
        ),
      );

      expect(find.text('Điền vào chỗ trống'), findsOneWidget);
      expect(find.textContaining('[ _ _ _ _ _ _ ]'), findsOneWidget);

      // Bấm nút gợi ý
      await tester.tap(find.text('Gợi ý'));
      await tester.pump();
      expect(find.text('Gợi ý: Mùa xuân'), findsOneWidget);

      // Nhập đáp án
      await tester.enterText(find.byType(TextField), 'spring');
      await tester.pump();
      await tester.tap(find.text('Kiểm tra'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Chính xác!'), findsOneWidget);
      expect(find.text('Tiếp tục'), findsOneWidget);

      await tester.tap(find.text('Tiếp tục'));
      await tester.pump();
      expect(isCorrect, isTrue);
    });
  });

  group('Flashcard Study Card Customization Tests', () {
    testWidgets('Renders front card with English word and IPA by default', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FlashcardStudyCard(
              word: sampleWord,
              isStarred: false,
              isFlipped: false,
              flipAnimation: const AlwaysStoppedAnimation(0.0),
              onFlip: () {},
              onSpeak: () {},
              onToggleStar: () {},
              isFrontVietnamese: false,
              showIpa: true,
              showExample: true,
            ),
          ),
        ),
      );

      expect(find.text('Spring'), findsOneWidget);
      expect(find.text('n.'), findsOneWidget);
      expect(find.text('/sprɪŋ/'), findsOneWidget);
      expect(find.text('Chạm thẻ để xem giải nghĩa'), findsOneWidget);
    });

    testWidgets('Renders front card with Vietnamese word when isFrontVietnamese is true', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FlashcardStudyCard(
              word: sampleWord,
              isStarred: false,
              isFlipped: false,
              flipAnimation: const AlwaysStoppedAnimation(0.0),
              onFlip: () {},
              onSpeak: () {},
              onToggleStar: () {},
              isFrontVietnamese: true,
              showIpa: true,
              showExample: true,
            ),
          ),
        ),
      );

      expect(find.text('Mùa xuân'), findsOneWidget);
      expect(find.text('/sprɪŋ/'), findsNothing);
      expect(find.text('Chạm thẻ để xem từ tiếng Anh'), findsOneWidget);
    });

    testWidgets('Hides IPA when showIpa is false', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FlashcardStudyCard(
              word: sampleWord,
              isStarred: false,
              isFlipped: false,
              flipAnimation: const AlwaysStoppedAnimation(0.0),
              onFlip: () {},
              onSpeak: () {},
              onToggleStar: () {},
              isFrontVietnamese: false,
              showIpa: false,
              showExample: true,
            ),
          ),
        ),
      );

      expect(find.text('Spring'), findsOneWidget);
      expect(find.text('/sprɪŋ/'), findsNothing);
    });

    testWidgets('Renders back card with and without example based on showExample', (tester) async {
      // 1. With example
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FlashcardStudyCard(
              word: sampleWord,
              isStarred: false,
              isFlipped: true,
              flipAnimation: const AlwaysStoppedAnimation(1.0),
              onFlip: () {},
              onSpeak: () {},
              onToggleStar: () {},
              isFrontVietnamese: false,
              showIpa: true,
              showExample: true,
            ),
          ),
        ),
      );

      expect(find.text('VÍ DỤ:'), findsOneWidget);
      expect(find.text('Flowers bloom in spring.'), findsOneWidget);

      // 2. Without example
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FlashcardStudyCard(
              word: sampleWord,
              isStarred: false,
              isFlipped: true,
              flipAnimation: const AlwaysStoppedAnimation(1.0),
              onFlip: () {},
              onSpeak: () {},
              onToggleStar: () {},
              isFrontVietnamese: false,
              showIpa: true,
              showExample: false,
            ),
          ),
        ),
      );

      expect(find.text('VÍ DỤ:'), findsNothing);
    });
  });

  group('Flashcard Settings Bottom Sheet Tests', () {
    testWidgets('Opens settings sheet and renders all customization options', (tester) async {
      bool frontLangChanged = false;
      bool shuffleTriggered = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                return ElevatedButton(
                  onPressed: () {
                    FlashcardSettingsBottomSheet.show(
                      context,
                      onShuffle: () {
                        shuffleTriggered = true;
                      },
                      isFrontVietnamese: false,
                      onChangeFrontLanguage: (val) => frontLangChanged = val,
                      showIpa: true,
                      onToggleShowIpa: (_) {},
                      showExample: true,
                      onToggleShowExample: (_) {},
                    );
                  },
                  child: const Text('Mở Cài Đặt'),
                );
              },
            ),
          ),
        ),
      );

      // Mở modal
      await tester.tap(find.text('Mở Cài Đặt'));
      await tester.pumpAndSettle();

      expect(find.text('Cài đặt học tập Flashcard'), findsOneWidget);
      expect(find.text('Trộn ngẫu nhiên thẻ'), findsOneWidget);
      expect(find.text('Trộn ngay'), findsOneWidget);
      expect(find.text('Mặt trước của thẻ'), findsOneWidget);
      expect(find.text('Tiếng Anh (Mặc định)'), findsOneWidget);
      expect(find.text('Tiếng Việt'), findsOneWidget);
      expect(find.text('Hiển thị phiên âm IPA'), findsOneWidget);
      expect(find.text('Hiển thị câu ví dụ ngữ cảnh'), findsOneWidget);

      // Nhấn nút Trộn ngay
      await tester.tap(find.text('Trộn ngay'));
      await tester.pump();
      expect(shuffleTriggered, isTrue);

      // Chuyển mặt trước sang Tiếng Việt
      await tester.tap(find.text('Tiếng Việt'));
      await tester.pump();
      expect(frontLangChanged, isTrue);
    });
  });

  group('Flashcard Pronunciation View Tests', () {
    testWidgets('Renders word and IPA; missing recording cannot submit fake mastery', (tester) async {
      bool answered = false;
      int answerCalls = 0;
      bool spoken = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FlashcardPronunciationView(
              word: sampleWord,
              onAnswer: (val) {
                answered = val;
                answerCalls++;
              },
              onSpeak: () {
                spoken = true;
              },
            ),
          ),
        ),
      );

      expect(spoken, isTrue);
      expect(find.text('Spring'), findsOneWidget);
      expect(find.text('/sprɪŋ/'), findsOneWidget);
      expect(find.text('Mùa xuân'), findsOneWidget);
      expect(find.text('Luyện phát âm AI'), findsOneWidget);
      expect(find.text('Chạm micro để phát âm từ này'), findsOneWidget);

      // Chạm micro để thu âm
      await tester.tap(find.byIcon(Icons.mic_rounded).last);
      await tester.pump(const Duration(milliseconds: 200));

      // Chạm stop để kết thúc thu âm và phân tích
      await tester.tap(find.byIcon(Icons.stop_rounded));
      await tester.pump(const Duration(milliseconds: 300));

      // Không có bản thu thật: không tạo điểm mô phỏng hoặc ghi mastery.
      expect(find.text('Tiếp tục'), findsNothing);
      expect(find.textContaining('Chưa đủ thông tin'), findsOneWidget);
      expect(answered, isFalse);
      expect(answerCalls, 0);
    });
  });
}
