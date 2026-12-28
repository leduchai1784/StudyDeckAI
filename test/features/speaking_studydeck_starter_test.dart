import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/speaking/data/studydeck_speaking_starter_data.dart';
import 'package:studydeck_ai/features/skills/speaking/data/speaking_forecast_repository.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_hub_screen.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_practice_screen.dart';
import 'package:studydeck_ai/features/skills/speaking/services/shadowing_reference_audio.dart';
import 'package:studydeck_ai/features/skills/speaking/services/speaking_completion_store.dart';

import 'speaking_cloud_fixture.dart';
import '../fixtures/archived_speaking_asset_bundle.dart';

class _ReferenceFixture implements ShadowingReferenceAudio {
  final ends = StreamController<void>.broadcast(sync: true);
  final assets = <String>[];
  final bool failPrepare;
  final Completer<void>? pendingResume;
  var resumed = 0;
  var stopped = 0;
  _ReferenceFixture({this.failPrepare = false, this.pendingResume});
  @override
  Stream<void> get completed => ends.stream;
  @override
  Future<void> prepare(String asset) async {
    assets.add(asset);
    if (failPrepare) throw StateError('fixture reference failed');
  }
  @override
  Future<void> resume() async {
    resumed++;
    await pendingResume?.future;
  }
  @override
  Future<void> stop() async { stopped++; }
  @override
  Future<void> dispose() async {}
}

void main() {
  useSpeakingFixture();
  setUp(installArchivedSpeakingAssetFixture);
  const topic = StudyDeckSpeakingStarterData.topic;

  test('three archived US question clips match exact source bytes and text', () async {
    final manifest = jsonDecode(File('assets/audio/speaking_sd_starter_v1_manifest.json').readAsStringSync()) as Map<String, dynamic>;
    expect(manifest['schema'], 1);
    expect(manifest['topic_id'], topic.id);
    expect(manifest['voice_label'], 'Giọng tổng hợp Mỹ (StudyDeck)');
    final clips = (manifest['clips'] as List).cast<Map<String, dynamic>>();
    final byId = {for (final clip in clips) clip['prompt_id'] as String: clip};
    expect(clips.length, 3);
    expect(byId.length, 3);
    for (final q in topic.questions) {
      final clip = byId[q.id]!;
      final asset = StudyDeckSpeakingStarterData.assetFor(topic, q)!;
      final digest = StudyDeckSpeakingStarterData.audioSha256[q.id]!;
      expect(clip['asset'], 'assets/$asset');
      expect(clip['text_sha256'], sha256.convert(utf8.encode(q.questionText)).toString());
      expect(clip['audio_sha256'], digest);
      expect(clip['voice'], 'slt');
      expect(clip['duration_seconds'], greaterThan(1));
      expect((await File('assets/$asset').readAsBytes()).length, clip['bytes']);
      await verifyBundledSpeakingReference(asset, digest);
    }
  });

  testWidgets('starter direct entry, verified question audio, typed review and isolated progress at 320/390',
      (tester) async {
    for (final (width, dark) in [(320.0, false), (390.0, true)]) {
      UserScope.instance.selectForTesting('starter-fixture-${width.toInt()}');
      addTearDown(() => UserScope.instance.selectForTesting(null));
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      final messenger = tester.binding.defaultBinaryMessenger;
      int ttsCalls = 0;
      void handle(String channel, Future<dynamic> Function(MethodCall) fn) {
        messenger.setMockMethodCallHandler(MethodChannel(channel), fn);
        addTearDown(() => messenger.setMockMethodCallHandler(MethodChannel(channel), null));
      }
      handle('flutter_tts', (_) async { ttsCalls++; return 1; });
      handle('xyz.luan/audioplayers.global', (_) async => null);
      handle('xyz.luan/audioplayers.global/events', (_) async => null);
      handle('xyz.luan/audioplayers', (call) async {
        if (call.method == 'create') {
          handle('xyz.luan/audioplayers/events/${call.arguments['playerId']}', (_) async => null);
        }
        return null;
      });
      handle('com.llfbandit.record/messages', (call) async {
        if (call.method == 'create') {
          handle('com.llfbandit.record/events/${call.arguments['recorderId']}', (_) async => null);
        }
        return null;
      });
      final capture = Platform.environment['SPEAKING_CAPTURE_DIR'];
      final captureKey = GlobalKey();
      if (capture != null) {
        await tester.runAsync(() async {
          final font = FontLoader('BeVietnamPro');
          for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
            font.addFont(rootBundle.load('assets/fonts/be_vietnam_pro/BeVietnamPro-$weight.ttf'));
          }
          await font.load();
          await (FontLoader('MaterialIcons')
              ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
        });
      }
      Future<void> show(Widget widget) async {
        await tester.pumpWidget(MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: RepaintBoundary(key: captureKey, child: child!),
          ),
          home: widget,
        ));
        await tester.pumpAndSettle();
      }
      Future<void> snapshot(String name) async {
        if (capture == null) return;
        final boundary = captureKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$capture/${width.toInt()}-starter-$name.png')
              .writeAsBytesSync(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
      Future<void> waitUntil(bool Function() condition) async {
        for (var i = 0; i < 90 && !condition(); i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(condition(), isTrue);
      }
      Future<void> tap(String label, {bool settle = true}) async {
        final button = find.text(label);
        await tester.ensureVisible(button);
        await tester.pump();
        expect(button.hitTestable(), findsOneWidget);
        await tester.tap(button);
        if (settle) {
          await tester.pumpAndSettle();
        } else {
          await tester.pump();
        }
      }
      // First exercise the real source and state through a controlled media boundary.
      final players = <_ReferenceFixture>[];
      final resume = Completer<void>();
      await show(SpeakingPracticeScreen(
        topic: topic,
        referenceAudioFactory: () {
          final p = _ReferenceFixture(failPrepare: players.isEmpty,
              pendingResume: players.length == 1 ? resume : null);
          players.add(p);
          addTearDown(p.ends.close);
          return p;
        },
      ));
      expect(find.text('Luyện nói StudyDeck'), findsOneWidget);
      expect(find.text('Bản đọc máy US có sẵn · 1.0x'), findsOneWidget);
      expect(players, isEmpty);
      expect(ttsCalls, 0);
      await tap('Nghe câu hỏi', settle: false);
      await waitUntil(() => find.textContaining('Không phát được bản đọc US có sẵn').evaluate().isNotEmpty &&
          find.text('Nghe câu hỏi').evaluate().isNotEmpty);
      expect(players.single.assets.single, 'audio/speaking_sd_starter_v1_q1.mp3');
      expect(find.text('Đã nghe trọn câu hỏi'), findsNothing);
      await tap('Nghe câu hỏi', settle: false);
      await waitUntil(() => players.length == 2 && players.last.resumed == 1);
      final playing = players.last;
      playing.ends.add(null);
      await tester.pump();
      expect(find.text('Đã nghe trọn câu hỏi'), findsNothing);
      resume.complete();
      await tester.pump();
      playing.ends.add(null);
      await waitUntil(() => find.text('Đã nghe trọn câu hỏi').evaluate().isNotEmpty);
      expect(find.text('Nghe lại câu hỏi'), findsOneWidget);
      await snapshot('audio-complete');
      await tap('Nghe lại câu hỏi', settle: false);
      await waitUntil(() => players.length == 3 && players.last.resumed == 1);
      await tap('Dừng phát');
      await waitUntil(() => players.last.stopped > 0 &&
          find.text('Nghe lại câu hỏi').evaluate().isNotEmpty);
      players.last.ends.add(null);
      await tester.pumpAndSettle();
      expect(find.text('Nghe lại câu hỏi'), findsOneWidget);
      await tap('Nghe lại câu hỏi', settle: false);
      await waitUntil(() => players.length == 4 && players.last.resumed == 1);
      final stale = players.last;
      UserScope.instance.selectForTesting('switched-owner');
      await tester.pumpAndSettle();
      stale.ends.add(null);
      await tester.pumpAndSettle();
      expect(find.text('Phiên luyện nói đã kết thúc. Hãy mở lại chủ đề để luyện tiếp.'), findsOneWidget);
      expect(find.text('Đã nghe trọn câu hỏi'), findsNothing);
      expect(ttsCalls, 0);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      // Real hub opens the actual canonical topic directly, not a duplicate catalogue.
      UserScope.instance.selectForTesting('starter-fixture-${width.toInt()}');
      await tester.runAsync(() => SpeakingForecastRepository.ensureLoaded());
      await show(const SpeakingHubScreen(archivedStarterFixture: StudyDeckSpeakingStarterData.topic));
      await waitUntil(() => find.text('Đã xác nhận 0/3 câu').evaluate().isNotEmpty);
      await snapshot('hub-before');
      await tap('StudyDeck · Khởi động nói');
      expect(find.byType(SpeakingPracticeScreen), findsOneWidget);
      expect(tester.widget<SpeakingPracticeScreen>(find.byType(SpeakingPracticeScreen)).topic.id, topic.id);
      for (var i = 0; i < topic.questions.length; i++) {
        expect(find.text(topic.questions[i].questionText), findsOneWidget);
        await tester.enterText(find.byType(TextField),
            'I usually explain my thoughts with a clear example.');
        tester.testTextInput.hide();
        await tester.pumpAndSettle();
        await tap(i == topic.questions.length - 1
            ? 'Xác nhận & xem tổng kết' : 'Xác nhận & tiếp tục');
      }
      expect(find.text('Đã hoàn thành 3/3 câu'), findsOneWidget);
      expect(find.text('Không chấm điểm IELTS · Không đồng bộ tài khoản'), findsOneWidget);
      await tap(topic.questions.first.questionText);
      expect(find.text('I usually explain my thoughts with a clear example.'), findsOneWidget);
      await tap('Tự đánh giá nội dung');
      expect(find.text('0/3 mục đã chọn'), findsOneWidget);
      await tap('Về tổng kết');
      await snapshot('summary');
      await tap('Về phần luyện nói');
      await waitUntil(() => find.text('Đã xác nhận 3/3 câu').evaluate().isNotEmpty);
      await snapshot('hub-complete');
      final store = SpeakingCompletionStore();
      expect(await tester.runAsync(store.readStarterCompletedPromptCount), 3);
      expect(await tester.runAsync(store.readCompletedPromptCount), 0);
      UserScope.instance.selectForTesting('other-starter-fixture');
      await tester.pumpAndSettle();
      await waitUntil(() => find.text('Đã xác nhận 0/3 câu').evaluate().isNotEmpty);
      UserScope.instance.selectForTesting(null);
      await tester.pumpAndSettle();
      expect(find.text('Chưa xác định · 3 câu'), findsOneWidget);
      expect(ttsCalls, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }
  });
}
