import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_forecast_repository.dart';
import 'package:studydeck_ai/features/skills/speaking/models/speaking_model.dart';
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
    for (final (width, scale, dark) in [
      (320.0, 1.0, false),
      (390.0, 1.0, false),
      (320.0, 1.5, false),
      (320.0, 1.5, true),
      (390.0, 1.0, true),
    ]) {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final owner = 'speaking-widget-fixture-$width-$scale-$dark';
      final otherOwner = '$owner-other';
      UserScope.instance.selectForTesting(owner);
      addTearDown(() => UserScope.instance.selectForTesting(null));
      final capture = Platform.environment['SPEAKING_CAPTURE_DIR'];
      final shotKey = GlobalKey();
      final temporary = Directory.systemTemp.createTempSync('speaking-test-');
      addTearDown(() => temporary.deleteSync(recursive: true));
      var permitted = false;
      var starts = 0;
      var stops = 0;
      var plays = 0;
      var playerStops = 0;
      var examinerStops = 0;
      var examinerSpeaks = 0;
      Completer<void>? delayedExaminer;
      Completer<void>? delayedPlayback;
      Completer<void>? delayedRecordingStart;
      String? recordedPath;
      final messenger = tester.binding.defaultBinaryMessenger;

      void handle(String channel, Future<dynamic> Function(MethodCall) fn) {
        messenger.setMockMethodCallHandler(MethodChannel(channel), fn);
        addTearDown(() =>
            messenger.setMockMethodCallHandler(MethodChannel(channel), null));
      }

      handle('flutter_tts', (call) async {
        if (call.method == 'stop') examinerStops++;
        if (call.method == 'speak') {
          examinerSpeaks++;
          final delay = delayedExaminer;
          if (delay != null) await delay.future;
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
        if (call.method == 'resume') {
          plays++;
          final delay = delayedPlayback;
          if (delay != null) await delay.future;
        }
        if (call.method == 'stop') playerStops++;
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
            final delay = delayedRecordingStart;
            if (delay != null) await delay.future;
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
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        home: const SpeakingHubScreen(),
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: RepaintBoundary(key: shotKey, child: child)),
      ));
      await tester.pumpAndSettle();

      Future<void> frame(String number) async {
        if (capture == null || scale != 1) return;
        final layer =
            shotKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final img = await layer.toImage(pixelRatio: 2);
          final png = await img.toByteData(format: ui.ImageByteFormat.png);
          File('$capture/${width.toInt()}${dark ? '-dark' : ''}-$number.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
          img.dispose();
        });
      }

      expect(find.text('2 chủ đề · 21 câu'), findsOneWidget);
      expect(find.text('44 chủ đề · 196 câu'), findsOneWidget);
      void expectReadable(Color foreground, Color background, double minimum,
          String reason) {
        final values = [foreground.computeLuminance(),
          background.computeLuminance()]..sort();
        expect((values.last + 0.05) / (values.first + 0.05),
            greaterThanOrEqualTo(minimum), reason: '$width/$scale/$dark $reason');
      }

      final cards = find.byType(CircleAvatar);
      expect(cards, findsNWidgets(4));
      expect(find.text('StudyDeck · Khởi động nói'), findsNothing);
      expect(find.text('Vòng quay chủ đề'), findsNothing);
      expect(find.text('Luyện Shadowing'), findsNothing);
      for (final avatar in tester.widgetList<CircleAvatar>(cards)) {
        final icon = avatar.child! as Icon;
        expectReadable(icon.color!, avatar.backgroundColor!, 3,
            'Speaking hub badge ${icon.icon}');
      }
      final heights = [
        for (final card in cards.evaluate())
          tester
              .getSize(find
                  .ancestor(
                      of: find.byWidget(card.widget),
                      matching: find.byType(InkWell))
                  .first)
              .height
      ];
      expect(heights.toSet(), hasLength(1));
      await frame('01-hub');
      final open = find.text('Part 1 · Luyện theo chủ đề');
      expect(open, findsOneWidget);
      await tester.ensureVisible(open);
      await tester.tap(open);
      await tester.pumpAndSettle();
      expect(find.byType(SpeakingPart1TopicsScreen), findsOneWidget);
      expect(find.text('Part 1 · Luyện theo chủ đề'), findsOneWidget);
      expect(find.text('Sao chép'), findsNothing);
      expect(find.text('44 chủ đề · Quý 3/2026'), findsOneWidget);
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
      Future<void> expectCatalogProgress(
          SpeakingTopic catalogTopic, SpeakingPart part, double value) async {
        final bar = find.byKey(
            ValueKey('speaking-topic-progress-${catalogTopic.id}-${part.name}'));
        await tester.ensureVisible(bar);
        await tester.pumpAndSettle();
        expect(
          tester.widget<LinearProgressIndicator>(find.descendant(
              of: bar, matching: find.byType(LinearProgressIndicator))).value,
          value,
        );
      }

      await expectCatalogProgress(topic, SpeakingPart.part1, 0);
      final secondQuestion = find.text(topic.questions[1].questionText);
      await tester.ensureVisible(secondQuestion);
      await tester.tap(secondQuestion);
      await tester.pumpAndSettle();
      expect(find.textContaining('Câu 2/'), findsOneWidget);
      expect(secondQuestion, findsOneWidget);
      await frame('02c-direct-question');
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
        // Apply the new scroll geometry before tapping; do not wait for
        // indefinite platform-media frame updates.
        await tester.pump(const Duration(milliseconds: 100));
        expect(button.hitTestable(), findsOneWidget,
            reason: '$width/$scale: $text must be tappable');
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      void expectMatchingAudioButtons({required bool submitted}) {
        final record = find.widgetWithText(OutlinedButton, 'Ghi âm');
        final upload = find.widgetWithText(OutlinedButton, 'Chọn tệp âm thanh');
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

      void expectListenContrast({required bool disabled}) {
        final listen = tester.widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Nghe câu hỏi'));
        final states = <WidgetState>{if (disabled) WidgetState.disabled};
        final style = listen.style!;
        expect(listen.onPressed == null, disabled);
        expectReadable(style.foregroundColor!.resolve(states)!,
            style.backgroundColor!.resolve(states)!, 4.5, 'listen text/icon');
      }

      expectListenContrast(disabled: false);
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
      final submit = find.byKey(const ValueKey('speaking-save-answer'));
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      expect(find.text('Nhận phản hồi AI'), findsNothing);
      expectListenContrast(disabled: true);
      final stop = tester.widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'Dừng ghi âm'));
      final scheme = Theme.of(tester.element(submit)).colorScheme;
      expect(stop.style!.backgroundColor!.resolve({}), scheme.errorContainer);
      expect(stop.style!.foregroundColor!.resolve({}), scheme.onErrorContainer);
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
      final progressWidget = tester.widget<LinearProgressIndicator>(progress);
      expect(progressWidget.value, 0);
      final luminances = [
        progressWidget.color!.computeLuminance(),
        progressWidget.backgroundColor!.computeLuminance(),
      ]..sort();
      expect((luminances.last + 0.05) / (luminances.first + 0.05),
          greaterThanOrEqualTo(3));
      expect(find.text('0/${topic.questions.length} câu đã xác nhận'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '   ');
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      await tester.enterText(find.byType(TextField),
          'I use a computer when I need to write reports for school. Tôi học café2.');
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      expect(find.text('Nhận phản hồi AI'), findsNothing);
      expectMatchingAudioButtons(submitted: false);
      await tester.ensureVisible(submit);
      await tester.pumpAndSettle();
      final enabledStyle = tester.widget<FilledButton>(submit).style!;
      expect(enabledStyle.backgroundColor!.resolve({}), AppColors.green);
      expect(enabledStyle.foregroundColor!.resolve({}), AppColors.ink);
      final fixedPosition = tester.getTopLeft(submit).dy;
      await tester.drag(find.byType(SingleChildScrollView).last,
          const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(submit).dy, fixedPosition);
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(submit).dy, lessThanOrEqualTo(844 - 280));
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await frame('07-answer');

      Future<void> deleteAudio() async {
        final remove = find.byTooltip('Xóa bản ghi âm');
        await tester.ensureVisible(remove);
        await tester.tap(remove);
        await tester.pumpAndSettle();
        expect(remove, findsNothing);
        await tester.ensureVisible(submit);
        await tester.pumpAndSettle();
      }

      await startRecording();
      await tester.pump(const Duration(seconds: 4));
      await press('Dừng ghi âm');
      await tester.ensureVisible(submit);
      await tester.pumpAndSettle();
      await frame('08-recorded-with-text');
      await deleteAudio();
      expect(
          find.text(
              'I use a computer when I need to write reports for school. Tôi học café2.'),
          findsOneWidget);
      expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);
      await frame('08b-text-preserved');
      await press('Xác nhận & tiếp tục');
      expect(tester.widget<LinearProgressIndicator>(progress).value,
          greaterThan(0));
      expect(find.textContaining('Câu 2/'), findsOneWidget);
      expect(hint, findsNothing);
      expect(find.byTooltip('Gợi ý'), findsOneWidget);
      expect(find.text('Nhận phản hồi AI'), findsNothing);
      expect(find.text('Câu tiếp theo'), findsNothing);
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          isEmpty);
      expect(find.text('1/${topic.questions.length} câu đã xác nhận'), findsOneWidget);
      await frame('09-next');
      // Explicitly warn before leaving a session whose answers are not durable.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Rời phiên luyện nói?'), findsOneWidget);
      await press('Tiếp tục luyện');
      expect(find.textContaining('Câu 2/'), findsOneWidget);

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

      for (var i = 1; i < topic.questions.length; i++) {
        await tester.enterText(find.byType(TextField), 'Example ${i + 1}.');
        tester.testTextInput.hide();
        await tester.pumpAndSettle();
        await press(i == topic.questions.length - 1
            ? 'Xác nhận & xem tổng kết'
            : 'Xác nhận & tiếp tục');
      }
      expect(find.text('Bạn đã hoàn thành phiên luyện nói!'), findsOneWidget);
      expect(find.text('Đã hoàn thành ${topic.questions.length}/${topic.questions.length} câu'),
          findsOneWidget);
      expect(tester.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator)).value, 1);
      await frame('09-summary-part1');
      expect(find.text('Không chấm điểm IELTS · Không đồng bộ tài khoản'), findsOneWidget);
      expect(
          find.text(
              '0 câu có âm thanh · ${topic.questions.length} câu có văn bản'),
          findsOneWidget);
      await press(topic.questions.first.questionText);
      expect(
          find.text(
              'I use a computer when I need to write reports for school. Tôi học café2.'),
          findsOneWidget);
      await frame('09a-review-preserved');
      await press('Tự đánh giá nội dung');
      // The same local observation at every viewport must count whole
      // Unicode word runs, not fragments of the learner's mixed text.
      expect(find.text('Văn bản đã nhập: 15 từ (ước lượng)'), findsOneWidget);
      expect(find.text('0/3 mục đã chọn'), findsOneWidget);
      // Preserve explicit negative choices independently of an unfinished
      // checklist; unanswered items are not recommendations or failures.
      final need = find.byKey(const ValueKey('speaking-content-no-1'));
      await tester.ensureVisible(need);
      await tester.tap(need);
      await tester.pumpAndSettle();
      await press('Về tổng kết');
      expect(find.textContaining('Tự đánh giá: đã chọn 1/3 mục'), findsOneWidget);
      expect(find.text('Bạn chọn cần luyện: Mở rộng câu trả lời bằng lý do hoặc ví dụ'),
          findsOneWidget);
      expect(find.textContaining('Bạn chọn cần luyện: Trả lời trực tiếp'), findsNothing);
      await press(topic.questions.first.questionText);
      await press('Tự đánh giá nội dung');
      expect(tester.widget<ChoiceChip>(need).selected, isTrue);
      for (final (index, positive) in [(0, true), (1, false), (2, true)]) {
        final key = find.byKey(ValueKey(
            'speaking-content-${positive ? 'yes' : 'no'}-$index'));
        await tester.ensureVisible(key);
        await tester.pumpAndSettle();
        await tester.tap(key);
        await tester.pumpAndSettle();
      }
      expect(find.text('Tự đánh giá: 2/3 mục đạt'), findsOneWidget);
      await frame('09a-content-review');
      await press('Về tổng kết');
      expect(find.textContaining('Đã tự đánh giá nội dung 1/'), findsOneWidget);
      expect(find.text('Bạn chọn cần luyện: Mở rộng câu trả lời bằng lý do hoặc ví dụ'),
          findsOneWidget);
      await press(topic.questions.first.questionText);
      expect(find.text('Tự đánh giá: 2/3 mục đạt'), findsOneWidget);
      await press('Tự đánh giá nội dung');
      final corrected = find.byKey(const ValueKey('speaking-content-yes-1'));
      await tester.ensureVisible(corrected);
      await tester.tap(corrected);
      await tester.pumpAndSettle();
      await press('Về tổng kết');
      expect(find.textContaining('Tự đánh giá 3/3'), findsOneWidget);
      expect(find.textContaining('Bạn chọn cần luyện:'), findsNothing);
      await press('Về danh sách chủ đề');
      await expectCatalogProgress(topic, SpeakingPart.part1, 1);
      await frame('09a-catalog-progress');
      await back();
      await press('Part 1 · Chủ đề cơ bản');
      expect(find.text('2 chủ đề · 21 câu hỏi'), findsOneWidget);
      expect(find.textContaining('BẮT BUỘC THI'), findsNothing);
      expect(find.textContaining('mọi phòng thi'), findsNothing);
      await frame('09b-basic-catalog');
      await first('Luyện tập');
      expect(find.byType(SpeakingPracticeScreen), findsOneWidget);
      await frame('09c-basic');
      await tester.tap(find.byTooltip('Gợi ý'));
      await tester.pumpAndSettle();
      expect(find.text('Gợi ý dàn ý A.R.E.A'), findsOneWidget);
      await frame('09d-basic-hint');
      await tester.tap(find.byTooltip('Ẩn gợi ý'));
      await tester.pumpAndSettle();
      await startRecording();
      await tester.pump(const Duration(seconds: 3));
      await press('Dừng ghi âm');
      expect(find.textContaining('Đã có bản ghi âm'), findsOneWidget);
      expect(find.text('Ghi lại'), findsOneWidget);
      expect(find.text('Thay tệp âm thanh'), findsOneWidget);
      await frame('10-basic-audio');
      final playback = find.byKey(
          const ValueKey('speaking-user-audio-playback'));
      await tester.ensureVisible(playback);
      expect(tester.getSize(playback).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(playback).height, greaterThanOrEqualTo(48));
      expect(find.byTooltip('Phát lại bản ghi âm'), findsOneWidget);
      await tester.ensureVisible(find.byIcon(Icons.play_arrow_rounded));
      await tester.tap(find.byIcon(Icons.play_arrow_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(plays, 1);
      expect(find.byTooltip('Tạm dừng bản ghi âm'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.pause_rounded));
      await tester.pumpAndSettle();
      await deleteAudio();
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      await frame('10b-audio-only-deleted');
      await startRecording();
      await tester.pump(const Duration(seconds: 4));
      await press('Dừng ghi âm');
      await tester.enterText(find.byType(TextField), 'I live near a park.');
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await deleteAudio();
      expect(find.text('I live near a park.'), findsOneWidget);
      expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);
      await frame('10c-typed-after-recording');
      await press('Xác nhận & tiếp tục');
      expect(find.textContaining('Câu 2/'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Rời phiên luyện nói?'), findsOneWidget);
      await press('Rời phiên');
      expect(find.byType(SpeakingPracticeScreen), findsNothing);
      await back();
      await press('Part 2–3 · Cue Card và thảo luận');
      expect(find.text('66 chủ đề · 293 câu Part 3'), findsOneWidget);
      expect(find.byTooltip('Sao chép chủ đề'), findsNothing);
      await frame('11-cue-list');
      final firstCueTopic = SpeakingForecastRepository.getAllTopics()
          .firstWhere((topic) => topic.partNumber == 2);
      await expectCatalogProgress(firstCueTopic, SpeakingPart.part2, 0);
      await expectCatalogProgress(firstCueTopic, SpeakingPart.part3, 0);
      await first('Xem đề');
      expect(find.byTooltip('Sao chép chủ đề'), findsOneWidget);
      expect(find.text('You should say:'), findsOneWidget);
      for (final question in firstCueTopic.questions.skip(1)) {
        expect(find.text(question.questionText), findsOneWidget);
      }
      await frame('11b-cue-detail');
      // Start the first completion through preview, not direct practice:
      // direct practice previously populated receipts before this regression.
      await press('Luyện tập từ Part 2');
      expect(find.text('Part 2 · Cue Card'), findsOneWidget);
      expect(find.text('0/${firstCueTopic.questions.length} câu đã xác nhận'),
          findsOneWidget);
      expect(find.text('You should say:'), findsOneWidget);
      expect(find.text('Nghe câu hỏi'), findsOneWidget);
      expect(find.text('Thời gian chuẩn bị'), findsOneWidget);
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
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
      expect(find.text('Thời gian chuẩn bị'), findsNothing);
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      await frame('13b-speaking');
      await press('Dừng ghi âm');
      expect(find.textContaining('Đã có bản ghi âm'), findsOneWidget);
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      expect(find.text('Xác nhận & sang Part 3'), findsOneWidget);
      expect(find.text('Ghi lại'), findsOneWidget);
      expect(find.text('Thay tệp âm thanh'), findsOneWidget);
      await press('Xác nhận & sang Part 3');
      expect(find.text('Part 3 · Thảo luận'), findsOneWidget);
      expect(find.text('Câu 1/${firstCueTopic.questions.length - 1}'), findsOneWidget);
      expect(find.text('1/${firstCueTopic.questions.length} câu đã xác nhận'),
          findsOneWidget);
      expect(find.text('Thời gian chuẩn bị'), findsNothing);
      expect(find.text('Nói · 00:00 / 00:45'), findsOneWidget);
      expect(find.byTooltip('Gợi ý'), findsOneWidget);
      expect(find.text('You should say:'), findsNothing);
      await frame('14-discussion');
      await tester.tap(find.byTooltip('Gợi ý'));
      await tester.pumpAndSettle();
      expect(find.text('Gợi ý trả lời'), findsOneWidget);
      await frame('14a-discussion-hint');
      await tester.enterText(
          find.byType(TextField), 'An example for discussion.');
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await press('Xác nhận & tiếp tục');
      expect(find.text('Câu 2/${firstCueTopic.questions.length - 1}'), findsOneWidget);
      expect(find.text('2/${firstCueTopic.questions.length} câu đã xác nhận'),
          findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          isEmpty);
      expect(find.text('Nói · 00:00 / 00:45'), findsOneWidget);
      await frame('14b-next-discussion');
      final questions = SpeakingForecastRepository.getAllTopics()
          .firstWhere((t) => t.partNumber == 2)
          .questions;
      for (var i = 2; i < questions.length; i++) {
        await tester.enterText(
            find.byType(TextField), 'Discussion example ${i + 1}.');
        tester.testTextInput.hide();
        await tester.pumpAndSettle();
        await press(i == questions.length - 1
            ? 'Xác nhận & xem tổng kết'
            : 'Xác nhận & tiếp tục');
      }
      expect(find.text('Đã hoàn thành ${questions.length}/${questions.length} câu'),
          findsOneWidget);
      expect(find.text('Part 2 · Cue Card'), findsOneWidget);
      expect(find.text('Part 3 · ${questions.length - 1} câu thảo luận'),
          findsOneWidget);
      expect(tester.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator)).value, 1);
      expect(
          find.text(
              '1 câu có âm thanh · ${questions.length - 1} câu có văn bản'),
          findsOneWidget);
      await frame('14c-full-summary');
      await press(questions.first.questionText);
      await frame('14d-review-audio');
      await tester.ensureVisible(find.byIcon(Icons.play_arrow_rounded));
      await tester.tap(find.byIcon(Icons.play_arrow_rounded));
      await tester.pump();
      expect(plays, 2);
      await press('Về tổng kết');
      await press(questions[1].questionText);
      expect(find.text('An example for discussion.'), findsOneWidget);
      await frame('14e-review-text');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await press('Về danh sách chủ đề');
      await expectCatalogProgress(firstCueTopic, SpeakingPart.part2, 1);
      await expectCatalogProgress(firstCueTopic, SpeakingPart.part3, 1);
      await frame('14f-catalog-progress');
      // A fresh owner must not inherit the first owner's completion.
      UserScope.instance.selectForTesting(otherOwner);
      await tester.pumpAndSettle();
      await expectCatalogProgress(firstCueTopic, SpeakingPart.part2, 0);
      await expectCatalogProgress(firstCueTopic, SpeakingPart.part3, 0);
      UserScope.instance.selectForTesting(owner);
      await tester.pumpAndSettle();
      await expectCatalogProgress(firstCueTopic, SpeakingPart.part2, 1);
      await expectCatalogProgress(firstCueTopic, SpeakingPart.part3, 1);
      await first('Xem đề');
      final last = SpeakingForecastRepository.getAllTopics()
          .firstWhere((t) => t.partNumber == 2)
          .questions
          .last;
      await first(last.questionText);
      expect(find.byType(SpeakingPracticeScreen), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'One example.');
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      expect(find.text('0/1 câu đã xác nhận'), findsOneWidget);
      expect(find.text('Part 3 · Thảo luận'), findsOneWidget);
      expect(find.text('Thời gian chuẩn bị'), findsNothing);
      await press('Xác nhận & xem tổng kết');
      expect(find.text('Đã hoàn thành 1/1 câu'), findsOneWidget);
      expect(find.text('Part 3 · 1 câu thảo luận'), findsOneWidget);
      expect(find.text('Part 2 · Cue Card'), findsNothing);
      expect(find.text(last.questionText), findsOneWidget);
      await frame('16-summary');
      await press(last.questionText);
      expect(find.text('One example.'), findsOneWidget);
      await press('Về tổng kết');
      await press('Về danh sách chủ đề');
      expect(find.byType(SpeakingPracticeScreen), findsNothing);
      await first('Xem đề');
      await press('Luyện tập từ Part 2');
      expect(find.byType(SpeakingPracticeScreen), findsOneWidget);
      expect(find.text('You should say:'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SpeakingPracticeScreen), findsNothing);
      expect(find.byKey(const ValueKey('speaking-part23-catalog-list')),
          findsOneWidget);

      // Recording can begin before the optional 60-second preparation ends.
      // Confirming is impossible while recording/isPicking; it is independent
      // of the recommended speaking duration, which is not a minimum.
      await first('Luyện tập');
      await press('Chuẩn bị · 01:00');
      await tester.pump(const Duration(seconds: 5));
      expect(find.text('Chuẩn bị · 00:55'), findsOneWidget);
      await startRecording();
      expect(find.text('Thời gian chuẩn bị'), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Nói · 00:03 / 02:00'), findsOneWidget);
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      await press('Dừng ghi âm');
      expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);
      expect(find.text('Ghi lại'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await press('Rời phiên');
      expect(find.byType(SpeakingPracticeScreen), findsNothing);

      // The legacy mixed route uses a single topic tagged partNumber=2, but
      // its actual prompts span the three parts. All confirmed entries must
      // be kept in the summary, including Part 1.
      final mixed = SpeakingTopic(
        id: 'mixed-speaking-fixture',
        quarter: topic.quarter,
        title: 'Phiên luyện ba phần',
        titleVi: 'Phiên luyện ba phần',
        categoryTag: topic.categoryTag,
        bandTarget: 'Nội dung tham khảo',
        partNumber: 2,
        questions: [
          topic.questions.first,
          firstCueTopic.questions.first,
          firstCueTopic.questions[1],
        ],
      );
      Navigator.of(tester.element(find.byType(Scaffold).first)).push(
        MaterialPageRoute<void>(
          builder: (_) => SpeakingPracticeScreen(topic: mixed),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Part 1 · Phỏng vấn ngắn'), findsOneWidget);
      expect(find.text('Part 1–3'), findsOneWidget);
      expect(find.text('0/3 câu đã xác nhận'), findsOneWidget);
      expect(find.text('Thời gian chuẩn bị'), findsNothing);
      await tester.enterText(find.byType(TextField), 'Short mixed answer.');
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await press('Xác nhận & sang Part 2');
      expect(find.text('Part 2 · Cue Card'), findsOneWidget);
      expect(find.text('Thời gian chuẩn bị'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Long mixed answer.');
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await press('Xác nhận & sang Part 3');
      expect(find.text('Part 3 · Thảo luận'), findsOneWidget);
      expect(find.text('Thời gian chuẩn bị'), findsNothing);
      await tester.enterText(find.byType(TextField), 'Discussion mixed answer.');
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await press('Xác nhận & xem tổng kết');
      expect(find.text('Đã hoàn thành 3/3 câu'), findsOneWidget);
      expect(find.text('Part 1 · 1 câu hỏi ngắn'), findsOneWidget);
      expect(find.text('Part 2 · Cue Card'), findsOneWidget);
      expect(find.text('Part 3 · 1 câu thảo luận'), findsOneWidget);
      expect(find.text('0 câu có âm thanh · 3 câu có văn bản'), findsOneWidget);
      await press(topic.questions.first.questionText);
      expect(find.text('Short mixed answer.'), findsOneWidget);
      await press('Về tổng kết');
      await press('Về danh sách chủ đề');

      // Native upload selection stub copies a real fixture into account-scoped
      // temporary storage. Audio playback is the mocked platform channel.
      final selected = File('${temporary.path}/selected-fixture.m4a')
        ..writeAsBytesSync([1, 2, 3]);
      final scopeTopic = SpeakingForecastRepository.getAllTopics()
          .firstWhere((t) => t.partNumber == 2);
      Navigator.of(tester.element(find.byType(Scaffold).first)).push(
        MaterialPageRoute<void>(builder: (_) => SpeakingPracticeScreen(
          topic: scopeTopic,
          initialQuestionIndex: scopeTopic.questions.length - 1,
          audioPicker: () async => (path: selected.path, name: 'selected-fixture.m4a'),
        )),
      );
      await tester.pumpAndSettle();
      await press('Chọn tệp âm thanh');
      for (var i = 0; i < 50 && find.text('selected-fixture.m4a').evaluate().isEmpty; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();
      expect(find.text('selected-fixture.m4a'), findsOneWidget);
      expect(find.text('Đã chọn tệp âm thanh · Có thể nghe lại'), findsOneWidget);
      expect(find.text('Tệp âm thanh · Chưa rõ thời lượng'), findsOneWidget);
      final audioTime = find.text('00:00 / --:--');
      expect(audioTime, findsOneWidget);
      final fixedPlayer = find.ancestor(
        of: audioTime,
        matching: find.byWidgetPredicate((widget) =>
            widget is Container &&
            widget.decoration is BoxDecoration &&
            (widget.decoration as BoxDecoration).color == const Color(0xFFF0FDF4)),
      );
      expect(fixedPlayer, findsOneWidget);
      final playerBackground =
          (tester.widget<Container>(fixedPlayer).decoration as BoxDecoration).color!;
      expectReadable(tester.widget<Text>(audioTime).style!.color!,
          playerBackground, 4.5, 'audio player elapsed time');
      final sliderTheme = tester.widget<SliderTheme>(
        find.ancestor(of: find.byType(Slider), matching: find.byType(SliderTheme))
            .first,
      ).data;
      expectReadable(sliderTheme.inactiveTrackColor!, playerBackground, 3,
          'audio player inactive track');
      expectReadable(sliderTheme.activeTrackColor!, playerBackground, 3,
          'audio player active track');
      expect(tester.widget<Slider>(find.byType(Slider)).onChanged, isNull);
      await tester.enterText(find.byType(TextField), 'Private answer from account A.');
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await press('Xác nhận & xem tổng kết');
      expect(find.text('1 câu có âm thanh · 1 câu có văn bản'), findsOneWidget);
      await press(scopeTopic.questions.last.questionText);
      expect(find.text('Private answer from account A.'), findsOneWidget);
      expect(find.text('selected-fixture.m4a'), findsOneWidget);
      final beforePlays = plays;
      final playbackGate = Completer<void>();
      delayedPlayback = playbackGate;
      await tester.ensureVisible(find.byIcon(Icons.play_arrow_rounded));
      await tester.tap(find.byIcon(Icons.play_arrow_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(plays, beforePlays + 1);
      final beforeStops = playerStops;
      UserScope.instance.selectForTesting(otherOwner);
      await tester.pumpAndSettle();
      expect(find.textContaining('Phiên luyện nói đã kết thúc.'), findsOneWidget);
      expect(find.text('Private answer from account A.'), findsNothing);
      expect(find.text('selected-fixture.m4a'), findsNothing);
      expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
      playbackGate.complete();
      delayedPlayback = null;
      await tester.pumpAndSettle();
      expect(playerStops, greaterThan(beforeStops));
      // Switching back must not resurrect the old scope's answers.
      UserScope.instance.selectForTesting(owner);
      await tester.pumpAndSettle();
      expect(find.text('Private answer from account A.'), findsNothing);
      expect(find.text('selected-fixture.m4a'), findsNothing);

      // A late examiner speak / recorder start must be stopped again after
      // revocation, not continue on behalf of the newly selected account.
      await back();
      Future<void> openScopeTopic() async {
        Navigator.of(tester.element(find.byType(Scaffold).first)).push(
          MaterialPageRoute<void>(builder: (_) => SpeakingPracticeScreen(
            topic: scopeTopic,
            initialQuestionIndex: scopeTopic.questions.length - 1,
          )),
        );
        await tester.pumpAndSettle();
      }

      final examinerGate = Completer<void>();
      delayedExaminer = examinerGate;
      final beforeSpeaks = examinerSpeaks;
      await openScopeTopic();
      expect(examinerSpeaks, greaterThan(beforeSpeaks));
      UserScope.instance.selectForTesting(otherOwner);
      await tester.pumpAndSettle();
      expect(find.textContaining('Phiên luyện nói đã kết thúc.'), findsOneWidget);
      final afterImmediateExaminerStop = examinerStops;
      examinerGate.complete();
      delayedExaminer = null;
      await tester.pumpAndSettle();
      expect(examinerStops, greaterThan(afterImmediateExaminerStop));
      await back();
      UserScope.instance.selectForTesting(owner);
      await tester.pumpAndSettle();

      await openScopeTopic();
      final recorderGate = Completer<void>();
      delayedRecordingStart = recorderGate;
      final beforeStarts = starts;
      await press('Ghi âm');
      for (var i = 0; i < 50 && starts == beforeStarts; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(starts, beforeStarts + 1);
      final beforeRecorderStop = stops;
      UserScope.instance.selectForTesting(otherOwner);
      await tester.pumpAndSettle();
      expect(find.textContaining('Phiên luyện nói đã kết thúc.'), findsOneWidget);
      recorderGate.complete();
      delayedRecordingStart = null;
      await tester.pumpAndSettle();
      expect(stops, greaterThan(beforeRecorderStop));
      expect(find.text('Dừng ghi âm'), findsNothing);

      // An invalid initial index is not a zero-length completed session.
      // It must never render a progress ratio or auto-read a missing prompt.
      await back();
      UserScope.instance.selectForTesting(owner);
      final speaksBeforeInvalid = examinerSpeaks;
      Navigator.of(tester.element(find.byType(Scaffold).first)).push(
        MaterialPageRoute<void>(
          builder: (_) => SpeakingPracticeScreen(
            topic: topic,
            initialQuestionIndex: topic.questions.length,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Chưa có câu hỏi để luyện tập.'), findsOneWidget);
      expect(find.byKey(const ValueKey('speaking-save-answer')), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(examinerSpeaks, speaksBeforeInvalid);
      await back();

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    }
  });
}
