// @dart=3.4

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/skills/listening/data/ipa_browser_playback_web.dart';
import 'package:studydeck_ai/services/tts_service.dart';

@JS('Event')
extension type _Event._(JSObject _) implements JSObject {
  external _Event(String type);
}

extension type _Utterance(JSObject _) implements JSObject {
  external bool dispatchEvent(_Event event);
  external String get text;
  external String get lang;
}

void main() {
  late IpaBrowserPlayback player;
  late List<_Utterance> utterances;
  late int cancelled;

  setUp(() {
    utterances = <_Utterance>[];
    cancelled = 0;
    final synth = JSObject()
      ..setProperty('getVoices'.toJS, (() => <JSObject>[].toJS).toJS)
      ..setProperty('speaking'.toJS, false.toJS)
      ..setProperty('pending'.toJS, false.toJS)
      ..setProperty('paused'.toJS, false.toJS)
      ..setProperty('speak'.toJS,
          ((JSObject utterance) => utterances.add(_Utterance(utterance))).toJS)
      ..setProperty('cancel'.toJS, (() {
        cancelled++;
      }).toJS);
    player = IpaBrowserPlayback(synthesizer: synth);
  });

  tearDown(() => player.stop());

  Future<void> play(String word) =>
      player.play(word, locale: 'en-US', rate: 0.48);

  test('waits for starting and ending the same browser utterance', () async {
    var completed = false;
    final result = play('big').then((_) => completed = true);
    final word = utterances.single;
    expect(word.text, 'big');
    expect(word.lang, 'en-US');
    word.dispatchEvent(_Event('start'));
    await Future<void>.delayed(Duration.zero);
    expect(completed, isFalse);
    word.dispatchEvent(_Event('end'));
    await result;
    expect(completed, isTrue);
  });

  test('end without start and explicit speech errors both fail', () async {
    final silent = expectLater(play('big'), throwsA(isA<TtsPlaybackException>()));
    utterances.single.dispatchEvent(_Event('end'));
    await silent;

    final failed = expectLater(play('pig'), throwsA(isA<TtsPlaybackException>()));
    utterances.last.dispatchEvent(_Event('start'));
    utterances.last.dispatchEvent(_Event('error'));
    await failed;
  });

  test('unavailable English voice gives recovery guidance', () async {
    for (final code in [
      'language-unavailable',
      'voice-unavailable',
      'synthesis-unavailable',
    ]) {
      final failed = expectLater(
        play('big'),
        throwsA(isA<TtsPlaybackException>().having(
          (error) => error.message,
          'message',
          contains('thử trình duyệt hay thiết bị khác'),
        )),
      );
      final event = _Event('error')
        ..setProperty('error'.toJS, code.toJS);
      utterances.last.dispatchEvent(event);
      await failed;
    }
  });

  test('transient speech errors retain the retry message', () async {
    final failed = expectLater(
      play('pig'),
      throwsA(isA<TtsPlaybackException>().having(
        (error) => error.message,
        'message',
        'Chưa phát được âm thanh. Vui lòng thử lại.',
      )),
    );
    final event = _Event('error')
      ..setProperty('error'.toJS, 'network'.toJS);
    utterances.last.dispatchEvent(event);
    await failed;
  });

  test('cancelled question cannot finish the next question', () async {
    final first = expectLater(play('big'), throwsA(isA<TtsPlaybackException>()));
    final oldWord = utterances.single;
    oldWord.dispatchEvent(_Event('start'));
    player.stop();
    await first;
    expect(cancelled, 1);

    var completed = false;
    final second = play('pig').then((_) => completed = true);
    oldWord.dispatchEvent(_Event('end'));
    await Future<void>.delayed(Duration.zero);
    expect(completed, isFalse);
    utterances.last.dispatchEvent(_Event('start'));
    utterances.last.dispatchEvent(_Event('end'));
    await second;
    expect(completed, isTrue);
  });
}
