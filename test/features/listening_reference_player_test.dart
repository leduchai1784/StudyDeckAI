import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/listening/models/listening_test_model.dart';
import 'package:studydeck_ai/features/skills/listening/screens/listening_test_screen.dart';

ListeningQuestion q(int number, QuestionType type, String text, [List<String>? options]) =>
    ListeningQuestion(questionNumber: number, type: type, questionText: text,
        options: options, correctAnswer: '', explanation: '',
        audioTimestampSeconds: 0, transcriptEvidence: '');

ListeningTest fixture({bool audio = true}) => ListeningTest(
  id: 'synthetic-listening', title: 'Synthetic Listening', subtitle: '',
  bandTarget: '', durationMinutes: 30,
  sections: [
    ListeningSection(partNumber: 1, sectionTitle: 'Booking', sectionInstruction: 'Complete the notes.',
      fullTranscript: 'Unapproved legacy text must never be read.',
      audioUrl: audio ? 'https://fixture.invalid/one.mp3' : null,
      questions: [
        q(1, QuestionType.gapFill, 'Phone: [1]'),
        q(2, QuestionType.gapFill, 'Original text without placeholder'),
        q(3, QuestionType.multipleChoice, 'Which time?', ['A. Morning', 'B. Afternoon']),
        q(4, QuestionType.matching, 'Match object', ['A. Desk', 'B. Chair']),
        q(5, QuestionType.matching, 'Ambiguous options', ['A. First', 'A. Second']),
      ]),
    ListeningSection(partNumber: 2, sectionTitle: 'Tour', sectionInstruction: '',
      fullTranscript: '', audioUrl: audio ? 'https://fixture.invalid/two.mp3' : null,
      questions: [q(1, QuestionType.gapFill, 'Location: ___')]),
  ],
);

class AudioFixture implements ListeningReferenceAudio {
  final durations = StreamController<Duration>.broadcast(sync: true);
  final positions = StreamController<Duration>.broadcast(sync: true);
  final ends = StreamController<void>.broadcast(sync: true);
  final urls = <String>[], rates = <double>[];
  final seeks = <Duration>[];
  int resumes = 0, pauses = 0, stops = 0;
  bool fail = false;
  Completer<void>? pending;
  @override Stream<Duration> get duration => durations.stream;
  @override Stream<Duration> get position => positions.stream;
  @override Stream<void> get completed => ends.stream;
  @override Future<void> prepare(String url) async {
    urls.add(url);
    if (fail) throw StateError('Synthetic failure');
    await pending?.future;
  }
  @override Future<void> resume() async { resumes++; }
  @override Future<void> pause() async { pauses++; }
  @override Future<void> seek(Duration duration) async { seeks.add(duration); }
  @override Future<void> setRate(double value) async { rates.add(value); }
  @override Future<void> stop() async { stops++; }
  @override Future<void> dispose() async {}
}

class SpeechFixture implements ListeningReferenceSpeech {
  final ends = StreamController<void>.broadcast(sync: true);
  final errors = StreamController<void>.broadcast(sync: true);
  final spoken = <String>[];
  String? accent;
  double? speed;
  @override Stream<void> get completed => ends.stream;
  @override Stream<void> get failed => errors.stream;
  @override Future<void> prepare(String language, double rate) async {
    accent = language; speed = rate;
  }
  @override Future<void> speak(String text) async { spoken.add(text); }
  @override Future<void> stop() async {}
  @override Future<void> dispose() async {}
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => UserScope.instance.selectForTesting(null));

  Future<void> show(WidgetTester tester, Finder target, {bool up = false}) async {
    if (target.evaluate().isEmpty) {
      await tester.scrollUntilVisible(target, up ? -220 : 220,
          scrollable: find.byType(Scrollable).first);
    }
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder target, {bool up = false}) async {
    await show(tester, target, up: up);
    await tester.pumpAndSettle();
    expect(target.hitTestable(), findsOneWidget);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      final theme = dark ? 'dark' : 'light';
      testWidgets('reference three question types, Part and keyboard $width $theme', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 844);
        addTearDown(tester.view.reset);
        final capture = Platform.environment['LISTENING_REFERENCE_CAPTURE_DIR'];
        final shot = GlobalKey();
        if (capture != null) {
          await tester.runAsync(() async {
            final font = FontLoader('BeVietnamPro');
            for (final weight in ['Regular','Medium','SemiBold','Bold']) {
              font.addFont(rootBundle.load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
            }
            await font.load();
            await (FontLoader('MaterialIcons')
                ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
          });
        }
        Future<void> frame(String name) async {
          if (capture == null) return;
          await tester.pump();
          final boundary = shot.currentContext!.findRenderObject() as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 2);
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            File('$capture/${width.toInt()}-$theme-$name.png').writeAsBytesSync(png!.buffer.asUint8List());
            image.dispose();
          });
        }
        await tester.pumpWidget(MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: RepaintBoundary(key: shot, child: child!),
          ),
          home: ListeningTestScreen(test: fixture(), audioFactory: AudioFixture.new),
        ));
        await tester.pumpAndSettle();
        expect(find.text('Phone: [1]'), findsNothing);
        expect(find.text('Đã làm: 0/6'), findsOneWidget);
        expect(find.text('Chỉ xem'), findsOneWidget);
        expect(find.textContaining('03:00'), findsNothing);
        final progress = tester.widget<LinearProgressIndicator>(
          find.byWidgetPredicate((w) => w is LinearProgressIndicator && w.semanticsLabel == 'Tiến độ Part'));
        double contrast(Color first, Color second) {
          final a = first.computeLuminance();
          final b = second.computeLuminance();
          return a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
        }
        expect(contrast(progress.color!, progress.backgroundColor!), greaterThanOrEqualTo(3));
        final title = find.text('Bản ghi gốc');
        final colors = Theme.of(tester.element(title)).colorScheme;
        expect(contrast(tester.widget<Text>(title).style!.color!, colors.secondaryContainer),
          greaterThanOrEqualTo(4.5));
        await frame('entry');
        await tap(tester, find.byTooltip('Cài đặt âm thanh'));
        expect(find.text('Giọng đọc máy'), findsNothing);
        await frame('settings');
        await tap(tester, find.byTooltip('Đóng cài đặt'));
        final phone = find.byKey(const ValueKey('reference-answer-0:0'));
        await show(tester, phone);
        expect(find.text('Phone:'), findsOneWidget);
        await tester.enterText(phone, '00123');
        tester.view.viewInsets = const FakeViewPadding(bottom: 220);
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(phone).controller!.text, '00123');
        expect(tester.widget<TextField>(phone).keyboardType, TextInputType.text);
        expect(phone.hitTestable(), findsOneWidget);
        tester.testTextInput.hide();
        FocusManager.instance.primaryFocus?.unfocus();
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        await frame('gap');
        await show(tester, find.byKey(const ValueKey('reference-answer-0:1')));
        expect(find.text('Original text without placeholder'), findsOneWidget);
        await tap(tester, find.byKey(const ValueKey('reference-option-0:2-B')));
        await frame('choice');
        final matching = find.byKey(const ValueKey('reference-matching-0:3'));
        await tap(tester, matching);
        await tap(tester, find.text('B. Chair').last);
        await frame('matching');
        expect(find.byKey(const ValueKey('reference-matching-0:4')), findsNothing);
        await tap(tester, find.byKey(const ValueKey('reference-option-0:4-option:1')));
        await frame('questions');
        await tap(tester, find.byKey(const ValueKey('reference-part-1')), up: true);
        final other = find.byKey(const ValueKey('reference-answer-1:0'));
        await show(tester, other);
        await tester.enterText(other, 'Hall');
        FocusManager.instance.primaryFocus?.unfocus();
        tester.testTextInput.hide();
        await tester.pumpAndSettle();
        await show(tester, find.text('Đã làm: 5/6'), up: true);
        expect(find.text('Đã làm: 5/6'), findsOneWidget);
        await tap(tester, find.byKey(const ValueKey('reference-part-0')), up: true);
        await show(tester, phone);
        expect(tester.widget<TextField>(phone).controller!.text, '00123');
        await show(tester, matching);
        expect(find.text('B. Chair'), findsWidgets);
        await show(tester, find.text('Đã làm: 5/6'), up: true);
        expect(find.text('Đã làm: 5/6'), findsOneWidget);
        expect(find.text('Nộp bài'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('footer double tap advances only the rendered Part and preserves answers',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final first = fixture(audio: false);
    final exam = first.copyWithSections([
      ...first.sections,
      ListeningSection(
        partNumber: 3,
        sectionTitle: 'Synthetic third Part',
        sectionInstruction: '',
        fullTranscript: '',
        questions: [q(1, QuestionType.gapFill, 'Third: ___')],
      ),
      ListeningSection(
        partNumber: 4,
        sectionTitle: 'Synthetic fourth Part',
        sectionInstruction: '',
        fullTranscript: '',
        questions: [q(1, QuestionType.gapFill, 'Fourth: ___')],
      ),
    ]);
    await tester.pumpWidget(MaterialApp(home: ListeningTestScreen(test: exam)));
    await tester.pumpAndSettle();
    final firstAnswer = find.byKey(const ValueKey('reference-answer-0:0'));
    await show(tester, firstAnswer);
    await tester.enterText(firstAnswer, '00123');
    tester.testTextInput.hide();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    final next = find.text('Part tiếp theo').hitTestable();
    for (var part = 1; part < 4; part++) {
      expect(next, findsOneWidget);
      // Both taps are delivered before the next Part has rendered.
      await tester.tap(next);
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(
          find.byKey(ValueKey('reference-part-$part'))).selected, isTrue);
    }
    expect(find.text('Về danh sách đề'), findsOneWidget);
    expect(find.text('Nộp bài'), findsNothing);
    await tap(tester, find.byKey(const ValueKey('reference-part-0')), up: true);
    await show(tester, firstAnswer);
    expect(tester.widget<TextField>(firstAnswer).controller!.text, '00123');
    expect(find.text('Đã làm: 1/8'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ordinary mobile keyboard layout retains the focused inline answer',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: ListeningTestScreen(
      test: fixture(), audioFactory: AudioFixture.new,
    )));
    await tester.pumpAndSettle();
    final phone = find.byKey(const ValueKey('reference-answer-0:0'));
    await show(tester, phone);
    await tester.enterText(phone, '00014');
    tester.view.viewInsets = const FakeViewPadding(bottom: 330);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(phone).controller!.text, '00014');
    expect(tester.widget<TextField>(phone).focusNode!.hasFocus, true);
    await show(tester, phone);
    expect(phone.hitTestable(), findsOneWidget);
    await tester.enterText(phone, '000145');
    FocusManager.instance.primaryFocus?.unfocus();
    tester.testTextInput.hide();
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(phone).controller!.text, '000145');
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing choice options remain unknown and a gap word bank remains visible',
      (tester) async {
    final test = fixture(audio: false).copyWithSections([
      ListeningSection(partNumber: 1, sectionTitle: 'Synthetic forms',
        sectionInstruction: '', fullTranscript: '', questions: [
          q(1, QuestionType.multipleChoice, 'Missing choices'),
          q(2, QuestionType.gapFill, 'Bank: [2]', ['first word', 'second word']),
        ]),
    ]);
    await tester.pumpWidget(MaterialApp(home: ListeningTestScreen(test: test)));
    await tester.pumpAndSettle();
    expect(find.text('Missing choices'), findsOneWidget);
    expect(find.text('Chưa có lựa chọn cho câu này.'), findsOneWidget);
    expect(find.byKey(const ValueKey('reference-answer-0:0')), findsNothing);
    expect(find.text('first word'), findsOneWidget);
    expect(find.text('second word'), findsOneWidget);
    expect(find.byKey(const ValueKey('reference-answer-0:1')), findsOneWidget);
    expect(find.text('Đã làm: 0/2'), findsOneWidget);
  });

  testWidgets('original failure never starts TTS; explicit source settings and full text',
      (tester) async {
    final audio = AudioFixture()..fail = true;
    final speech = SpeechFixture();
    const transcript = 'Approved synthetic sentence for this fixture only.';
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.darkTheme,
      home: ListeningTestScreen(test: fixture(), audioFactory: () => audio,
        speechFactory: () => speech, approvedMachineTranscripts: const {1: transcript}),
    ));
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Cài đặt âm thanh'));
    expect(find.text('Tốc độ'), findsOneWidget);
    expect(find.text('Giọng đọc máy'), findsNothing);
    await tap(tester, find.text('1.25x'));
    await tap(tester, find.byTooltip('Đóng cài đặt'));
    await tap(tester, find.byTooltip('Nghe bản ghi gốc'));
    expect(audio.urls, ['https://fixture.invalid/one.mp3']);
    expect(audio.resumes, 0);
    expect(speech.spoken, isEmpty);
    expect(find.text('Không phát được âm thanh gốc.'), findsOneWidget);
    expect(find.text('Thử lại'), findsOneWidget);
    await tap(tester, find.text('Chọn bản đọc máy'));
    expect(speech.spoken, isEmpty);
    await tap(tester, find.byTooltip('Cài đặt âm thanh'));
    expect(find.text('Giọng đọc máy'), findsOneWidget);
    await tap(tester, find.text('US'));
    await tap(tester, find.byTooltip('Đóng cài đặt'));
    expect(speech.spoken, isEmpty);
    await tap(tester, find.byTooltip('Nghe bản đọc máy'));
    expect(speech.spoken, [transcript]);
    expect(speech.accent, 'en-US');
    expect(speech.speed, 1.25);
    expect(find.textContaining('03:00'), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('studydeck_listening_accent'), 'en-US');
  });

  testWidgets('original retry keeps exact URL, real duration and replay identity',
      (tester) async {
    final broken = AudioFixture()..fail = true;
    final good = AudioFixture();
    var started = 0;
    var speechCalls = 0;
    await tester.pumpWidget(MaterialApp(home: ListeningTestScreen(
      test: fixture(), audioFactory: () => [broken, good][started++],
      speechFactory: () { speechCalls++; return SpeechFixture(); },
      approvedMachineTranscripts: const {1: 'Approved synthetic reading.'},
    )));
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Nghe bản ghi gốc'));
    expect(find.text('Không phát được âm thanh gốc.'), findsOneWidget);
    await tap(tester, find.text('Thử lại'));
    expect(good.urls, ['https://fixture.invalid/one.mp3']);
    expect(good.resumes, 1);
    expect(speechCalls, 0);
    expect(find.textContaining('03:00'), findsNothing);
    good.durations.add(const Duration(seconds: 20));
    good.positions.add(const Duration(seconds: 9));
    await tester.pumpAndSettle();
    expect(find.text('00:09 / 00:20'), findsOneWidget);
    await tap(tester, find.byTooltip('Tạm dừng'));
    expect(good.pauses, 1);
    await tap(tester, find.byTooltip('Nghe bản ghi gốc'));
    expect(good.resumes, 2);
    good.ends.add(null);
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Nghe bản ghi gốc'));
    expect(good.urls, ['https://fixture.invalid/one.mp3', 'https://fixture.invalid/one.mp3']);
    expect(good.seeks, isEmpty);
    expect(good.resumes, 3);
  });

  testWidgets('stale original preparation cannot play another Part or owner',
      (tester) async {
    UserScope.instance.selectForTesting('fixture-a');
    final first = AudioFixture()..pending = Completer<void>();
    final second = AudioFixture()..pending = Completer<void>();
    final players = [first, second];
    var opened = 0;
    await tester.pumpWidget(MaterialApp(home: ListeningTestScreen(
      test: fixture(), audioFactory: () => players[opened++],
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Nghe bản ghi gốc'));
    await tester.pump();
    expect(first.urls, ['https://fixture.invalid/one.mp3']);
    await tap(tester, find.byKey(const ValueKey('reference-part-1')));
    first.pending!.complete();
    await tester.pumpAndSettle();
    expect(first.resumes, 0);
    expect(first.stops, greaterThan(0));
    await tester.tap(find.byTooltip('Nghe bản ghi gốc'));
    await tester.pump();
    expect(second.urls, ['https://fixture.invalid/two.mp3']);
    UserScope.instance.selectForTesting('fixture-b');
    await tester.pump();
    second.pending!.complete();
    await tester.pumpAndSettle();
    expect(second.resumes, 0);
    expect(find.textContaining('Phiên đã đổi'), findsOneWidget);
  });

  testWidgets('unapproved transcript never becomes TTS; old timed link still reference-only',
      (tester) async {
    var speechCalls = 0;
    await tester.pumpWidget(MaterialApp(home: ListeningTestScreen(
      test: fixture(audio: false), isRealTest: true,
      speechFactory: () { speechCalls++; return SpeechFixture(); },
    )));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có âm thanh'), findsOneWidget);
    expect(find.byTooltip('Nghe bản đọc máy'), findsNothing);
    expect(find.byTooltip('Cài đặt âm thanh'), findsNothing);
    expect(find.text('Chỉ xem'), findsOneWidget);
    expect(find.text('Nộp bài'), findsNothing);
    expect(find.text('30:00'), findsNothing);
    expect(speechCalls, 0);
  });
}
