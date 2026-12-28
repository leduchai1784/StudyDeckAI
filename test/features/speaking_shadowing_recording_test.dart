import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/core/storage/user_scoped_storage.dart';
import 'package:studydeck_ai/features/skills/speaking/services/shadowing_completion_store.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_error.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_gateway.dart';
import 'package:studydeck_ai/features/ai_tutor/services/gemini_ai_tutor_service.dart';
import 'package:studydeck_ai/features/skills/speaking/models/speaking_shadowing_model.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_shadowing_data.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_hub_screen.dart';
import 'package:studydeck_ai/features/skills/speaking/data/studydeck_shadowing_audio_data.dart';

import 'package:studydeck_ai/features/skills/speaking/screens/speaking_roulette_screen.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_shadowing_library_screen.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_shadowing_screen.dart';
import 'package:studydeck_ai/features/skills/speaking/services/shadowing_audio_pilot.dart';

import 'package:studydeck_ai/shared/widgets/app_back_button.dart';

import '../fixtures/shadowing_audio_fixture.dart';

// Archived exercises are injected only into this regression fixture.
SpeakingShadowingLibraryScreen _archivedShadowing() => const SpeakingShadowingLibraryScreen(
  archivedFixtureExercises: [...SpeakingShadowingData.allExercises, ...StudyDeckShadowingAudioData.exercises],
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('fixture');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));
  for (final width in [320.0, 390.0]) {
    for (final brightness in Brightness.values) {
      testWidgets('Roulette and Shadowing catalog contrast $width $brightness',
          (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final theme = brightness == Brightness.dark
            ? AppTheme.darkTheme : AppTheme.lightTheme;
        void readable(Color foreground, Color background, double minimum) {
          final values = [foreground.computeLuminance(), background.computeLuminance()]..sort();
          expect((values.last + 0.05) / (values.first + 0.05),
              greaterThanOrEqualTo(minimum));
        }
        Color backgroundOf(Finder target) {
          final boxes = tester.widgetList<Container>(find.ancestor(
              of: target, matching: find.byType(Container)));
          return boxes.map((box) => box.color ??
              (box.decoration is BoxDecoration
                  ? (box.decoration as BoxDecoration).color : null))
              .whereType<Color>().first;
        }
        void textReadable(Finder target, Color background) {
          readable(tester.widget<Text>(target).style!.color!, background, 4.5);
        }
        void buttonReadable(Finder label) {
          final button = find.ancestor(of: label, matching: find.byType(ElevatedButton));
          final style = tester.widget<ElevatedButton>(button).style!;
          final bg = style.backgroundColor!.resolve({})!;
          final actual = tester.widget<RichText>(find.descendant(of: label,
              matching: find.byType(RichText))).text.style!.color!;
          readable(actual, bg, 4.5);
          readable(style.foregroundColor!.resolve({})!, bg, 3);
        }
        await tester.pumpWidget(MaterialApp(theme: theme,
            home: const SpeakingRouletteScreen()));
        await tester.pumpAndSettle();
        buttonReadable(find.text('Bốc thẻ khác'));
        buttonReadable(find.text('Luyện trả lời'));
        for (final part in ['Part 1', 'Part 2', 'Part 3']) {
          final tab = find.text(part);
          await tester.ensureVisible(tab);
          await tester.tap(tab);
          await tester.pumpAndSettle();
          textReadable(tab, backgroundOf(tab));
          final badge = find.text('PART ${part.substring(5)}');
          textReadable(badge, backgroundOf(badge));
          for (final chip in tester.widgetList<ActionChip>(find.byType(ActionChip))) {
            final text = chip.label as Text;
            if (chip.backgroundColor != null) {
              readable(text.style!.color!, chip.backgroundColor!, 4.5);
            }
          }
        }
        await tester.pumpWidget(MaterialApp(theme: theme,
            home: _archivedShadowing()));
        await tester.pumpAndSettle();
        final selected = find.byWidgetPredicate((w) =>
            w is ChoiceChip && w.selected);
        var chip = tester.widget<ChoiceChip>(selected);
        readable(chip.labelStyle!.color!, chip.selectedColor!, 4.5);
        buttonReadable(find.text('Bắt đầu').first);
        final filter = find.text('Hội thoại đời sống');
        await tester.ensureVisible(filter);
        await tester.tap(filter);
        await tester.pumpAndSettle();
        chip = tester.widget<ChoiceChip>(selected);
        readable(chip.labelStyle!.color!, chip.selectedColor!, 4.5);
        final category = find.text('HỘI THOẠI').first;
        textReadable(category, backgroundOf(category));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
  for (final width in [320.0, 390.0]) {
    testWidgets('Shadowing catalog counts and large text $width', (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: width == 320 ? AppTheme.darkTheme : AppTheme.lightTheme,
        home: _archivedShadowing(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('7 bài tập · 21 câu'), findsOneWidget);
      expect(find.textContaining('Band 8'), findsNothing);
      await tester.tap(find.text('IELTS Speaking'));
      await tester.pumpAndSettle();
      expect(find.text('3 bài tập · 9 câu'), findsOneWidget);
      await tester.tap(find.text('Hội thoại đời sống'));
      await tester.pumpAndSettle();
      expect(find.text('2 bài tập · 6 câu'), findsOneWidget);
      await tester.tap(find.text('StudyDeck'));
      await tester.pumpAndSettle();
      expect(find.text('2 bài tập · 6 câu'), findsOneWidget);
      expect(find.text('Campus study routine'), findsOneWidget);
      expect(find.text('Community garden'), findsOneWidget);
      expect(find.textContaining('Band 8'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
  test(
    'Audio bytes and reference reach only mock transport, no text fallback',
    () async {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final bytes = [0, 0, 0, 20, 102, 116, 121, 112, 77, 52, 65, 32];
      final file = File('${dir.path}/fixture.m4a')..writeAsBytesSync(bytes);
      final calls = <String>[];
      final service = GeminiAiTutorService.forTesting(
        AiGateway.forTesting(
          userId: () => 'fixture',
          transport: (op, data) async {
            calls.add(op);
            expect(data, {
              'reference': 'Hello',
              'media': base64Encode(bytes),
              'extension': 'm4a',
            });
            return const AiGatewayReply(422, {});
          },
        ),
      );
      final rejected = throwsA(
        isA<AiException>().having(
          (e) => e.code,
          'code',
          AiErrorCode.insufficientContext,
        ),
      );
      await expectLater(
        service.evaluateSpeaking(question: 'Why?', text: 'Text only'),
        rejected,
      );
      await expectLater(
        service.evaluateShadowingAudio(
          audioFilePath: file.path,
          sentence: const ShadowingSentence(
            id: 'one',
            englishText: 'Hello',
            vietnameseTranslation: 'Xin chào',
            phonetic: '',
            stressWords: [],
          ),
        ),
        rejected,
      );
      expect(calls, ['shadowing']);
    },
  );
  testWidgets(
    'Hub to Shadowing: local evidence, retries, Back and session isolation',
    (tester) async {
      for (final width in [320.0, 390.0]) {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final temporary = Directory.systemTemp.createTempSync();
        addTearDown(() => temporary.deleteSync(recursive: true));
        UserScope.instance.selectForTesting('fixture');
        var starts = 0;
        var plays = 0;
        var mode = 'missing';
        final capability = ValueNotifier(ShadowingAudioPilot.disabled());
        addTearDown(capability.dispose);
        final sent = <ShadowingRequest>[];
        final release = Completer<void>();
        final pilot = ShadowingAudioPilot.fixture((request) async {
          sent.add(request);
          final body = fixtureReview(request);
          if (mode == 'silence') body['speech'] = false;
          if (mode == 'pending') await release.future;
          return (status: mode == 'quota' ? 429 : 200, body: body);
        });
        var path = '';
        final delayedDuration = Completer<int>();
        var waiting = false;
        final lateStart = Completer<void>();
        final capture = Platform.environment['SPEAKING_CAPTURE_DIR'];
        final key = GlobalKey();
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
        final messenger = tester.binding.defaultBinaryMessenger;
        void handle(String channel, Future<dynamic> Function(MethodCall) fn) {
          messenger.setMockMethodCallHandler(MethodChannel(channel), fn);
          addTearDown(
            () => messenger.setMockMethodCallHandler(
              MethodChannel(channel),
              null,
            ),
          );
        }

        var missingVoice = false;
        var speakCalls = 0;
        handle('flutter_tts', (call) async {
          if (call.method == 'isLanguageAvailable') return !missingVoice;
          if (call.method == 'speak') speakCalls++;
          return 1;
        });
        handle('plugins.flutter.io/path_provider', (_) async => temporary.path);
        handle('xyz.luan/audioplayers.global', (_) async => null);
        handle('xyz.luan/audioplayers.global/events', (_) async => null);
        handle('xyz.luan/audioplayers', (call) async {
          if (call.method == 'resume') plays++;
          if (call.method == 'getDuration') {
            if (mode == 'late') {
              waiting = true;
              return delayedDuration.future;
            }
            return mode == 'short' ? 1499 : 2000;
          }
          if (call.method == 'setSourceUrl') {
            if (mode == 'unplayable') {
              throw PlatformException(code: 'bad_format');
            }
            final id = call.arguments['playerId'];
            await messenger.handlePlatformMessage(
                'xyz.luan/audioplayers/events/$id',
                const StandardMethodCodec().encodeSuccessEnvelope(
                    {'event': 'audio.onPrepared', 'value': true}),
                null);
          }
          if (call.method == 'create') {
            handle(
              'xyz.luan/audioplayers/events/${call.arguments['playerId']}',
              (_) async => null,
            );
          }
          return null;
        });
        handle('com.llfbandit.record/messages', (call) async {
          if (call.method == 'create') {
            handle(
              'com.llfbandit.record/events/${call.arguments['recorderId']}',
              (_) async => null,
            );
          }
          if (call.method == 'hasPermission') return true;
          if (call.method == 'stop') {
            if (mode == 'failed') throw PlatformException(code: 'stop_failed');
            if (mode != 'missing') {
              // Container marker only. Decoder status and duration are mocked.
              File(path).writeAsBytesSync(mode == 'empty'
                  ? []
                  : ['fixture', 'silence', 'quota', 'pending'].contains(mode)
                      ? fixtureContainer(marker: starts)
                      : [0, 0, 0, 20, 102, 116, 121, 112]);
            }
            return path;
          }
          if (call.method == 'start') {
            starts++;
            path = call.arguments['path'] as String;
            if (starts == 3) await lateStart.future;
            expect(call.arguments['path'], endsWith('.m4a'));
            expect(call.arguments['encoder'], 'aacLc');
            if (starts == 1) throw PlatformException(code: 'mic_busy');
          }
          return null;
        });
        await tester.pumpWidget(
          MaterialApp(
            theme: width == 320 ? AppTheme.darkTheme : AppTheme.lightTheme,
            home: SpeakingHubScreen(archivedShadowingFixture: (_) => _archivedShadowing()),
            builder: (_, child) => ValueListenableBuilder(
              valueListenable: capability,
              builder: (_, adapter, route) => ShadowingPilotFixture(
                  pilot: adapter,
                  child: RepaintBoundary(key: key, child: route)),
              child: child,
            ),
          ),
        );
        await tester.pumpAndSettle();
        Future<void> snapshot(String name) async {
          if (capture != null) {
            await tester.pump(const Duration(milliseconds: 300));
            final layer =
                key.currentContext!.findRenderObject() as RenderRepaintBoundary;
            await tester.runAsync(() async {
              final image = await layer.toImage(pixelRatio: 2);
              final data =
                  await image.toByteData(format: ui.ImageByteFormat.png);
              File('$capture/${width.toInt()}-shadowing-$name-fixture.png')
                  .writeAsBytesSync(data!.buffer.asUint8List());
              image.dispose();
            });
          }
        }

        for (final target in [
          find.text('Luyện Shadowing'),
          find.text('Bắt đầu').first,
        ]) {
          await tester.ensureVisible(target);
          await tester.tap(target);
          await tester.pumpAndSettle();
          if (find.byType(SpeakingShadowingLibraryScreen).evaluate().isNotEmpty) {
            await snapshot('catalog');
          }
        }
        await snapshot('practice');
        final mic = find.byIcon(Icons.mic_rounded).last;
        final micBox = tester.widgetList<Container>(find.ancestor(of: mic,
            matching: find.byType(Container))).firstWhere((box) =>
                box.decoration is BoxDecoration &&
                (box.decoration as BoxDecoration).shape == BoxShape.circle);
        final micBackground = (micBox.decoration as BoxDecoration).color!;
        final micLuminances = [micBackground.computeLuminance(),
            tester.widget<Icon>(mic).color!.computeLuminance()]..sort();
        expect((micLuminances.last + 0.05) / (micLuminances.first + 0.05),
            greaterThanOrEqualTo(3));
        final next = find.text('Câu tiếp theo');
        final nextButton = tester.widget<ElevatedButton>(find.ancestor(
            of: next, matching: find.byType(ElevatedButton)));
        final states = nextButton.onPressed == null ? {WidgetState.disabled} : <WidgetState>{};
        final nextStyle = nextButton.style!;
        final nextTheme = Theme.of(tester.element(next)).elevatedButtonTheme.style!;
        final nextBackground = nextStyle.backgroundColor!.resolve(states) ??
            nextTheme.backgroundColor!.resolve(states)!;
        final nextForeground = nextStyle.foregroundColor!.resolve(states) ??
            nextTheme.foregroundColor!.resolve(states)!;
        final values = [nextBackground.computeLuminance(), nextForeground.computeLuminance()]..sort();
        expect((values.last + 0.05) / (values.first + 0.05),
            greaterThanOrEqualTo(4.5));
        Future<void> start(int count) async {
          await tester.ensureVisible(mic);
          await tester.tap(mic);
          await tester.pump();
          for (var i = 0; i < 50 && starts < count; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)),
            );
            await tester.pump();
          }
          expect(starts, count);
          await tester.pump(const Duration(seconds: 1));
        }

        final recordingProgress = find.byKey(
            const ValueKey('shadowing-recording-progress'));
        expect(tester.widget<LinearProgressIndicator>(recordingProgress).value, 0);
        await tester.ensureVisible(find.byTooltip('Cài đặt giọng đọc'));
        await tester.tap(find.byTooltip('Cài đặt giọng đọc'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Anh (UK)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('0.75x'));
        await tester.pumpAndSettle();
        await snapshot('settings');
        await tester.tap(find.byTooltip('Đóng'));
        await tester.pumpAndSettle();
        expect(find.textContaining('UK · 0.75x'), findsOneWidget);
        missingVoice = true;
        final speechBefore = speakCalls;
        await tester.ensureVisible(find.text('Nghe lại câu mẫu'));
        await tester.tap(find.text('Nghe lại câu mẫu'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Thiết bị chưa có giọng đã chọn'), findsOneWidget);
        expect(speakCalls, speechBefore,
            reason: 'Do not silently fall back to another accent');
        missingVoice = false;
        await tester.tap(find.text('Nghe lại câu mẫu'));
        await tester.pumpAndSettle();
        expect(speakCalls, speechBefore + 1);
        expect(find.textContaining('Thiết bị chưa có giọng đã chọn'), findsNothing);
        expect(find.textContaining('Không chấm điểm IELTS'), findsOneWidget);
        expect(find.text('Câu tiếp theo'), findsOneWidget,
            reason: 'Navigation must not require an AI score');
        await start(1);
        expect(find.textContaining('Đang lắng nghe'), findsNothing);
        expect(find.textContaining('Không thể bắt đầu ghi âm'), findsOneWidget);
        expect(find.textContaining('Phát âm:'), findsNothing);

        await snapshot('mic-error');
        await tester.pumpAndSettle();
        await start(2);
        expect(find.textContaining('Không thể bắt đầu ghi âm'), findsNothing);
        expect(find.text('00:01'), findsOneWidget);
        expect(find.textContaining('Đang lắng nghe'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.stop_rounded).last);
        await tester.pumpAndSettle();
        await start(3);
        await tester.tap(mic);
        await tester.pump();
        expect(starts, 3);
        await tester.tap(find.byType(AppBackButton));
        await tester.pumpAndSettle();
        lateStart.completeError(PlatformException(code: 'mic_closed'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Bắt đầu'), findsWidgets);
        expect(find.textContaining('Không thể bắt đầu ghi âm'), findsNothing);
        Future<void> tapText(String label) async {
          final target = find.text(label).first;
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          await tester.tap(target);
          await tester.pumpAndSettle();
        }

        Future<void> record(String result) async {
          mode = result;
          await start(starts + 1);
          await tester.pump(const Duration(seconds: 2));
          await tester.tap(find.byIcon(Icons.stop_rounded).last);
          if (mode == 'unplayable') {
            await tester.pump();
            await tester.pump(const Duration(seconds: 45));
          }
          await tester.pumpAndSettle();
        }

        Future<void> finish(int expected) async {
          await tapText('Câu tiếp theo');
          await tapText('Câu tiếp theo');
          await tapText('Hoàn tất bài luyện');
          expect(find.textContaining('$expected/3 câu có bản ghi'),
              findsOneWidget);
          expect(find.textContaining('90%'), findsNothing);
          expect(find.textContaining('xuất sắc'), findsNothing);
          expect(
              find.textContaining('Không chấm điểm phát âm'), findsOneWidget);
        }

        await tapText('Bắt đầu');
        expect(find.text('Thử nhận xét cục bộ'), findsNothing);
        await finish(0);
        expect(find.textContaining('Chưa có bản ghi hợp lệ'), findsOneWidget);
        await snapshot('empty');
        await tapText('Luyện lại từ đầu');
        for (final failure in [
          'failed',
          'missing',
          'empty',
          'short',
          'unplayable'
        ]) {
          await record(failure);
          expect(find.text('Nghe lại bản ghi'), findsNothing, reason: failure);
        }
        await finish(0);
        await tapText('Luyện lại từ đầu');
        await record('valid');
        expect(tester.widget<LinearProgressIndicator>(recordingProgress).value, closeTo(1/3, 0.001));
        expect(find.text('Thử nhận xét cục bộ'), findsNothing);
        expect(sent, isEmpty);
        await tester.ensureVisible(find.text('Nghe lại bản ghi'));
        await tester.tap(find.text('Nghe lại bản ghi'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('Dừng nghe'));
        await tester.pumpAndSettle();
        expect(plays, 1);
        await tapText('Tự đối chiếu bản ghi');
        expect(find.text('0/3 mục đã chọn'), findsOneWidget);
        Future<void> selfReview() async {
          for (final (index, achieved) in [(0, true), (1, false), (2, true)]) {
            final key = find.byKey(ValueKey('shadowing-self-$index-$achieved'));
            await tester.ensureVisible(key);
            await tester.pumpAndSettle();
            await tester.tap(key);
            await tester.pumpAndSettle();
          }
          expect(find.text('Tự đối chiếu: 2/3 mục đạt'), findsOneWidget);
        }
        await selfReview();
        await snapshot('self-review');
        await tapText('Luyện lại câu này');
        await record('valid');
        expect(find.text('Tự đối chiếu: 2/3 mục đạt'), findsNothing);
        await tapText('Tự đối chiếu bản ghi');
        expect(find.text('0/3 mục đã chọn'), findsOneWidget);
        await selfReview();
        await record('empty');
        expect(find.text('Tự đối chiếu: 2/3 mục đạt'), findsOneWidget);
        expect(find.text('Nghe lại bản ghi'), findsOneWidget);
        await finish(1);
        expect(find.text('Đã tự đối chiếu 1/1 bản ghi.'), findsOneWidget);
        await snapshot('partial');
        final review = find.byKey(const ValueKey('shadowing-review-0'));
        await tester.ensureVisible(review);
        await tester.tap(review);
        await tester.pumpAndSettle();
        expect(find.text('Tổng kết Shadowing'), findsNothing);
        expect(find.text('Tự đối chiếu: 2/3 mục đạt'), findsOneWidget);
        expect(find.text('Nghe lại bản ghi'), findsOneWidget);
        expect(tester.widget<LinearProgressIndicator>(recordingProgress).value,
            closeTo(1 / 3, 0.001));
        await finish(1);
        await tapText('Luyện lại từ đầu');
        await finish(0);
        await tapText('Luyện lại từ đầu');
        await record('valid');
        File(path).deleteSync();
        await finish(0);
        await tapText('Luyện lại từ đầu');
        await record('valid');
        await tapText('Câu tiếp theo');
        await record('valid');
        await tapText('Câu tiếp theo');
        await record('valid');
        await tapText('Hoàn tất bài luyện');
        expect(find.textContaining('3/3 câu có bản ghi'), findsOneWidget);
        expect(find.textContaining('xuất sắc'), findsNothing);
        final store = ShadowingCompletionStore();
        final before = await tester.runAsync(() => store.readCompletedSentenceCount());
        expect(before, width == 320 ? 0 : 3);
        if (width == 320) {
          final storage = UserScopedStorage();
          final old = await tester.runAsync(() => storage.run(() async =>
              (await storage.open()).getString(ShadowingCompletionStore.storageKey)));
          await tester.runAsync(() => storage.run(() async =>
              (await storage.open()).setString(ShadowingCompletionStore.storageKey, 'bad-fixture')));
          await tapText('Hoàn tất');
          expect(find.textContaining('Chưa lưu được tiến độ trên thiết bị'), findsOneWidget);
          expect(find.textContaining('3/3 câu có bản ghi'), findsOneWidget);
          expect(find.text('Hoàn tất chỉ trong phiên'), findsOneWidget);
          await snapshot('save-failure');
          await tester.runAsync(() => storage.run(() async {
            final prefs = await storage.open();
            if (old == null) {
              await prefs.remove(ShadowingCompletionStore.storageKey);
            } else {
              await prefs.setString(ShadowingCompletionStore.storageKey, old);
            }
          }));
        }
        await tapText('Hoàn tất');
        expect(find.text('Tổng kết Shadowing'), findsNothing);
        expect(await tester.runAsync(() => store.readCompletedSentenceCount()), 3);
        final firstExercise = SpeakingShadowingData.allExercises.first;
        final bar = find.byKey(ValueKey('shadowing-exercise-progress-${firstExercise.id}'));
        await tester.ensureVisible(bar);
        await tester.pumpAndSettle();
        expect(tester.widget<LinearProgressIndicator>(find.descendant(
            of: bar, matching: find.byType(LinearProgressIndicator))).value, 1);
        await snapshot('saved-progress');
        await tapText('Bắt đầu');
        await record('valid');
        await finish(1);
        UserScope.instance.selectForTesting('another');
        await tester.pumpAndSettle();
        expect(find.textContaining('1/3 câu có bản ghi'), findsNothing);
        expect(await tester.runAsync(() => ShadowingCompletionStore().readCompletedSentenceCount()), 0);
        await tapText('Đóng');
        await tester.tap(find.byType(AppBackButton));
        await tester.pumpAndSettle();
        await tapText('Bắt đầu');
        await record('fixture');
        expect(find.text('Thử nhận xét cục bộ'), findsNothing);
        capability.value = pilot;
        await tester.pumpAndSettle();
        await record('fixture');
        await tapText('Thử nhận xét cục bộ');
        File(path).writeAsBytesSync(fixtureContainer(marker: 250));
        await tapText('Đồng ý lượt này');
        expect(sent, isEmpty);
        expect(find.textContaining('Chưa đủ căn cứ'), findsOneWidget);
        await record('fixture');
        await tapText('Thử nhận xét cục bộ');
        expect(find.textContaining('Không gửi ra mạng'), findsOneWidget);
        await snapshot('pilot-consent');
        await tapText('Hủy');
        expect(sent, isEmpty);
        await tapText('Thử nhận xét cục bộ');
        await tapText('Đồng ý lượt này');
        expect(sent.single.audio, File(path).readAsBytesSync());
        expect(find.text('Thử nhận xét cục bộ'), findsNothing);
        for (final criterion in ShadowingCriterion.values) {
          expect(find.textContaining(criterion.label), findsOneWidget);
        }
        expect(find.textContaining('Không phải điểm IELTS'), findsOneWidget);
        expect(find.textContaining('Âm cuối chưa rõ'), findsOneWidget);
        await tester.ensureVisible(find.textContaining('Nhận xét mô phỏng'));
        await tester.pumpAndSettle();
        await snapshot('pilot-review');
        for (final response in ['silence', 'quota']) {
          await record(response);
          expect(find.textContaining('Nhận xét mô phỏng'), findsNothing);
          await tapText('Thử nhận xét cục bộ');
          await tapText('Đồng ý lượt này');
          expect(
              find.textContaining(
                  response == 'quota' ? 'Đã hết lượt thử' : 'Chưa đủ căn cứ'),
              findsOneWidget);
          expect(find.textContaining('Độ khớp lời mẫu'), findsNothing);
        }
        await record('pending');
        await tapText('Thử nhận xét cục bộ');
        await tapText('Đồng ý lượt này');
        expect(sent, hasLength(4));
        UserScope.instance.selectForTesting('switched');
        await tester.pumpAndSettle();
        release.complete();
        await tester.pumpAndSettle();
        expect(find.textContaining('Nhận xét mô phỏng'), findsNothing);
        expect(find.text('Phiên luyện đã kết thúc'), findsOneWidget);
        await tester.tap(find.byType(AppBackButton));
        await tester.pumpAndSettle();
        await tapText('Bắt đầu');
        await record('late');
        expect(waiting, isTrue);
        UserScope.instance.selectForTesting('fixture');
        await tester.pumpAndSettle();
        delayedDuration.complete(2000);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Phiên luyện đã kết thúc'), findsOneWidget);
        expect(find.text('Nghe lại bản ghi'), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
    },
  );
}
