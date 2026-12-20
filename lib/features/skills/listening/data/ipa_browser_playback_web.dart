// @dart=3.4

import 'dart:async';
import 'dart:js_interop';

import '../../../../services/tts_service.dart';
import 'ipa_voice_order.dart';

@JS('window.speechSynthesis')
external JSObject? get _windowSynth;
@JS('window.SpeechSynthesisUtterance')
external JSFunction? get _utteranceConstructor;

extension type _Synth(JSObject _) implements JSObject {
  external JSArray<_Voice> getVoices();
  external bool get speaking;
  external bool get pending;
  external bool get paused;
  external void speak(_Utterance utterance);
  external void cancel();
  external void resume();
}

extension type _Voice(JSObject _) implements JSObject {
  external String get lang;
  external bool get localService;
}

extension type _SpeechError(JSObject _) implements JSObject {
  external JSString? get error;
}

const _unavailableEnglishVoice = TtsPlaybackException(
    'Trình duyệt chưa phát được giọng tiếng Anh. Hãy đổi giọng đọc, '
    'hoặc thử trình duyệt hay thiết bị khác.');

@JS('SpeechSynthesisUtterance')
extension type _Utterance._(JSObject _) implements JSObject {
  external _Utterance(String text);
  external set lang(String locale);
  external set rate(double rate);
  external set volume(double volume);
  external set voice(_Voice voice);
  external set onstart(JSFunction? handler);
  external set onend(JSFunction? handler);
  external set onerror(JSFunction? handler);
}

/// Browser listeners belong to one fresh utterance, never a shared plugin
/// completion result. A late event from an old question cannot unlock a new one.
class IpaBrowserPlayback {
  IpaBrowserPlayback({JSObject? synthesizer}) : _override = synthesizer;

  final JSObject? _override;
  void Function()? _cancelActive;
  int _generation = 0;

  Future<String> play(String word,
      {required String locale, required double rate}) async {
    stop();
    final browser = _override ?? _windowSynth;
    if (browser == null || _utteranceConstructor == null) {
      throw const TtsPlaybackException(
          'Trình duyệt chưa hỗ trợ giọng đọc. Vui lòng thử trên trình duyệt khác.');
    }

    final synth = _Synth(browser);
    final generation = _generation;
    final voices = synth.getVoices().toDart;
    final order = englishVoiceOrder(
        voices.map((v) => (lang: v.lang, local: v.localService)).toList(),
        locale);
    if (order.isEmpty && voices.isNotEmpty) {
      throw _unavailableEnglishVoice;
    }
    // An empty list can mean Chrome is still discovering voices. Preserve
    // click activation by immediately requesting the selected English locale.
    final candidates = order.isEmpty
        ? <_Voice?>[null]
        : order.map((index) => voices[index]).toList();
    for (var i = 0; i < candidates.length; i++) {
      final voice = candidates[i];
      final lang = voice?.lang.replaceAll('_', '-') ?? locale;
      try {
        await _speak(synth, word, lang, rate, voice);
        if (generation != _generation) {
          throw const TtsPlaybackException('Đã dừng âm thanh.');
        }
        return lang;
      } on TtsPlaybackException {
        if (generation != _generation || i == candidates.length - 1) rethrow;
      }
    }
    throw const TtsPlaybackException(
        'Chưa phát được âm thanh. Vui lòng thử lại.');
  }

  Future<void> _speak(_Synth synth, String word, String lang, double rate,
      _Voice? voice) async {
    final utterance = _Utterance(word)
      ..lang = lang
      ..rate = rate
      ..volume = 1.0;
    if (voice != null) utterance.voice = voice;
    final done = Completer<void>();
    var started = false;
    late final Timer timer;
    late final void Function() cancel;
    void finish([TtsPlaybackException? error]) {
      if (done.isCompleted) return;
      timer.cancel();
      utterance.onstart = null;
      utterance.onend = null;
      utterance.onerror = null;
      if (identical(_cancelActive, cancel)) _cancelActive = null;
      if (error == null) {
        done.complete();
      } else {
        done.completeError(error);
      }
    }

    cancel = () {
      finish(const TtsPlaybackException('Đã dừng âm thanh.'));
      synth.cancel();
    };
    _cancelActive = cancel;
    timer = Timer(const Duration(seconds: 8), () {
      finish(const TtsPlaybackException(
          'Giọng đọc không phản hồi. Vui lòng thử lại.'));
      synth.cancel();
    });
    utterance.onstart = (() {
      started = true;
    }).toJS;
    utterance.onend = (() {
      finish(started
          ? null
          : const TtsPlaybackException(
              'Chưa phát được âm thanh. Vui lòng thử lại.'));
    }).toJS;
    utterance.onerror = ((JSObject event) {
      switch (_SpeechError(event).error?.toDart) {
        case 'language-unavailable':
        case 'voice-unavailable':
        case 'synthesis-unavailable':
          finish(_unavailableEnglishVoice);
          break;
        default:
          finish(const TtsPlaybackException(
              'Chưa phát được âm thanh. Vui lòng thử lại.'));
      }
    }).toJS;

    try {
      if (synth.speaking || synth.pending) synth.cancel();
      if (synth.paused) synth.resume();
      // No await before speak: keep the user's browser click activation.
      synth.speak(utterance);
    } catch (_) {
      finish(const TtsPlaybackException(
          'Chưa phát được âm thanh. Vui lòng thử lại.'));
    }
    await done.future;
  }

  void stop() {
    ++_generation;
    _cancelActive?.call();
  }
}
