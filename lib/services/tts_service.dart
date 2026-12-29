import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'vocabulary_word_audio.dart';

enum TtsVoice {
  uk('Giọng Anh (UK)', 'en-GB'),
  us('Giọng Mỹ (US)', 'en-US');

  final String label;
  final String locale;
  const TtsVoice(this.label, this.locale);
}

typedef IpaTtsSettings = ({String locale, double rate, bool browserTts});

enum VocabularyWordSource {
  preferStudyDeck('Ưu tiên bản đọc StudyDeck'),
  device('Giọng đọc thiết bị');

  final String label;
  const VocabularyWordSource(this.label);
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
  BundledWordPlayback? _wordPlayback;
  Future<void>? _wordRetirement;

  static const String _prefVoiceKey = 'studydeck_tts_voice_v1';
  static const String _prefAutoPlayKey = 'studydeck_tts_autoplay_v1';
  static const String _prefRateKey = 'studydeck_tts_rate_v1';
  static const String _prefWordSourceKey = 'studydeck_word_audio_source_v1';

  TtsVoice _voice = TtsVoice.us;
  bool _autoPlay = false;
  double _speechRate = 0.48; // Tốc độ chuẩn cho học ngoại ngữ
  VocabularyWordSource _wordSource = VocabularyWordSource.preferStudyDeck;
  bool _wordSourceExplicit = false;

  final ValueNotifier<bool> isSpeakingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<int> settingsVersionNotifier = ValueNotifier<int>(0);

  TtsVoice get voice => _voice;
  bool get autoPlay => _autoPlay;
  double get speechRate => _speechRate;
  VocabularyWordSource get wordSource => _wordSource;
  bool get isSpeaking => isSpeakingNotifier.value;

  /// Snapshot the persisted IPA TTS request without playback, initialization,
  /// or any settings write. An unreadable setting cannot prove parity.
  Future<IpaTtsSettings?> readIpaScoringSettings() async {
    final pending = _settingsTail;
    if (pending != null) await pending;
    final prefs = await SharedPreferences.getInstance();
    if (_needsReload) await prefs.reload();
    final voice = prefs.getString(_prefVoiceKey);
    final rate = prefs.getDouble(_prefRateKey) ?? 0.48;
    if ((voice != null && voice != 'uk' && voice != 'us') ||
        !rate.isFinite || rate <= 0) {
      return null;
    }
    return (locale: voice == 'uk' ? TtsVoice.uk.locale : TtsVoice.us.locale,
        rate: rate, browserTts: kIsWeb);
  }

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
    _readWordSource(prefs);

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

  VocabularyWordSource _defaultWordSource(TtsVoice voice) =>
      voice == TtsVoice.uk
          ? VocabularyWordSource.device
          : VocabularyWordSource.preferStudyDeck;

  void _readWordSource(SharedPreferences prefs) {
    final value = prefs.getString(_prefWordSourceKey);
    _wordSourceExplicit = VocabularyWordSource.values.any((mode) => mode.name == value);
    _wordSource = _wordSourceExplicit
        ? VocabularyWordSource.values.singleWhere((mode) => mode.name == value)
        : _defaultWordSource(_voice);
  }

  Future<void> _readWordPlaybackPreferences() async {
    // Known bundled words must not depend on a functioning FlutterTts engine.
    // Read the existing device preferences without initializing that plugin.
    final pending = _settingsTail;
    if (pending != null) await pending;
    final prefs = await SharedPreferences.getInstance();
    if (_needsReload) {
      await prefs.reload();
      _needsReload = false;
    }
    _voice = prefs.getString(_prefVoiceKey) == 'uk' ? TtsVoice.uk : TtsVoice.us;
    _speechRate = prefs.getDouble(_prefRateKey) ?? 0.48;
    _readWordSource(prefs);
  }

  Future<bool> trySetWordSource(VocabularyWordSource source) => _saveSetting(
        (prefs) => prefs.setString(_prefWordSourceKey, source.name),
        () {
          _wordSource = source;
          _wordSourceExplicit = true;
        },
      );

  Future<bool> hasBundledWord(String word) async {
    try {
      return await WordAudioBank.instance.contains(word);
    } catch (_) {
      return false;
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
          if (!_wordSourceExplicit) _wordSource = _defaultWordSource(newVoice);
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
    bool current() =>
        _playbackRevision == revision && (isCurrent?.call() ?? true);
    try {
      await _stopNative();
      if (!current()) return;
      await init();
      if (!current()) return;
      // Check the private lease after each platform await and immediately
      // before dispatching: even callers without a private lease must remain
      // the latest playback request.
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
  Future<void> speakAndWait(String text, {
    Object? playbackOwner,
    bool Function()? isCurrent,
    double? speechRateOverride,
  }) async {
    final revision = ++_playbackRevision;
    void checkCurrent() {
      if (revision != _playbackRevision || (isCurrent?.call() == false)) {
        throw const TtsPlaybackException('Đã hủy phát âm thanh.');
      }
    }

    _playbackOwner = playbackOwner;
    if (text.trim().isEmpty) {
      throw const TtsPlaybackException('Không có từ để phát.');
    }
    try {
      checkCurrent();
      await init();
      checkCurrent();
      if (!_isInitialized) {
        throw const TtsPlaybackException(
            'Bộ đọc trên thiết bị chưa sẵn sàng. Hãy kiểm tra giọng đọc tiếng Anh trong cài đặt thiết bị rồi thử lại.');
      }
      await _stopNative();
      checkCurrent();
      await (() async {
        final checkedAndroid =
            !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
        final available = await _flutterTts.isLanguageAvailable(_voice.locale);
        checkCurrent();
        // flutter_tts 4.2.5 Android returns positive voice availability;
        // a missing response cannot establish a usable selected voice.
        final unavailable = kIsWeb
            ? available != true
            : checkedAndroid
                ? available != true && available != 1
                : available == false || available == 0;
        if (unavailable) {
          throw const TtsPlaybackException(
              'Thiết bị chưa có giọng đọc tiếng Anh đã chọn. Hãy cài giọng đọc hoặc chọn giọng khác.');
        }
        final languageSelected = await _flutterTts.setLanguage(_voice.locale);
        checkCurrent();
        // The pinned Android plugin reports 1 for a selected language and 0
        // for rejection. Do not play another voice and label it as selected.
        if (checkedAndroid && languageSelected != 1) {
          throw const TtsPlaybackException(
              'Chưa chọn được giọng đọc trên thiết bị. Vui lòng thử lại hoặc đổi giọng.');
        }
        await _flutterTts.setSpeechRate(speechRateOverride ?? _speechRate);
        checkCurrent();
        await _flutterTts.setVolume(1.0);
        checkCurrent();
        final completionEnabled = await _flutterTts.awaitSpeakCompletion(true);
        checkCurrent();
        if (kIsWeb && completionEnabled != 1) {
          throw const TtsPlaybackException(
              'Bộ đọc trên trình duyệt chưa sẵn sàng. Vui lòng thử lại.');
        }
        // Android's success(1) can otherwise mean that speech was only
        // dispatched, not completed. Its awaitSpeakCompletion ACK is 1.
        if (checkedAndroid && completionEnabled != 1) {
          throw const TtsPlaybackException(
              'Bộ đọc trên thiết bị chưa xác nhận nghe hết từ. Vui lòng thử lại.');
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

  /// Explicit vocabulary-only playback. Prefer a validated, fixed US clip
  /// when that source is selected and the exact word is in the bank. Unknown
  /// text remains the user's selected device voice; no invented pronunciation
  /// or generated fallback exists. The returned label describes actual
  /// completed playback, not the selected preference or an AI grade.
  Future<String> speakWordAndWait(String text, {
    Object? playbackOwner,
    bool Function()? isCurrent,
    bool forceBundled = false,
    double? speechRateOverride,
  }) async {
    final revision = ++_playbackRevision;
    _playbackOwner = playbackOwner;
    bool current() => revision == _playbackRevision && (isCurrent?.call() ?? true);
    void checkCurrent() {
      if (!current()) {
        throw const TtsPlaybackException('Đã hủy phát âm thanh.');
      }
    }

    if (text.trim().isEmpty) {
      throw const TtsPlaybackException('Không có từ để phát.');
    }
    WordAudioClip? clip;
    try {
      checkCurrent();
      await _stopNative();
      checkCurrent();
      await _readWordPlaybackPreferences();
      checkCurrent();
      if (forceBundled || _wordSource == VocabularyWordSource.preferStudyDeck) {
        clip = await WordAudioBank.instance.lookup(text);
      }
      checkCurrent();
    } on WordAudioException catch (error) {
      checkCurrent();
      throw TtsPlaybackException(error.message);
    } catch (_) {
      checkCurrent();
      throw const TtsPlaybackException(
          'Chưa tải được bản đọc StudyDeck. Vui lòng thử lại hoặc chọn giọng thiết bị.');
    }

    if (clip == null) {
      if (forceBundled) {
        throw const TtsPlaybackException('Từ này chưa có bản đọc StudyDeck.');
      }
      final label = 'Giọng thiết bị · ${_voice.label}';
      // Preserve the checked native path and its own revision/owner fencing.
      // Selecting a device voice is not a claim that the device has it.
      await speakAndWait(text, playbackOwner: playbackOwner,
          isCurrent: isCurrent, speechRateOverride: speechRateOverride);
      return label;
    }

    final playback = BundledWordPlayback();
    _wordPlayback = playback;
    try {
      final rate = ((speechRateOverride ?? _speechRate) /
          (speechRateOverride == null ? 0.48 : 0.5))
          .clamp(0.5, 2.0).toDouble();
      await playback.playAndWait(clip, rate, current, onStarted: () {
        if (current()) isSpeakingNotifier.value = true;
      });
      checkCurrent();
      return WordAudioBank.voiceLabel;
    } on WordAudioException catch (error) {
      checkCurrent();
      throw TtsPlaybackException(error.message);
    } catch (_) {
      checkCurrent();
      throw const TtsPlaybackException('Không phát được bản đọc StudyDeck. Vui lòng thử lại.');
    } finally {
      if (identical(_wordPlayback, playback)) {
        _wordPlayback = null;
        await _retireWordPlayback(playback);
      }
      if (revision == _playbackRevision) isSpeakingNotifier.value = false;
    }
  }

  Future<void> stop() async {
    ++_playbackRevision;
    _playbackOwner = null;
    await _stopNative();
  }

  Future<void> _retireWordPlayback(BundledWordPlayback playback) {
    final previous = _wordRetirement;
    late final Future<void> retirement;
    retirement = Future.wait<void>([
      if (previous != null) previous,
      playback.cancel(),
    ]).then<void>((_) {}).whenComplete(() {
      if (identical(_wordRetirement, retirement)) _wordRetirement = null;
    });
    _wordRetirement = retirement;
    return retirement;
  }

  Future<void> _stopNative() async {
    final revision = _playbackRevision;
    final wordPlayback = _wordPlayback;
    _wordPlayback = null;
    if (wordPlayback != null) _retireWordPlayback(wordPlayback);
    final pendingWord = _wordRetirement;
    if (pendingWord != null) {
      await pendingWord;
      if (revision != _playbackRevision) return;
    }
    try {
      await _flutterTts.stop().timeout(const Duration(seconds: 1));
    } catch (_) {}
    if (revision == _playbackRevision) isSpeakingNotifier.value = false;
  }

  void dispose() {
    stop();
  }
}
