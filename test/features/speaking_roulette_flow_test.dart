import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_mock_data.dart';
import 'package:studydeck_ai/features/skills/speaking/models/speaking_model.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_practice_screen.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_roulette_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('roulette-fixture');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  for (final (width, brightness, scale) in [
    (320.0, Brightness.light, 1.0),
    (390.0, Brightness.dark, 1.0),
    (320.0, Brightness.dark, 1.5),
    (390.0, Brightness.light, 1.5),
  ]) {
    testWidgets('Roulette truthful filtering and sheets $width $brightness $scale',
        (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final capture = Platform.environment['SPEAKING_CAPTURE_DIR'];
      if (capture != null) {
        await tester.runAsync(() async {
          final font = FontLoader('BeVietnamPro');
          for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
            font.addFont(rootBundle.load(
                'assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
          }
          await font.load();
          await (FontLoader('MaterialIcons')
                ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
              .load();
        });
      }
      final key = GlobalKey();
      await tester.pumpWidget(MaterialApp(
        theme: brightness == Brightness.dark
            ? AppTheme.darkTheme
            : AppTheme.lightTheme,
        home: const SpeakingRouletteScreen(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale)),
          child: RepaintBoundary(key: key, child: child),
        ),
      ));
      await tester.pumpAndSettle();
      Future<void> shot(String name) async {
        if (capture == null) return;
        final layer = key.currentContext!.findRenderObject()
            as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await layer.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$capture/${width.toInt()}-${brightness.name}-$scale-roulette-$name.png')
              .writeAsBytesSync(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }
      final draw = find.byKey(const ValueKey('roulette-draw'));
      final practice = find.byKey(const ValueKey('roulette-practice'));
      final current = find.byKey(const ValueKey('roulette-question'));
      String question() => tester.widget<Text>(current).data!;
      expect(find.text('4 thẻ hiện có'), findsOneWidget);
      expect(find.text('0/4'), findsOneWidget);
      expect(find.text('Bốc thẻ khác'), findsOneWidget);
      expect(find.textContaining('Với AI'), findsNothing);
      expect(tester.widget<ElevatedButton>(practice).onPressed, isNotNull);
      await shot('all');
      await tap(find.text('Part 1'));
      expect(find.text('2 thẻ hiện có'), findsOneWidget);
      expect(find.text('0/2'), findsOneWidget);
      final before = question();
      await tap(draw);
      expect(question(), isNot(before));
      expect(SpeakingMockData.rouletteCards
          .where((card) => card.part == SpeakingPart.part1)
          .any((card) => card.question == question()), isTrue);
      final card = SpeakingMockData.rouletteCards
          .singleWhere((card) => card.question == question());
      await tap(find.text('Gợi ý (3)'));
      expect(find.text('Gợi ý trả lời'), findsOneWidget);
      expect(find.text(card.cuePoints.first), findsOneWidget);
      await shot('hint');
      await tap(find.byTooltip('Đóng').last);
      await tap(find.text('Từ vựng (3)'));
      expect(find.text(card.contextualVocab.first.word), findsOneWidget);
      await shot('vocabulary');
      await tap(find.text(card.contextualVocab.first.word));
      expect(find.textContaining(card.contextualVocab.first.ipa), findsOneWidget);
      expect(find.text(card.contextualVocab.first.example), findsOneWidget);
      await shot('word');
      await tap(find.byTooltip('Đóng').last);
      await tap(find.byTooltip('Đóng').last);
      await tap(find.text('Bài mẫu'));
      expect(find.text(card.sampleAnswer), findsOneWidget);
      expect(find.textContaining('Band 8'), findsNothing);
      await shot('sample');
      await tap(find.byTooltip('Đóng').last);
      for (final part in [2, 3]) {
        await tap(find.text('Part $part'));
        expect(find.text('1 thẻ trong Part $part'), findsOneWidget);
        expect(find.text('0/1'), findsOneWidget);
        expect(tester.widget<ElevatedButton>(draw).onPressed, isNull);
        expect(question(), SpeakingMockData.rouletteCards.singleWhere(
            (card) => card.part.index == part - 1).question);
        expect(find.text('PART $part'), findsOneWidget);
      }
      await shot('single');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('Roulette practice forwards the selected Part and actual question',
      (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    void handle(String name, Future<dynamic> Function(MethodCall) fn) {
      messenger.setMockMethodCallHandler(MethodChannel(name), fn);
      addTearDown(() => messenger.setMockMethodCallHandler(MethodChannel(name), null));
    }
    handle('flutter_tts', (_) async => 1);
    handle('xyz.luan/audioplayers.global', (_) async => null);
    handle('xyz.luan/audioplayers.global/events', (_) async => null);
    handle('xyz.luan/audioplayers', (call) async {
      if (call.method == 'create') {
        handle('xyz.luan/audioplayers/events/${call.arguments['playerId']}',
            (_) async => null);
      }
      return null;
    });
    handle('com.llfbandit.record/messages', (call) async {
      if (call.method == 'create') {
        handle('com.llfbandit.record/events/${call.arguments['recorderId']}',
            (_) async => null);
      }
      return null;
    });
    await tester.pumpWidget(MaterialApp(theme: AppTheme.lightTheme,
        home: const SpeakingRouletteScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Part 2'));
    await tester.pumpAndSettle();
    expect(find.text('0/1'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('roulette-practice')));
    await tester.pumpAndSettle();
    final screen = tester.widget<SpeakingPracticeScreen>(
        find.byType(SpeakingPracticeScreen));
    final card = SpeakingMockData.rouletteCards.singleWhere(
        (c) => c.part == SpeakingPart.part2);
    expect(screen.topic.partNumber, 2);
    expect(screen.topic.questions.single.part, SpeakingPart.part2);
    expect(screen.topic.questions.single.questionText, card.question);
    expect(screen.topic.questions.single.audioDurationSeconds, 120);
    expect(screen.topic.questions.single.ideaHints, card.cuePoints);
    await tester.enterText(find.byType(TextField),
        'I want to talk about a memorable place and explain why it matters.');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    final confirm = find.text('Xác nhận & xem tổng kết');
    await tester.ensureVisible(confirm);
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(find.text('Đã hoàn thành 1/1 câu'), findsOneWidget);
    final catalog = find.text('Về danh sách chủ đề');
    await tester.ensureVisible(catalog);
    await tester.pumpAndSettle();
    await tester.tap(catalog);
    await tester.pumpAndSettle();
    expect(find.text('1/1'), findsOneWidget);
    await tester.tap(find.text('Part 3'));
    await tester.pumpAndSettle();
    expect(find.text('0/1'), findsOneWidget);
    await tester.tap(find.text('Tất cả'));
    await tester.pumpAndSettle();
    expect(find.text('1/4'), findsOneWidget);
    UserScope.instance.selectForTesting('other-owner');
    await tester.pumpAndSettle();
    expect(find.text('0/4'), findsOneWidget);
    UserScope.instance.selectForTesting(null);
    await tester.pumpAndSettle();
    expect(find.text('—/4'), findsOneWidget);
    expect(find.text('0/4'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
