import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_forecast_repository.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_hub_screen.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_part1_topics_screen.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_practice_screen.dart';

import 'speaking_cloud_fixture.dart';

void main() {
  useSpeakingFixture();
  // AudioPlayer caches its platform initialization Future. Keep both
  // viewports in the same fake-async zone so playback can complete.
  testWidgets(
      'Speaking at 320 and 390 dp: routes, audio retry, playback, timers and summary',
      (tester) async {
    for (final width in [320.0, 390.0]) {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      UserScope.instance.selectForTesting('speaking-widget-fixture');
      addTearDown(() => UserScope.instance.selectForTesting(null));
      final capture = Platform.environment['SPEAKING_CAPTURE_DIR'];
      final shotKey = GlobalKey();
      final temporary = Directory.systemTemp.createTempSync('speaking-test-');
      addTearDown(() => temporary.deleteSync(recursive: true));
      var permitted = false;
      var starts = 0;
      var stops = 0;
      var plays = 0;
      String? recordedPath;
      final messenger = tester.binding.defaultBinaryMessenger;

      void handle(String channel, Future<dynamic> Function(MethodCall) fn) {
        messenger.setMockMethodCallHandler(MethodChannel(channel), fn);
        addTearDown(() =>
            messenger.setMockMethodCallHandler(MethodChannel(channel), null));
      }

      handle('flutter_tts', (call) async {
        if (call.method == 'speak') {
          await messenger.handlePlatformMessage(
              'flutter_tts',
              const StandardMethodCodec()
                  .encodeMethodCall(const MethodCall('speak.onComplete')),
              null);
        }
        return 1;
      });
      handle('plugins.flutter.io/path_provider', (_) async => temporary.path);
      handle('xyz.luan/audioplayers.global', (_) async => null);
      handle('xyz.luan/audioplayers.global/events', (_) async => null);
      handle('xyz.luan/audioplayers', (call) async {
        if (call.method == 'resume') plays++;
        if (call.method == 'setSourceUrl') {
          final id = (call.arguments as Map)['playerId'];
          await messenger.handlePlatformMessage(
              'xyz.luan/audioplayers/events/$id',
              const StandardMethodCodec().encodeSuccessEnvelope(
                  {'event': 'audio.onPrepared', 'value': true}),
              null);
        }
        if (call.method == 'create') {
          final id = (call.arguments as Map)['playerId'];
          handle('xyz.luan/audioplayers/events/$id', (_) async => null);
        }
        return null;
      });
      handle('com.llfbandit.record/messages', (call) async {
        switch (call.method) {
          case 'create':
            final id = (call.arguments as Map)['recorderId'];
            handle('com.llfbandit.record/events/$id', (_) async => null);
            return null;
          case 'hasPermission':
            return permitted;
          case 'start':
            starts++;
            recordedPath = (call.arguments as Map)['path'] as String;
            return null;
          case 'stop':
            stops++;
            if (stops > 1) {
              File(recordedPath!).writeAsBytesSync([1, 2, 3]);
              return recordedPath;
            }
            return null; // No audio file; must not report a recording or score.
          default:
            return null;
        }
      });
      await tester.runAsync(() async {
        final font = FontLoader('BeVietnamPro');
        for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
          font.addFont(rootBundle
              .load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
        }
        await font.load();
        await (FontLoader('MaterialIcons')
              ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
            .load();
        await SpeakingForecastRepository.ensureLoaded();
      });
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        home: const SpeakingHubScreen(),
        builder: (_, child) => RepaintBoundary(key: shotKey, child: child),
      ));
      await tester.pumpAndSettle();

      Future<void> frame(String number) async {
        if (capture == null || width != 390) return;
        final layer =
            shotKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final img = await layer.toImage(pixelRatio: 2);
          final png = await img.toByteData(format: ui.ImageByteFormat.png);
          File('$capture/$number.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
          img.dispose();
        });
      }

      await frame('01-hub');
      final open = find.text('Part 1 · Luyện theo chủ đề');
      expect(open, findsOneWidget);
      await tester.ensureVisible(open);
      await tester.tap(open);
      await tester.pumpAndSettle();
      expect(find.byType(SpeakingPart1TopicsScreen), findsOneWidget);
      expect(find.text('Part 1 · Luyện theo chủ đề'), findsOneWidget);
      expect(find.text('Sao chép'), findsNothing);
      expect(find.text('Câu hỏi trong chủ đề'), findsNothing);
      await frame('02-catalog');
      final expand = find.text('Xem câu hỏi').first;
      await tester.ensureVisible(expand);
      await tester.tap(expand);
      await tester.pumpAndSettle();
      expect(find.text('Thu gọn'), findsOneWidget);
      expect(find.text('Câu hỏi trong chủ đề'), findsOneWidget);
      await frame('02b-expanded');
      final topic = SpeakingForecastRepository.getAllTopics()
          .firstWhere((topic) => topic.title == 'Computers / Tablets');
      final secondQuestion = find.text(topic.questions[1].questionText);
      await tester.ensureVisible(secondQuestion);
      await tester.tap(secondQuestion);
      await tester.pumpAndSettle();
      expect(find.textContaining('Câu 2/'), findsOneWidget);
      expect(secondQuestion, findsOneWidget);
      await frame('03b-direct-question');
      Navigator.of(tester.element(find.byType(SpeakingPracticeScreen))).pop();
      await tester.pumpAndSettle();
      final practice = find.text('Luyện tập').first;
      await tester.ensureVisible(practice);
      await tester.tap(practice);
      await tester.pumpAndSettle();
      expect(find.byType(SpeakingPracticeScreen), findsOneWidget);

      Future<void> press(String text) async {
        final button = find.text(text);
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      void expectMatchingAudioButtons({required bool submitted}) {
        final record = find.widgetWithText(OutlinedButton, 'Ghi âm');
        final upload = find.widgetWithText(OutlinedButton, 'Tải tệp âm thanh');
        final recordWidget = tester.widget<OutlinedButton>(record);
        final uploadWidget = tester.widget<OutlinedButton>(upload);
        final states = <WidgetState>{
          if (submitted) WidgetState.disabled,
        };
        expect(recordWidget.onPressed == null, submitted);
        expect(uploadWidget.onPressed == null, submitted);
        expect(recordWidget.style!.shape!.resolve(states),
            uploadWidget.style!.shape!.resolve(states));
        expect(
            (recordWidget.style!.shape!.resolve(states)
                    as RoundedRectangleBorder)
                .borderRadius,
            BorderRadius.circular(AppRadius.button));
        expect(recordWidget.style!.side!.resolve(states),
            uploadWidget.style!.side!.resolve(states));
        expect(tester.getSize(record).height, tester.getSize(upload).height);
        final recordTop = tester.getTopLeft(record).dy;
        final uploadTop = tester.getTopLeft(upload).dy;
        if (width == 390) {
          expect(recordTop, uploadTop);
        } else {
          // The Wrap may stack the two actions on a narrow viewport.
          expect(recordTop, lessThanOrEqualTo(uploadTop));
        }
      }

      await tester.ensureVisible(find.text('Ghi âm'));
      await tester.pumpAndSettle();
      expectMatchingAudioButtons(submitted: false);
      await frame('03-practice');
      await press('Ghi âm');
      expect(find.textContaining('Chưa có quyền micro'), findsOneWidget);
      expect(starts, 0);
      await frame('04-denied');
      permitted = true;
      Future<void> startRecording() async {
        final before = starts;
        await press('Ghi âm');
        // The scoped directory is real. Allow IO between mock channel pumps.
        for (var i = 0; i < 50 && starts == before; i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 20)));
          await tester.pump(const Duration(milliseconds: 20));
        }
        await tester.pumpAndSettle();
        expect(starts, before + 1);
        expect(find.text('Dừng ghi âm'), findsOneWidget);
      }

      await startRecording();
      expect(find.textContaining('Đang ghi âm'), findsOneWidget);
      expect(starts, 1);
      final submit = find.widgetWithText(FilledButton, 'Xác nhận trong phiên');
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      expect(find.text('Nhận phản hồi AI'), findsNothing);
      await frame('05-recording');

      await press('Dừng ghi âm');
      expect(stops, 1);
      expect(find.text('Ghi âm'), findsOneWidget);
      expect(find.text('Chưa thu được âm thanh. Hãy thử ghi lại.'),
          findsOneWidget);
      expect(find.textContaining('Đã có bản ghi âm'), findsNothing);
      await frame('06-retry');
      final hint = find.byKey(const ValueKey('speaking-part1-inline-hint'));
      expect(find.text('Gợi ý'), findsNothing);
      expect(hint, findsNothing);
      await tester.ensureVisible(find.byTooltip('Gợi ý'));
      await tester.tap(find.byTooltip('Gợi ý'));
      await tester.pumpAndSettle();
      expect(hint, findsOneWidget);
      expect(find.text('Gợi ý dàn ý A.R.E.A'), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(tester.getBottomLeft(find.text('Nghe câu hỏi')).dy,
          lessThan(tester.getTopLeft(hint).dy));
      expect(tester.getBottomLeft(hint).dy,
          lessThan(tester.getTopLeft(find.text('Ghi âm')).dy));
      await frame('06b-inline-hint');
      await tester.tap(find.byTooltip('Ẩn gợi ý'));
      await tester.pumpAndSettle();
      expect(hint, findsNothing);
      await tester.tap(find.byTooltip('Gợi ý'));
      await tester.pumpAndSettle();
      expect(hint, findsOneWidget);
      expect(find.text('Dùng mẫu ngắn'), findsNothing);
      expect(find.text('Dùng mẫu mở rộng'), findsNothing);
      expect(find.text('Câu tiếp theo'), findsNothing);
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      final progress = find.byType(LinearProgressIndicator);
      expect(tester.widget<LinearProgressIndicator>(progress).value, 0);
      await tester.enterText(find.byType(TextField), '   ');
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      await tester.enterText(find.byType(TextField),
          'I use a computer when I need to write reports for school.');
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      expect(find.text('Nhận phản hồi AI'), findsNothing);
      expectMatchingAudioButtons(submitted: false);
      await frame('07-answer');
      await press('Xác nhận trong phiên');
      expect(
          find.text('Đã xác nhận trong phiên · Không đồng bộ'), findsOneWidget);
      expect(find.text('Câu trả lời tham khảo'), findsNothing);
      expect(find.text('Nhận phản hồi AI'), findsNothing);
      expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
      expect(tester.widget<LinearProgressIndicator>(progress).value,
          greaterThan(0));
      expectMatchingAudioButtons(submitted: true);
      await frame('08-submitted');
      await press('Câu tiếp theo');
      expect(find.textContaining('Câu 2/'), findsOneWidget);
      expect(hint, findsNothing);
      expect(find.byTooltip('Gợi ý'), findsOneWidget);
      expect(find.text('Nhận phản hồi AI'), findsNothing);
      expect(find.text('Câu tiếp theo'), findsNothing);
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          isEmpty);
      await frame('09-next');

      Future<void> back() async {
        Navigator.of(tester.element(find.byType(Scaffold).first)).pop();
        await tester.pumpAndSettle();
      }

      Future<void> first(String label) async {
        final button = find.text(label).first;
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      await back();
      await back();
      await press('Part 1 · Chủ đề cơ bản');
      await first('Luyện tập');
      expect(find.byType(SpeakingPracticeScreen), findsOneWidget);
      await frame('09b-basic');
      await startRecording();
      await tester.pump(const Duration(seconds: 3));
      await press('Dừng ghi âm');
      expect(find.textContaining('Đã có bản ghi âm'), findsOneWidget);
      await frame('10-basic-audio');
      await tester.tap(find.byIcon(Icons.play_arrow_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(plays, 1);
      await tester.tap(find.byIcon(Icons.pause_rounded));
      await tester.pumpAndSettle();
      await press('Xác nhận trong phiên');
      expect(find.text('Nhận phản hồi AI'), findsNothing);
      await press('Sửa câu trả lời');
      await tester.tap(find.byTooltip('Xóa bản ghi âm'));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      await back();
      await back();
      await press('Part 2–3 · Cue Card và thảo luận');
      await frame('11-cue-list');
      await first('Luyện tập');
      expect(find.text('You should say:'), findsOneWidget);
      expect(find.text('Nghe câu hỏi'), findsOneWidget);
      await press('Nghe câu hỏi');
      await frame('12-cue');
      await press('Chuẩn bị · 01:00');
      await tester.pump(const Duration(seconds: 10));
      expect(find.text('Chuẩn bị · 00:50'), findsOneWidget);
      expect(find.text('Nói · 00:00 / 02:00'), findsOneWidget);
      await frame('13-prep');
      await tester.pump(const Duration(seconds: 50));
      expect(find.text('Đã chuẩn bị'), findsOneWidget);
      await tester.ensureVisible(find.byTooltip('Gợi ý'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Gợi ý'));
      await tester.pumpAndSettle();
      expect(find.text('Gợi ý trả lời'), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      await startRecording();
      await tester.pump(const Duration(seconds: 12));
      expect(find.text('Nói · 00:12 / 02:00'), findsOneWidget);
      await frame('13b-speaking');
      await press('Dừng ghi âm');
      expect(find.textContaining('Đã có bản ghi âm'), findsOneWidget);
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await press('Xác nhận trong phiên');
      await press('Câu tiếp theo');
      expect(find.text('Nói · 00:00 / 00:45'), findsOneWidget);
      expect(find.byTooltip('Gợi ý'), findsOneWidget);
      expect(find.text('You should say:'), findsNothing);
      await frame('14-discussion');
      await tester.enterText(
          find.byType(TextField), 'An example for discussion.');
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await press('Xác nhận trong phiên');
      await press('Câu tiếp theo');
      expect(find.textContaining('Câu 3/'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          isEmpty);
      expect(find.text('Nói · 00:00 / 00:45'), findsOneWidget);
      await frame('14b-next-discussion');
      await back();
      await first('Chi tiết');
      final last = SpeakingForecastRepository.getAllTopics()
          .firstWhere((t) => t.partNumber == 2)
          .questions
          .last;
      await first(last.questionText);
      expect(find.byType(SpeakingPracticeScreen), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'One example.');
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await press('Xác nhận trong phiên');
      await frame('15-last');
      await press('Hoàn thành bài luyện nói');
      expect(find.text('Đã xác nhận 1/1 câu'), findsOneWidget);
      expect(find.text(last.questionText), findsOneWidget);
      await frame('16-summary');
      await press('Xem lại câu cuối');
      await press('Hoàn thành bài luyện nói');
      await press('Về danh sách chủ đề');
      expect(find.byType(SpeakingPracticeScreen), findsNothing);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    }
  });
}
