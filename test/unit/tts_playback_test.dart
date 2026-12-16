import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studydeck_ai/services/tts_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var languageAvailable = true;
  Completer<Object?>? stalled;
  final calls = <MethodCall>[];
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    languageAvailable = true;
    stalled = null;
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'),
            (call) async {
      calls.add(call);
      if (call.method == 'isLanguageAvailable') return languageAvailable;
      if (call.method == 'speak' && stalled != null) return stalled!.future;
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

  testWidgets('native engine which never completes is bounded and retryable',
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
}
