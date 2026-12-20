// @dart=3.4

import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import '../../../../services/tts_service.dart';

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

@JS('Blob')
extension type _WaveBlob._(JSObject _) implements JSObject {
  external _WaveBlob(JSArray<JSAny> parts, JSObject options);
}

@JS('URL.createObjectURL')
external String _createMediaUrl(_WaveBlob blob);
@JS('URL.revokeObjectURL')
external void _revokeMediaUrl(String url);

@JS('Audio')
extension type _LocalAudio._(JSObject _) implements JSObject {
  external _LocalAudio();
  external set src(String value);
  external set onplaying(JSFunction? callback);
  external set onended(JSFunction? callback);
  external set onerror(JSFunction? callback);
  external double get duration;
  external double get currentTime;
  external JSPromise<JSAny?> play();
  external void pause();
}

/// Browser listeners belong to one fresh utterance, never a shared plugin
/// completion result. A late event from an old question cannot unlock a new one.
class IpaBrowserPlayback {
  IpaBrowserPlayback({JSObject? synthesizer}) : _override = synthesizer;

  final JSObject? _override;
  void Function()? _cancelActive;

  /// Supply a reviewed local clip only for its matching word and accent.
  /// Never send the word to a remote speech provider here.
  Future<void> play(String word,
      {required String locale,
      required double rate,
      Uint8List? reviewedWav}) async {
    stop();
    if (reviewedWav != null) {
      // Start under this tap, not after an asynchronous speech failure.
      return _playReviewedWave(reviewedWav);
    }
    final browser = _override ?? _windowSynth;
    if (browser == null || _utteranceConstructor == null) {
      throw const TtsPlaybackException(
          'Trình duyệt chưa hỗ trợ giọng đọc. Vui lòng thử trên trình duyệt khác.');
    }

    final synth = _Synth(browser);
    final utterance = _Utterance(word)
      ..lang = locale
      ..rate = rate
      ..volume = 1.0;
    final voices = synth.getVoices().toDart;
    // Keep the requested English accent; prefer a device-local matching voice.
    // The browser can discover voices lazily, so don't block when no list has
    // been populated yet. The request still specifies the requested locale.
    final matches = voices.where(
        (voice) => voice.lang.toLowerCase() == locale.toLowerCase());
    final voice = matches.where((voice) => voice.localService).firstOrNull ??
        matches.firstOrNull;
    if (voice != null) {
      utterance.voice = voice;
    } else if (voices.isNotEmpty) {
      throw const TtsPlaybackException(
          'Chưa có giọng Anh đã chọn. Hãy đổi giọng đọc rồi thử lại.');
    }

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
    utterance.onerror = (() {
      finish(const TtsPlaybackException(
          'Chưa phát được âm thanh. Vui lòng thử lại.'));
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

  Future<void> _playReviewedWave(Uint8List bytes) async {
    const failure =
        TtsPlaybackException('Chưa phát được bản ghi IPA. Vui lòng thử lại.');
    if (bytes.isEmpty || bytes.length > 512 * 1024) throw failure;
    final blob = _WaveBlob(<JSAny>[bytes.toJS].toJS,
        <String, Object?>{'type': 'audio/wav'}.jsify() as JSObject);
    final url = _createMediaUrl(blob);
    late final _LocalAudio audio;
    try {
      audio = _LocalAudio();
    } catch (_) {
      _revokeMediaUrl(url);
      throw failure;
    }
    final result = Completer<void>();
    var started = false;
    late final Timer timer;
    late final void Function() cancel;
    void finish(TtsPlaybackException? error) {
      if (result.isCompleted) return;
      timer.cancel();
      audio.onplaying = null;
      audio.onended = null;
      audio.onerror = null;
      audio.pause();
      _revokeMediaUrl(url);
      if (identical(_cancelActive, cancel)) _cancelActive = null;
      if (error == null) {
        result.complete();
      } else {
        result.completeError(error);
      }
    }

    cancel = () => finish(const TtsPlaybackException('Đã dừng âm thanh.'));
    _cancelActive = cancel;
    timer = Timer(const Duration(seconds: 8), () => finish(failure));
    audio.onplaying = (() {
      started = true;
    }).toJS;
    audio.onerror = (() => finish(failure)).toJS;
    audio.onended = (() {
      final duration = audio.duration;
      final finished = started &&
          duration.isFinite &&
          duration > 0 &&
          audio.currentTime >= duration - 0.03;
      finish(finished ? null : failure);
    }).toJS;
    try {
      audio.src = url;
      unawaited(audio.play().toDart.then<void>((_) {}, onError: (Object _) {
        finish(failure);
      }));
    } catch (_) {
      finish(failure);
    }
    await result.future;
  }

  void stop() => _cancelActive?.call();
}
