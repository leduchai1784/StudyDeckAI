import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum TtsVoice {
  uk('Giọng Anh (UK)', 'en-GB'),
  us('Giọng Mỹ (US)', 'en-US');

  final String label;
  final String locale;
  const TtsVoice(this.label, this.locale);
}

class TtsPlaybackException implements Exception {
  const TtsPlaybackException(this.message);
  final String message;
}

class TtsService {
  static final TtsService _instance = TtsService._internal();
  factory TtsService() => _instance;
  TtsService._internal();

  final FlutterTts _flutterTts = FlutterTts();
  bool _isInitialized = false;
  bool _needsReload = false;
  Future<void>? _initializing;
  Object? _playbackOwner;
  int _playbackRevision = 0;

  static const String _prefVoiceKey = 'studydeck_tts_voice_v1';
  static const String _prefAutoPlayKey = 'studydeck_tts_autoplay_v1';
  static const String _prefRateKey = 'studydeck_tts_rate_v1';

  TtsVoice _voice = TtsVoice.us;
  bool _autoPlay = false;
  double _speechRate = 0.48; // Tốc độ chuẩn cho học ngoại ngữ

  final ValueNotifier<bool> isSpeakingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<int> settingsVersionNotifier = ValueNotifier<int>(0);

  TtsVoice get voice => _voice;
  bool get autoPlay => _autoPlay;
  double get speechRate => _speechRate;
  bool get isSpeaking => isSpeakingNotifier.value;

  Future<void> init() {
    // Flashcards can request a rate and immediately start speaking. Readers
    // must see the outcome of settings queued before their initialization.
    final pending = _settingsTail;
    if (pending == null) return _ensureInitialized();
    return pending.then((_) => _ensureInitialized());
  }

  Future<void> _ensureInitialized() {
    if (_isInitialized) return Future.value();
    return _initializing ??=
        _initialize().whenComplete(() => _initializing = null);
  }

  Future<void> _initialize() async {
    final prefs = await SharedPreferences.getInstance();

    // Never initialize from a rejected value if storage recovery also failed.
    if (_needsReload) {
      await prefs.reload();
      _needsReload = false;
    }

    // 1. Đọc cấu hình giọng đã lưu (Mặc định: US)
    final savedVoice = prefs.getString(_prefVoiceKey);
    if (savedVoice == 'uk') {
      _voice = TtsVoice.uk;
    } else {
      _voice = TtsVoice.us;
    }

    // 2. Đọc cấu hình tự động đọc (Mặc định: false)
    _autoPlay = prefs.getBool(_prefAutoPlayKey) ?? false;

    // 3. Đọc tốc độ phát âm (Mặc định: 0.48)
    _speechRate = prefs.getDouble(_prefRateKey) ?? 0.48;

    // 4. Cấu hình Flutter TTS
    try {
      await (() async {
        await _flutterTts.setLanguage(_voice.locale);
        await _flutterTts.setSpeechRate(_speechRate);
        await _flutterTts.setPitch(1.0);
        await _flutterTts.setVolume(1.0);
      })()
          .timeout(const Duration(seconds: 5));

      _flutterTts.setStartHandler(() {
        isSpeakingNotifier.value = true;
      });

      _flutterTts.setCompletionHandler(() {
        isSpeakingNotifier.value = false;
      });

      _flutterTts.setCancelHandler(() {
        isSpeakingNotifier.value = false;
      });

      _flutterTts.setErrorHandler((dynamic msg) {
        isSpeakingNotifier.value = false;
      });
      _isInitialized = true;
    } catch (_) {
      _isInitialized = false;
    }
  }

  // A failed legacy preferences write also changes its in-memory cache.
  // Finish recovery before allowing another audio write to start.
  Future<void>? _settingsTail;

  Future<bool> _saveSetting(
    Future<bool> Function(SharedPreferences) write,
    FutureOr<void> Function() apply,
  ) {
    final previous = _settingsTail;
    Future<bool> save() async {
      if (previous != null) await previous;
      try {
        await _ensureInitialized();
        final prefs = await SharedPreferences.getInstance();
        if (_needsReload) {
          await prefs.reload();
          _needsReload = false;
        }
        var saved = false;
        try {
          saved = await write(prefs);
        } finally {
          if (!saved) {
            _needsReload = true;
            try {
              await prefs.reload();
            } catch (_) {
              await prefs.reload();
            }
            _needsReload = false;
          }
        }
        if (!saved) return false;
        await apply();
        settingsVersionNotifier.value++;
        return true;
      } catch (_) {
        return false;
      }
    }

    final result = save();
    late final Future<void> tail;
    tail = result.then<void>((_) {
      if (identical(_settingsTail, tail)) _settingsTail = null;
    });
    _settingsTail = tail;
    return result;
  }

  // Existing fire-and-forget callers keep their Future<void> contract.
  Future<void> setVoice(TtsVoice newVoice) async {
    await trySetVoice(newVoice);
  }

  Future<bool> trySetVoice(TtsVoice newVoice) => _saveSetting(
        (prefs) => prefs.setString(_prefVoiceKey, newVoice.name),
        () async {
          _voice = newVoice;
          try {
            await _flutterTts
                .setLanguage(newVoice.locale)
                .timeout(const Duration(seconds: 3));
          } catch (_) {}
        },
      );

  Future<void> setAutoPlay(bool enabled) async {
    await trySetAutoPlay(enabled);
  }

  Future<bool> trySetAutoPlay(bool enabled) => _saveSetting(
        (prefs) => prefs.setBool(_prefAutoPlayKey, enabled),
        () {
          _autoPlay = enabled;
        },
      );

  Future<void> setSpeechRate(double rate) async {
    await trySetSpeechRate(rate);
  }

  Future<bool> trySetSpeechRate(double rate) => _saveSetting(
        (prefs) => prefs.setDouble(_prefRateKey, rate),
        () async {
          _speechRate = rate;
          try {
            await _flutterTts
                .setSpeechRate(rate)
                .timeout(const Duration(seconds: 3));
          } catch (_) {}
        },
      );

  Future<void> speak(String text, {
    Object? playbackOwner,
    bool Function()? isCurrent,
  }) async {
    if (text.trim().isEmpty || (isCurrent != null && !isCurrent())) return;
    final revision = ++_playbackRevision;
    _playbackOwner = playbackOwner;
    bool current() => isCurrent == null ||
        (_playbackRevision == revision && isCurrent());
    try {
      await _stopNative();
      if (!current()) return;
      await init();
      if (!current()) return;
      // Check the private lease after each platform await and immediately
      // before dispatching the actual utterance. Legacy callers are unchanged.
      await (() async {
        await _flutterTts.awaitSpeakCompletion(false);
        if (!current()) return;
        await _flutterTts.setLanguage(_voice.locale);
        if (!current()) return;
        await _flutterTts.setSpeechRate(_speechRate);
        if (!current()) return;
        await _flutterTts.speak(text.trim(), focus: true);
      })().timeout(const Duration(seconds: 5));
    } catch (_) {
      if (current()) isSpeakingNotifier.value = false;
    }
  }

  /// Stops only the most recent playback request made by this route.
  Future<void> stopOwned(Object owner) async {
    if (!identical(_playbackOwner, owner)) return;
    await stop();
  }

  /// Checked playback for listening tasks. A silent/unresponsive engine must
  /// release the UI and must not count as a successfully heard question.
  Future<void> speakAndWait(String text) async {
    final revision = ++_playbackRevision;
    void checkCurrent() {
      if (revision != _playbackRevision) {
        throw const TtsPlaybackException('Đã hủy phát âm thanh.');
      }
    }

    _playbackOwner = null;
    if (text.trim().isEmpty) {
      throw const TtsPlaybackException('Không có từ để phát.');
    }
    try {
      await init();
      checkCurrent();
      if (!_isInitialized) {
        throw const TtsPlaybackException(
            'Bộ đọc trên thiết bị chưa sẵn sàng. Hãy kiểm tra giọng đọc tiếng Anh trong cài đặt thiết bị rồi thử lại.');
      }
      await _stopNative();
      checkCurrent();
      await (() async {
        final available = await _flutterTts.isLanguageAvailable(_voice.locale);
        checkCurrent();
        if (kIsWeb ? available != true : available == false || available == 0) {
          throw const TtsPlaybackException(
              'Thiết bị chưa có giọng đọc tiếng Anh đã chọn. Hãy cài giọng đọc hoặc chọn giọng khác.');
        }
        await _flutterTts.setLanguage(_voice.locale);
        checkCurrent();
        await _flutterTts.setSpeechRate(_speechRate);
        checkCurrent();
        await _flutterTts.setVolume(1.0);
        checkCurrent();
        final completionEnabled = await _flutterTts.awaitSpeakCompletion(true);
        checkCurrent();
        if (kIsWeb && completionEnabled != 1) {
          throw const TtsPlaybackException(
              'Bộ đọc trên trình duyệt chưa sẵn sàng. Vui lòng thử lại.');
        }
      })()
          .timeout(const Duration(seconds: 5));
      checkCurrent();
      isSpeakingNotifier.value = true;
      checkCurrent();
      final result = await _flutterTts
          .speak(text.trim(), focus: true)
          .timeout(const Duration(seconds: 8));
      checkCurrent();
      // flutter_tts 4.2.5 Web acknowledges awaitSpeakCompletion with 1, but
      // completes the speak future with null from the utterance's onEnd.
      // Do not accept an unchecked null: an unsupported plugin returns null
      // for language availability and completion setup as well.
      if (result != 1 && !(kIsWeb && result == null)) {
        throw const TtsPlaybackException(
            'Chưa phát được âm thanh. Vui lòng thử lại.');
      }
    } on TimeoutException {
      checkCurrent();
      _isInitialized = false;
      await stop();
      throw const TtsPlaybackException(
          'Bộ đọc không phản hồi. Bạn có thể thử lại hoặc kiểm tra giọng đọc trong cài đặt thiết bị.');
    } catch (_) {
      checkCurrent();
      rethrow;
    } finally {
      if (revision == _playbackRevision) isSpeakingNotifier.value = false;
    }
  }

  Future<void> stop() async {
    ++_playbackRevision;
    _playbackOwner = null;
    await _stopNative();
  }

  Future<void> _stopNative() async {
    final revision = _playbackRevision;
    try {
      await _flutterTts.stop().timeout(const Duration(seconds: 1));
    } catch (_) {}
    if (revision == _playbackRevision) isSpeakingNotifier.value = false;
  }

  void dispose() {
    stop();
  }
}
