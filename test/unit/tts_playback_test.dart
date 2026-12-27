import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/services/tts_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Object? languageAvailable = true;
  Object? languageSelected = 1;
  Object? completionEnabled = 1;
  Object? speakResult = 1;
  Completer<Object?>? stalled;
  Completer<Object?>? stalledRate;
  final calls = <MethodCall>[];
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    languageAvailable = true;
    languageSelected = 1;
    completionEnabled = 1;
    speakResult = 1;
    stalled = null;
    stalledRate = null;
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'),
            (call) async {
      calls.add(call);
      if (call.method == 'isLanguageAvailable') return languageAvailable;
      if (call.method == 'setLanguage') return languageSelected;
      if (call.method == 'awaitSpeakCompletion') return completionEnabled;
      if (call.method == 'setSpeechRate' && stalledRate != null) {
        return stalledRate!.future;
      }
      if (call.method == 'speak') {
        if (stalled != null) return stalled!.future;
        return speakResult;
      }
      return 1;
    });
  });

  test('checked playback uses shared voice, completion and audio focus',
      () async {
    await TtsService().speakAndWait('wet');
    final arguments = calls.where((c) => c.method == 'speak').single.arguments;
    // FlutterTts sends a focus map only on Android; host tests send plain text.
    expect(arguments, arguments is Map ? {'text': 'wet', 'focus': true} : 'wet');
    expect(
        calls.any(
            (c) => c.method == 'awaitSpeakCompletion' && c.arguments == true),
        isTrue);
    expect(TtsService().isSpeaking, isFalse);
  });

  test('missing English voice fails explicitly without speaking', () async {
    languageAvailable = false;
    await expectLater(
        TtsService().speakAndWait('wet'),
        throwsA(isA<TtsPlaybackException>()
            .having((e) => e.message, 'message', contains('chưa có giọng'))));
    expect(calls.where((c) => c.method == 'speak'), isEmpty);
  });

  test('completed browser utterance is not mistaken for a playback error',
      () async {
    speakResult = null;
    if (kIsWeb) {
      await TtsService().speakAndWait('wet');
    } else {
      await expectLater(
          TtsService().speakAndWait('wet'), throwsA(isA<TtsPlaybackException>()));
    }
    expect(TtsService().isSpeaking, isFalse);
  });

  test('browser cannot bypass missing voice or completion acknowledgement',
      () async {
    for (final configured in [false, true]) {
      calls.clear();
      languageAvailable = configured ? true : null;
      completionEnabled = configured ? null : 1;
      speakResult = null;
      await expectLater(
          TtsService().speakAndWait('wet'), throwsA(isA<TtsPlaybackException>()));
      if (kIsWeb) expect(calls.where((c) => c.method == 'speak'), isEmpty);
    }
  });

  testWidgets('engine which never completes is bounded and retryable',
      (tester) async {
    stalled = Completer<Object?>();
    final result = expectLater(
        TtsService().speakAndWait('wet'),
        throwsA(isA<TtsPlaybackException>()
            .having((e) => e.message, 'message', contains('không phản hồi'))));
    await tester.pump();
    await tester.pump(const Duration(seconds: 9));
    await tester.pump();
    await result;
    expect(TtsService().isSpeaking, isFalse);
    stalled!.complete(0);
    stalled = null;
    await TtsService().speakAndWait('wet');
    expect(TtsService().isSpeaking, isFalse);
  });
  test('private playback stops only its own request and rejects late voice setup', () async {
    final service = TtsService();
    await service.init();
    final owner = Object();
    var current = true;
    stalledRate = Completer<Object?>();
    final pending = service.speak('private card',
        playbackOwner: owner, isCurrent: () => current);
    for (var i = 0; i < 100 &&
        !calls.any((call) => call.method == 'setSpeechRate'); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(calls.any((call) => call.method == 'setSpeechRate'), isTrue);
    current = false;
    await service.stopOwned(owner);
    stalledRate!.complete(1);
    stalledRate = null;
    await pending;
    expect(calls.where((call) => call.method == 'speak'), isEmpty);

    await service.speak('another lesson');
    final stops = calls.where((call) => call.method == 'stop').length;
    await service.stopOwned(owner);
    expect(calls.where((call) => call.method == 'stop').length, stops);
    expect(calls.where((call) => call.method == 'speak'), hasLength(1));
  });

  test('unleased legacy utterance cannot dispatch after newer checked playback', () async {
    final service = TtsService();
    await service.init();
    calls.clear();
    final delayedRate = Completer<Object?>();
    stalledRate = delayedRate;
    final pending = service.speak('obsolete learning example');
    for (var i = 0; i < 100 &&
        !calls.any((call) => call.method == 'setSpeechRate'); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(calls.any((call) => call.method == 'setSpeechRate'), isTrue);
    stalledRate = null;
    await service.speakAndWait('school');
    expect(calls.where((call) => call.method == 'speak'), hasLength(1));
    delayedRate.complete(1);
    await pending;
    expect(calls.where((call) => call.method == 'speak'), hasLength(1));
    expect(service.isSpeaking, isFalse);
  });

  test('unleased legacy utterance pending voice setup stays stopped', () async {
    final service = TtsService();
    await service.init();
    calls.clear();
    final delayedRate = Completer<Object?>();
    stalledRate = delayedRate;
    final pending = service.speak('obsolete learning example');
    for (var i = 0; i < 100 &&
        !calls.any((call) => call.method == 'setSpeechRate'); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(calls.any((call) => call.method == 'setSpeechRate'), isTrue);
    await service.stop();
    delayedRate.complete(1);
    stalledRate = null;
    await pending;
    expect(calls.where((call) => call.method == 'speak'), isEmpty);
  });

  test('Android checked playback rejects missing voice availability before speak',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    languageAvailable = null;
    await expectLater(
        TtsService().speakAndWait('wet'),
        throwsA(isA<TtsPlaybackException>()
            .having((e) => e.message, 'message', contains('chưa có giọng'))));
    expect(calls.where((call) => call.method == 'speak'), isEmpty);
  }, skip: kIsWeb);

  test('Android checked playback rejects unsuccessful locale selection before speak',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    for (final rejected in [0, null]) {
      languageSelected = rejected;
      await expectLater(
          TtsService().speakAndWait('wet'),
          throwsA(isA<TtsPlaybackException>()));
      expect(calls.where((call) => call.method == 'speak'), isEmpty);
    }
    languageSelected = 1;
    await TtsService().speakAndWait('wet');
    expect(calls.where((call) => call.method == 'speak'), hasLength(1));
  }, skip: kIsWeb);

  test('Android checked playback rejects absent completion acknowledgement',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    for (final rejected in [null, 0]) {
      completionEnabled = rejected;
      // A plugin without await-completion may still return success(1) just
      // after dispatch; this is not evidence that the learner heard a word.
      await expectLater(
          TtsService().speakAndWait('wet'),
          throwsA(isA<TtsPlaybackException>()));
      expect(calls.where((call) => call.method == 'speak'), isEmpty);
    }
    completionEnabled = 1;
    await TtsService().speakAndWait('wet');
    expect(calls.where((call) => call.method == 'speak'), hasLength(1));
  }, skip: kIsWeb);

}
