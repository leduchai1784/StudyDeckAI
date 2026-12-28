import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/app/theme.dart';
import 'package:studydeck_ai/core/storage/user_scope.dart';
import 'package:studydeck_ai/features/skills/speaking/data/studydeck_shadowing_audio_data.dart';
import 'package:studydeck_ai/features/skills/speaking/models/speaking_shadowing_model.dart';
import 'package:studydeck_ai/features/skills/speaking/screens/speaking_shadowing_screen.dart';
import 'package:studydeck_ai/features/skills/speaking/services/shadowing_reference_audio.dart';

import '../fixtures/archived_speaking_asset_bundle.dart';

class _ReferenceFixture implements ShadowingReferenceAudio {
  final ends = StreamController<void>.broadcast(sync: true);
  final sources = <String>[];
  final bool failPrepare;
  final Completer<void>? pendingResume;
  int resumed = 0, stopped = 0, disposed = 0;
  _ReferenceFixture({this.failPrepare = false, this.pendingResume});

  @override
  Stream<void> get completed => ends.stream;
  @override
  Future<void> prepare(String asset) async {
    sources.add(asset);
    if (failPrepare) throw StateError('fixture');
  }
  @override
  Future<void> resume() async {
    resumed++;
    await pendingResume?.future;
  }
  @override
  Future<void> stop() async { stopped++; }
  @override
  Future<void> dispose() async { disposed++; }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const exercises = StudyDeckShadowingAudioData.exercises;
  setUp(() {
    installArchivedSpeakingAssetFixture();
    SharedPreferences.setMockInitialValues({});
    UserScope.instance.selectForTesting('shadowing-audio-fixture');
  });
  tearDown(() => UserScope.instance.selectForTesting(null));

  test('all six archived US clips match reviewed text and audio hashes', () async {
    final manifest = jsonDecode(File('assets/audio/shadowing_sd_v1_manifest.json')
        .readAsStringSync()) as Map<String, dynamic>;
    expect(manifest['schema'], 1);
    expect(manifest['voice_label'], 'Giọng tổng hợp Mỹ (StudyDeck)');
    expect(manifest['engine'], contains('libflite'));
    final clips = (manifest['clips'] as List).cast<Map<String, dynamic>>();
    expect(clips.length, 6);
    final byId = {for (final clip in clips) clip['sentence_id'] as String: clip};
    expect(byId.length, 6);
    for (final exercise in exercises) {
      for (final sentence in exercise.sentences) {
        final asset = StudyDeckShadowingAudioData.assetFor(exercise, sentence)!;
        final clip = byId[sentence.id]!;
        expect(clip['asset'], 'assets/$asset');
        expect(clip['text_sha256'], sha256.convert(utf8.encode(sentence.englishText)).toString());
        expect(clip['audio_sha256'], StudyDeckShadowingAudioData.audioSha256[sentence.id]);
        expect(clip['duration_seconds'], greaterThan(1));
        expect(clip['voice'], 'slt');
        final bytes = await File('assets/$asset').readAsBytes();
        expect(bytes.length, clip['bytes']);
        await verifyShadowingReferenceAsset(sentence.id, asset);
      }
    }
    await expectLater(verifyShadowingReferenceAsset('unknown', 'audio/shd_sd_campus_1.mp3'),
        throwsStateError);
  });

  testWidgets('fixed bundled sample: retry, actual completion evidence and stale owner at 320/390',
      (tester) async {
    for (final (width, dark) in [(320.0, false), (390.0, true)]) {
      UserScope.instance.selectForTesting('shadowing-audio-fixture');
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final messenger = tester.binding.defaultBinaryMessenger;
      var ttsCalls = 0;
      void handle(String name, Future<dynamic> Function(MethodCall) fn) {
        messenger.setMockMethodCallHandler(MethodChannel(name), fn);
        addTearDown(() => messenger.setMockMethodCallHandler(MethodChannel(name), null));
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
      final screenshotKey = GlobalKey();
      final capture = Platform.environment['SPEAKING_CAPTURE_DIR'];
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
      final players = <_ReferenceFixture>[];
      final resume = Completer<void>();
      await tester.pumpWidget(MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
          child: RepaintBoundary(key: screenshotKey, child: child!),
        ),
        home: SpeakingShadowingScreen(
          exercise: exercises.first,
          referenceAudioFactory: () {
            final player = _ReferenceFixture(
              failPrepare: players.isEmpty,
              pendingResume: players.length == 1 ? resume : null,
            );
            players.add(player);
            addTearDown(player.ends.close);
            return player;
          },
        ),
      ));
      await tester.pumpAndSettle();
      Future<void> snapshot(String name) async {
        if (capture == null) return;
        final boundary = screenshotKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$capture/${width.toInt()}-shadowing-studydeck-$name.png')
              .writeAsBytesSync(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
      Future<void> waitUntil(bool Function() condition) async {
        for (var i = 0; i < 80 && !condition(); i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(condition(), isTrue);
      }
      Future<void> tap(String label) async {
        final target = find.text(label);
        await tester.ensureVisible(target);
        await tester.pump();
        expect(target.hitTestable(), findsOneWidget);
        await tester.tap(target);
        await tester.pump();
      }
      expect(find.text('Bản đọc máy US có sẵn · 1.0x'), findsOneWidget);
      expect(find.byTooltip('Cài đặt giọng đọc'), findsNothing);
      expect(players, isEmpty); // explicit Play gesture, no autoplay
      expect(ttsCalls, 0);
      await snapshot('before');
      await tap('Nghe câu mẫu');
      await waitUntil(() => find.textContaining('Không phát được bản đọc US có sẵn').evaluate().isNotEmpty &&
          find.text('Nghe câu mẫu').evaluate().isNotEmpty);
      expect(players.single.sources.single, 'audio/shd_sd_campus_1.mp3');
      expect(find.text('Đã nghe trọn câu mẫu'), findsNothing);
      await tap('Nghe câu mẫu');
      await waitUntil(() => players.length == 2 && players.last.resumed == 1);
      final playing = players.last;
      playing.ends.add(null); // resume pending is not a completed playback
      await tester.pump();
      expect(find.text('Đã nghe trọn câu mẫu'), findsNothing);
      resume.complete();
      await tester.pump();
      expect(find.text('Đã nghe trọn câu mẫu'), findsNothing);
      playing.ends.add(null);
      await waitUntil(() => find.text('Đã nghe trọn câu mẫu').evaluate().isNotEmpty);
      expect(find.text('Nghe lại câu mẫu'), findsOneWidget);
      await snapshot('completed');
      await tap('Câu tiếp theo');
      await tester.pumpAndSettle();
      expect(find.text('Đã nghe trọn câu mẫu'), findsNothing);
      expect(find.text(exercises.first.sentences[1].englishText), findsOneWidget);
      expect(players.length, 2);
      await tap('Nghe câu mẫu');
      await waitUntil(() => players.length == 3 && players.last.resumed == 1);
      final stale = players.last;
      expect(stale.sources.single, 'audio/shd_sd_campus_2.mp3');
      UserScope.instance.selectForTesting('different-owner');
      await tester.pumpAndSettle();
      stale.ends.add(null);
      await tester.pumpAndSettle();
      expect(find.text('Phiên luyện đã kết thúc'), findsOneWidget);
      expect(find.text('Đã nghe trọn câu mẫu'), findsNothing);
      expect(ttsCalls, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }
  });

  test('unknown or altered sentence cannot select a bundled path', () {
    final exercise = exercises.first;
    final canonical = exercise.sentences.first;
    final altered = ShadowingSentence(
        id: canonical.id, englishText: 'Substitute.', vietnameseTranslation: '',
        phonetic: '', audioUrl: canonical.audioUrl);
    expect(StudyDeckShadowingAudioData.assetFor(exercise, altered), isNull);
  });
}
