import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../app/theme.dart';
import '../../../../app/routes/study_time_tracking.dart';
import '../../../../core/storage/user_scope.dart';
import '../../../../core/widgets/custom_loading.dart';
import '../../../../services/listening_service.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/learn_hub.dart';
import '../data/listening_original_audio.dart';
import '../data/listening_original_practice.dart';
import '../models/listening_test_model.dart';
import 'listening_original_summary_screen.dart';

/// Media is lazy and can be replaced by a deterministic offline fixture.
abstract interface class ListeningReferenceAudio {
  Stream<Duration> get duration;
  Stream<Duration> get position;
  Stream<void> get completed;
  Future<void> prepare(String url);
  Future<void> resume();
  Future<void> pause();
  Future<void> seek(Duration duration);
  Future<void> setRate(double rate);
  Future<void> stop();
  Future<void> dispose();
}

class _PluginReferenceAudio implements ListeningReferenceAudio {
  final _player = AudioPlayer();
  @override
  Stream<Duration> get duration => _player.onDurationChanged;
  @override
  Stream<Duration> get position => _player.onPositionChanged;
  @override
  Stream<void> get completed => _player.onPlayerComplete;
  @override
  Future<void> prepare(String url) {
    const prefix = 'asset:';
    return _player.setSource(url.startsWith(prefix)
        ? AssetSource(url.substring(prefix.length))
        : UrlSource(url));
  }
  @override
  Future<void> resume() => _player.resume();
  @override
  Future<void> pause() => _player.pause();
  @override
  Future<void> seek(Duration duration) => _player.seek(duration);
  @override
  Future<void> setRate(double rate) => _player.setPlaybackRate(rate);
  @override
  Future<void> stop() => _player.stop();
  @override
  Future<void> dispose() => _player.dispose();
}

abstract interface class ListeningReferenceSpeech {
  Stream<void> get completed;
  Stream<void> get failed;
  Future<void> prepare(String language, double speed);
  Future<void> speak(String text);
  Future<void> stop();
  Future<void> dispose();
}

class _PluginReferenceSpeech implements ListeningReferenceSpeech {
  final _tts = FlutterTts();
  final _complete = StreamController<void>.broadcast();
  final _failed = StreamController<void>.broadcast();
  final bool _checkedDispatch =
      kIsWeb || defaultTargetPlatform == TargetPlatform.android;
  int _configurationGeneration = 0;
  bool _disposed = false;
  bool _issued = false, _started = false;
  Completer<bool>? _startAcknowledgement;

  _PluginReferenceSpeech() {
    _tts.setStartHandler(() {
      if (!_checkedDispatch || !_issued || _started || _disposed) return;
      _started = true;
      final pending = _startAcknowledgement;
      if (pending != null && !pending.isCompleted) pending.complete(true);
    });
    _tts.setCompletionHandler(() {
      if (_disposed || _complete.isClosed) return;
      if (_checkedDispatch) {
        // A plugin end without a start for this issued request cannot be
        // used as evidence that any of the long transcript was played.
        if (!_issued || !_started) return;
        _retireDispatch();
      }
      _complete.add(null);
    });
    _tts.setErrorHandler((_) {
      if (_disposed || _failed.isClosed ||
          (_checkedDispatch && !_issued)) {
        return;
      }
      if (_checkedDispatch) _retireDispatch();
      _failed.add(null);
    });
    _tts.setCancelHandler(() {
      if (!_checkedDispatch || !_issued || _disposed || _failed.isClosed) return;
      _retireDispatch();
      _failed.add(null);
    });
  }

  void _retireDispatch() {
    _issued = false;
    _started = false;
    final pending = _startAcknowledgement;
    _startAcknowledgement = null;
    if (pending != null && !pending.isCompleted) pending.complete(false);
  }

  void _checkConfiguration(int generation) {
    if (_disposed || generation != _configurationGeneration) {
      throw StateError('Machine reading was retired.');
    }
  }

  void _checkSetup(dynamic result) {
    if (_checkedDispatch && result != 1) {
      throw StateError('Machine reading setup was not acknowledged.');
    }
  }

  @override
  Stream<void> get completed => _complete.stream;
  @override
  Stream<void> get failed => _failed.stream;
  @override
  Future<void> prepare(String language, double speed) async {
    final generation = ++_configurationGeneration;
    _retireDispatch();
    // Pinned flutter_tts 4.2.5 Android/Web explicitly acknowledge voice
    // availability and setup. Do not substitute a silent/default voice.
    if (_checkedDispatch) {
      final available = await _tts.isLanguageAvailable(language);
      _checkConfiguration(generation);
      if (available != true && (kIsWeb || available != 1)) {
        throw StateError('Selected machine voice is not available.');
      }
      // FlutterTts instances share a platform channel. This explicit play
      // request must retire any previous platform utterance before setup.
      final stopped = await _tts.stop();
      _checkConfiguration(generation);
      _checkSetup(stopped);
    }
    final selected = await _tts.setLanguage(language);
    _checkConfiguration(generation);
    _checkSetup(selected);
    final pitch = await _tts.setPitch(1.0);
    _checkConfiguration(generation);
    _checkSetup(pitch);
    final rate = await _tts.setSpeechRate(0.48 * speed);
    _checkConfiguration(generation);
    _checkSetup(rate);
  }
  @override
  Future<void> speak(String text) async {
    if (!_checkedDispatch) {
      // No assumptions about other platforms' dispatch contracts.
      final result = await _tts.speak(text);
      if (result != 1 && result != true) {
        throw StateError('Machine reading did not start.');
      }
      return;
    }

    final generation = _configurationGeneration;
    // A checked vocabulary utterance may have left the shared plugin in
    // await-completion mode. This route expects a short dispatch
    // acknowledgement and actual events for a potentially long transcript.
    final mode = await _tts.awaitSpeakCompletion(false);
    _checkConfiguration(generation);
    _checkSetup(mode);

    final start = Completer<bool>();
    _startAcknowledgement = start;
    _issued = true;
    _started = false;
    try {
      final result = await _tts.speak(text);
      _checkConfiguration(generation);
      // 4.2.5 Web's supported non-await speak returns null after dispatch;
      // Android reports positive dispatch. Neither is evidence of start.
      final dispatchAccepted = kIsWeb ? result == null
          : result == 1 || result == true;
      if (!dispatchAccepted || !await start.future) {
        throw StateError('Machine reading did not start.');
      }
      _checkConfiguration(generation);
    } catch (_) {
      if (generation == _configurationGeneration) _retireDispatch();
      rethrow;
    } finally {
      if (identical(_startAcknowledgement, start)) {
        _startAcknowledgement = null;
      }
    }
  }
  @override
  Future<void> stop() async {
    _configurationGeneration++;
    _retireDispatch();
    await _tts.stop();
  }
  @override
  Future<void> dispose() async {
    _disposed = true;
    _configurationGeneration++;
    _retireDispatch();
    await _complete.close();
    await _failed.close();
  }
}

enum _Source { original, machine, bundled, unavailable }

class ListeningTestScreen extends StatefulWidget {
  final ListeningTest test;
  final UserLease? launchLease;
  final int? targetPartNumber;
  // Kept for old callers. This public reference route never scores or times
  // an exam, even if an older link passes true.
  final bool isRealTest;
  final bool _originalPractice;

  /// Only a caller with independently approved, answer-free transcript
  /// material may supply it. The public catalog supplies none: do not derive
  /// it from the legacy transcript/evidence fields, or fetch missing material.
  final Map<int, String> approvedMachineTranscripts;
  final ListeningReferenceAudio Function()? audioFactory;
  final ListeningReferenceSpeech Function()? speechFactory;

  const ListeningTestScreen({
    super.key,
    required this.test,
    this.launchLease,
    this.targetPartNumber,
    this.isRealTest = false,
    this.approvedMachineTranscripts = const {},
    this.audioFactory,
    this.speechFactory,
  }) : _originalPractice = false;

  /// Only the original bundled practice can use the local score pathway.
  ListeningTestScreen.original({
    super.key,
    this.launchLease,
    this.speechFactory,
    this.audioFactory,
    String sourceId = ListeningOriginalPractice.id,
  }) : test = ListeningOriginalPractice.requireSource(sourceId),
       approvedMachineTranscripts = ListeningOriginalPractice.transcriptsForSource(sourceId),
       targetPartNumber = null,
       isRealTest = false,
       _originalPractice = true;

  @override
  State<ListeningTestScreen> createState() => _ListeningTestScreenState();
}

class _ListeningTestScreenState extends State<ListeningTestScreen> {
  late ListeningTest _test;
  late final UserLease _lease;
  bool _loading = false;
  String? _loadError;
  int _loadGeneration = 0;
  int _part = 0;
  final _answers = <String, String>{};
  final _controllers = <String, TextEditingController>{};
  final _fieldFocus = <String, FocusNode>{};
  final _questionKeys = <String, GlobalKey>{};
  final _scroll = ScrollController();

  _Source _source = _Source.unavailable;
  bool _playing = false, _starting = false, _prepared = false, _atEnd = false;
  bool _preferDeviceReading = false;
  bool _bundleResumeAccepted = false;
  String? _audioError;
  Duration _position = Duration.zero, _duration = Duration.zero;
  double _speed = 1;
  String _accent = 'en-GB';
  int _accentRevision = 0;
  bool _rateBusy = false, _accentBusy = false;
  bool _settingsOpen = false;
  int _mediaGeneration = 0;
  int _seeksInFlight = 0;
  Duration? _lastPlaybackPosition;
  int _advancingPlaybackSamples = 0;
  ListeningReferenceAudio? _audio;
  ListeningReferenceSpeech? _speech;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  Future<void> _retirement = Future<void>.value();

  final _heardParts = <int>{};
  bool _submitting = false, _saved = false, _saving = false;
  bool _reviewActive = false;
  bool _discardOpen = false;
  List<ListeningOriginalItem>? _submittedItems;
  ListeningOriginalReceipt? _receipt;

  bool get _current => mounted && _lease.isCurrent;
  bool get _isOriginal => widget._originalPractice &&
      ListeningOriginalPractice.isCanonical(widget.test);
  bool get _canAnswer => _current && !_submitting && _receipt == null &&
      (!_isOriginal || _heardParts.contains(_part) || _playing);
  bool get _canSubmit => _current && _isOriginal &&
      _heardParts.length == _test.sections.length &&
      !_submitting && _receipt == null;
  ListeningSection get _section => _test.sections[_part];

  @override
  void initState() {
    super.initState();
    _lease = widget.launchLease ?? UserScope.instance.capture();
    _lease.scope.addListener(_ownerChanged);
    _test = widget.test;
    if (!_current) return;
    _loadAccent();
    if (_test.sections.isEmpty) {
      _loadDetail();
    } else {
      _applyTest();
    }
  }

  void _ownerChanged() {
    if (_lease.isCurrent || !mounted) return;
    _loadGeneration++;
    _invalidateMedia();
    _answers.clear();
    _heardParts.clear();
    _submittedItems = null;
    _receipt = null;
    _saved = false;
    _reviewActive = false;
    for (final controller in _controllers.values) {
      controller.clear();
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {});
  }

  Future<void> _loadAccent() async {
    final revision = _accentRevision;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('studydeck_listening_accent');
      if (_current && revision == _accentRevision && saved != null &&
          (saved == 'en-GB' || saved == 'en-US')) {
        setState(() => _accent = saved);
      }
    } catch (_) {}
  }

  void _applyTest() {
    final target = _test.sections.indexWhere(
        (section) => section.partNumber == widget.targetPartNumber);
    _part = target < 0 ? 0 : target;
    _source = _defaultSource;
  }

  Future<void> _loadDetail({bool retry = false}) async {
    if (!_current || _loading) return;
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final loaded = await ListeningService.effective
          .fetchTestDetail(widget.test, forceRefresh: retry);
      if (!_current || generation != _loadGeneration) return;
      if (loaded.id != widget.test.id || loaded.sections.isEmpty) {
        throw const FormatException('Missing reference test.');
      }
      setState(() {
        _test = loaded;
        _loading = false;
        _applyTest();
      });
    } catch (_) {
      if (!_current || generation != _loadGeneration) return;
      setState(() {
        _loadError = 'Không thể tải nội dung đề nghe từ máy chủ.';
        _loading = false;
      });
    }
  }

  String? get _originalUrl {
    if (_test.sections.isEmpty) return null;
    final value = _section.resolvedAudioUrl;
    final uri = value == null ? null : Uri.tryParse(value);
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty
        ? value : null;
  }

  String? get _machineText {
    if (_test.sections.isEmpty) return null;
    final part = _section.partNumber;
    if (_test.sections.where((s) => s.partNumber == part).length != 1) {
      return null;
    }
    final text = widget.approvedMachineTranscripts[part]?.trim();
    // No silent truncation or substitution. Long material cannot be assumed
    // playable by all device TTS engines; retain the unavailable state.
    return text != null && text.isNotEmpty && text.length <= 3500 ? text : null;
  }

  String? get _bundledReference {
    if (!_isOriginal || _test.sections.isEmpty) return null;
    final relative = ListeningOriginalAudio.assetFor(_test.id, _section.partNumber);
    return relative == null ? null : 'asset:$relative';
  }

  _Source get _defaultSource {
    if (_bundledReference != null) {
      return _preferDeviceReading && _machineText != null
          ? _Source.machine : _Source.bundled;
    }
    return _originalUrl != null ? _Source.original
        : _machineText != null ? _Source.machine : _Source.unavailable;
  }

  bool _isAudioSource(_Source mode) =>
      mode == _Source.original || mode == _Source.bundled;

  bool _validMedia(int generation, _Source source) =>
      _current && generation == _mediaGeneration && source == _source;

  Future<void> _ignore(Future<void>? action) async {
    try { await action?.timeout(const Duration(seconds: 2)); } catch (_) {}
  }

  void _resetPlaybackEvidence() {
    _lastPlaybackPosition = null;
    _advancingPlaybackSamples = 0;
  }

  void _referencePlaybackPosition(Duration value) {
    // Only accepted original-audio playback in the ordinary reference
    // screen. A position is not elapsed study time: it can seek or jump.
    // The shared tracker credits only its independent monotonic clock.
    if (_isOriginal || _source != _Source.original || !_playing ||
        _starting || _atEnd || _rateBusy || _seeksInFlight != 0 ||
        value < Duration.zero ||
        (_duration > Duration.zero && value > _duration)) {
      _resetPlaybackEvidence();
      return;
    }
    final previous = _lastPlaybackPosition;
    _lastPlaybackPosition = value;
    if (previous == null) return;
    final advance = value - previous;
    // Require successive small actual progress notifications. An isolated
    // jump, duplicate position, backwards seek or stalled stream is not
    // evidence of continuous playback. Normal UI gestures retain the
    // ordinary five-minute idle grace; this does not change that policy.
    if (advance <= Duration.zero || advance > const Duration(seconds: 15)) {
      _advancingPlaybackSamples = 0;
      return;
    }
    _advancingPlaybackSamples++;
    if (_advancingPlaybackSamples < 2) return;
    if (!StudyTimeRoutePhase.reportPlaybackActivity(context, _lease)) {
      _resetPlaybackEvidence();
    }
  }

  void _invalidateMedia() {
    _mediaGeneration++;
    _seeksInFlight = 0;
    _resetPlaybackEvidence();
    final audio = _audio;
    final speech = _speech;
    _audio = null;
    _speech = null;
    _playing = false;
    _starting = false;
    _prepared = false;
    _atEnd = false;
    _bundleResumeAccepted = false;
    _position = Duration.zero;
    _duration = Duration.zero;
    for (final sub in _subscriptions) {
      unawaited(sub.cancel().catchError((Object _) {}));
    }
    _subscriptions.clear();
    // The plugin stop call invalidates desired playback before awaiting it.
    final stoppingAudio = _ignore(audio?.stop());
    final stoppingSpeech = _ignore(speech?.stop());
    final previous = _retirement;
    _retirement = Future.wait<void>([previous, stoppingAudio, stoppingSpeech])
        .then((_) async {
      await _ignore(audio?.dispose());
      await _ignore(speech?.dispose());
    });
  }

  void _switchPart(int index) {
    if (!_current || _submitting || _receipt != null || index == _part ||
        index < 0 || index >= _test.sections.length) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    _invalidateMedia();
    setState(() {
      _part = index;
      _source = _defaultSource;
      _audioError = null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _switchSource() {
    if (!_current || _machineText == null || _submitting || _receipt != null) return;
    final bundled = _bundledReference != null;
    if (!bundled && _originalUrl == null) return;
    final next = bundled
        ? (_source == _Source.bundled ? _Source.machine : _Source.bundled)
        : (_source == _Source.original ? _Source.machine : _Source.original);
    _invalidateMedia();
    setState(() {
      _source = next;
      if (bundled) _preferDeviceReading = next == _Source.machine;
      _audioError = null;
    });
    // Selecting a source is not consent to begin playback.
  }

  void _mediaFailure(int generation, _Source source) {
    if (!_validMedia(generation, source)) return;
    _invalidateMedia();
    setState(() => _audioError = source == _Source.original
        ? 'Không phát được âm thanh gốc.'
        : source == _Source.bundled
            ? 'Không phát được bản đọc có sẵn.'
            : 'Không phát được bản đọc máy.');
  }

  Future<void> _toggle() async {
    if (!_current || _starting || _source == _Source.unavailable ||
        _receipt != null || _submitting) {
      return;
    }
    final mode = _source;
    final generation = _mediaGeneration;
    _resetPlaybackEvidence();
    if (_playing) {
      if (mode == _Source.machine) {
        _invalidateMedia();
        setState(() {});
      } else {
        setState(() => _starting = true);
        try {
          await _audio?.pause().timeout(const Duration(seconds: 3));
          if (_validMedia(generation, mode)) setState(() => _playing = false);
        } catch (_) { _mediaFailure(generation, mode); }
        finally {
          if (_validMedia(generation, mode)) setState(() => _starting = false);
        }
      }
      return;
    }
    setState(() {
      _starting = true;
      _audioError = null;
    });
    try {
      await _retirement;
      if (!_validMedia(generation, mode)) return;
      if (_isAudioSource(mode)) {
        final url = mode == _Source.bundled ? _bundledReference : _originalUrl;
        if (url == null) throw StateError('Missing recording');
        final player = _audio ??=
            widget.audioFactory?.call() ?? _PluginReferenceAudio();
        bool current() => _validMedia(generation, mode) && identical(_audio, player);
        if (_subscriptions.isEmpty) {
          _subscriptions.addAll([
            player.duration.listen((value) {
              if (current() && value > Duration.zero) setState(() => _duration = value);
            }),
            player.position.listen((value) {
              if (current() && !_atEnd) {
                _referencePlaybackPosition(value);
                setState(() => _position = value);
              }
            }),
            player.completed.listen((_) {
              if (current()) {
                // A bundled practice earns heard-Part evidence only after an
                // accepted resume, while the same playback is still active.
                // Duration/position notifications or stopped media do not count.
                if (mode == _Source.bundled &&
                    (!_bundleResumeAccepted || !_playing)) {
                  return;
                }
                _resetPlaybackEvidence();
                setState(() {
                  _playing = false;
                  _atEnd = true;
                  if (_duration > Duration.zero) _position = _duration;
                  if (mode == _Source.bundled) _heardParts.add(_part);
                  _bundleResumeAccepted = false;
                });
              }
            }),
          ]);
        }
        if (!_prepared || _atEnd) {
          _atEnd = false;
          _bundleResumeAccepted = false;
          _position = Duration.zero;
          await player.prepare(url).timeout(const Duration(seconds: 15));
          if (!current()) return;
          _prepared = true;
        }
        await player.setRate(_speed).timeout(const Duration(seconds: 3));
        if (!current()) return;
        await player.resume().timeout(const Duration(seconds: 5));
        if (!current()) return;
        setState(() {
          _playing = !_atEnd;
          _bundleResumeAccepted = mode == _Source.bundled && _playing;
        });
      } else {
        final text = _machineText;
        if (text == null) throw StateError('Missing approved transcript');
        // New explicit utterance; retire previous completed TTS instance.
        final old = _speech;
        if (old != null) {
          for (final sub in _subscriptions) { unawaited(sub.cancel().catchError((Object _) {})); }
          _subscriptions.clear();
          _speech = null;
          await _ignore(old.stop());
          await _ignore(old.dispose());
          if (!_validMedia(generation, mode)) return;
        }
        final speech = widget.speechFactory?.call() ?? _PluginReferenceSpeech();
        _speech = speech;
        bool current() => _validMedia(generation, mode) && identical(_speech, speech);
        var completed = false;
        var accepted = false;
        var speechIssued = false;
        final part = _part;
        void recordCompleted() {
          if (_isOriginal && accepted && completed && current()) {
            _heardParts.add(part);
          }
        }
        _subscriptions.addAll([
          speech.completed.listen((_) {
            // A completion emitted during voice setup belongs to no
            // utterance that we have requested. Never buffer it for the
            // next dispatch. A real end during an issued speak still
            // waits for acceptance before earning heard-Part evidence.
            if (!speechIssued || !current()) return;
            completed = true;
            setState(() {
              _playing = false;
              recordCompleted();
            });
          }),
          speech.failed.listen((_) {
            if (current()) _mediaFailure(generation, mode);
          }),
        ]);
        await speech.prepare(_accent, _speed).timeout(const Duration(seconds: 5));
        if (!current()) return;
        // Speech is only invoked after an explicit machine-reading play action.
        speechIssued = true;
        await speech.speak(text).timeout(const Duration(seconds: 8));
        if (!current()) return;
        accepted = true;
        setState(() {
          _playing = !completed;
          recordCompleted();
        });
      }
    } catch (_) {
      _mediaFailure(generation, mode);
    } finally {
      if (_validMedia(generation, mode)) setState(() => _starting = false);
    }
  }

  Future<void> _seek(Duration target) async {
    if (!_current || _source != _Source.original || !_prepared ||
        _duration <= Duration.zero || _starting || _audio == null) { return; }
    final generation = _mediaGeneration;
    final player = _audio!;
    final value = Duration(milliseconds: target.inMilliseconds.clamp(0, _duration.inMilliseconds).toInt());
    _seeksInFlight++;
    _resetPlaybackEvidence();
    try {
      await player.seek(value).timeout(const Duration(seconds: 3));
      if (_validMedia(generation, _Source.original) && identical(_audio, player)) {
        setState(() { _position = value; _atEnd = false; });
      }
    } catch (_) { _mediaFailure(generation, _Source.original); }
    finally {
      if (_validMedia(generation, _Source.original) && identical(_audio, player)) {
        _seeksInFlight--;
        _resetPlaybackEvidence();
      }
    }
  }

  Future<void> _changeSpeed(double rate) async {
    if (!_current || _starting || _rateBusy) return;
    _rateBusy = true;
    _resetPlaybackEvidence();
    final previous = _speed;
    final generation = _mediaGeneration;
    final source = _source;
    setState(() => _speed = rate);
    try {
      if (source == _Source.machine && _playing) {
        _invalidateMedia();
        setState(() {});
      } else if (_isAudioSource(source) && _audio != null) {
        try {
          await _audio!.setRate(rate).timeout(const Duration(seconds: 3));
        } catch (_) {
          if (mounted && _validMedia(generation, source) && _speed == rate) {
            setState(() => _speed = previous);
            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
              const SnackBar(content: Text('Không đổi được tốc độ phát.')));
          }
        }
      }
    } finally {
      _rateBusy = false;
    }
  }

  Future<void> _changeAccent(String accent) async {
    if (!_current || _source != _Source.machine || _starting || _accentBusy) return;
    _accentBusy = true;
    _accentRevision++;
    if (_playing) _invalidateMedia();
    setState(() => _accent = accent);
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_current && _accent == accent) {
        await prefs.setString('studydeck_listening_accent', accent);
      }
    } catch (_) {
      // The current session voice is usable even if its preference cannot save.
    } finally {
      _accentBusy = false;
    }
  }

  String _speedLabel(double speed) => speed == 1 ? '1x' : '${speed}x';

  Future<void> _settings() async {
    if (_settingsOpen || !_current || _source == _Source.unavailable || _starting) return;
    _settingsOpen = true;
    try {
      await _settingsSheet();
    } finally {
      _settingsOpen = false;
    }
  }

  Future<void> _settingsSheet() async {
    final mode = _source;
    final part = _part;
    FocusManager.instance.primaryFocus?.unfocus();
    var dismissed = false;
    bool valid(BuildContext sheetContext) => mounted && _current && !dismissed &&
        _settingsOpen && _part == part && _source == mode &&
        sheetContext.mounted && ModalRoute.of(sheetContext)?.isCurrent == true;
    void close(BuildContext sheetContext) {
      if (dismissed || !sheetContext.mounted ||
          ModalRoute.of(sheetContext)?.isCurrent != true) {
        return;
      }
      dismissed = true;
      Navigator.pop(sheetContext);
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, refresh) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(children: [
                  Expanded(child: Text('Cài đặt âm thanh', style: Theme.of(context).textTheme.titleLarge)),
                  IconButton(tooltip: 'Đóng cài đặt', onPressed: () => close(sheetContext),
                    icon: const Icon(Icons.close_rounded)),
                ]),
                if (mode == _Source.bundled) ...[
                  const Text(ListeningOriginalAudio.voiceLabel),
                  const SizedBox(height: 8),
                ],
                if (mode == _Source.machine) ...[
                  Text('Giọng đọc máy', style: Theme.of(context).textTheme.titleMedium),
                  Wrap(spacing: 8, children: [
                    for (final entry in const {'en-GB': 'UK', 'en-US': 'US'}.entries)
                      ChoiceChip(
                        label: Text(entry.value),
                        selected: _accent == entry.key,
                        onSelected: (_) async {
                          if (!valid(sheetContext)) return;
                          await _changeAccent(entry.key);
                          if (context.mounted && valid(sheetContext)) refresh(() {});
                        },
                      ),
                  ]),
                  const SizedBox(height: 8),
                ],
                Text('Tốc độ', style: Theme.of(context).textTheme.titleMedium),
                Wrap(spacing: 6, children: [
                  for (final rate in [0.75, 1.0, 1.25, 1.5])
                    ChoiceChip(
                      label: Text(_speedLabel(rate)),
                      selected: _speed == rate,
                      onSelected: (_) async {
                        if (!valid(sheetContext)) return;
                        await _changeSpeed(rate);
                        if (context.mounted && valid(sheetContext)) refresh(() {});
                      },
                    ),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _lease.scope.removeListener(_ownerChanged);
    _loadGeneration++;
    _invalidateMedia();
    for (final controller in _controllers.values) { controller.dispose(); }
    for (final focus in _fieldFocus.values) { focus.dispose(); }
    _scroll.dispose();
    super.dispose();
  }

  String _identity(int part, int index) => '$part:$index';

  int _partAnswered(int part) => List.generate(
      _test.sections[part].questions.length, (index) => _identity(part, index))
      .where((id) => _answers[id]?.trim().isNotEmpty ?? false).length;

  int get _answered => _answers.values.where((v) => v.trim().isNotEmpty).length;

  void _answer(String id, String value) {
    if (!_canAnswer) return;
    setState(() {
      if (value.trim().isEmpty) {
        _answers.remove(id);
      } else {
        _answers[id] = value;
      }
    });
  }

  Future<void> _submitOriginal() async {
    if (!_canSubmit) return;
    setState(() => _submitting = true);
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      final blank = _test.totalQuestions - _answered;
      if (blank > 0) {
        var decisionTaken = false;
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) {
            void decide(bool value) {
              // Both callbacks belong to this exact dialog, not the exercise
              // or a later submission confirmation. Retire before popping.
              if (decisionTaken || !dialogContext.mounted ||
                  ModalRoute.isCurrentOf(dialogContext) != true) {
                return;
              }
              decisionTaken = true;
              Navigator.pop(dialogContext, value);
            }

            return AlertDialog(
              title: const Text('Nộp bài nghe?'),
              content: Text('Còn $blank câu bỏ trống.'),
              actions: [
                TextButton(onPressed: () => decide(false),
                    child: const Text('Làm tiếp')),
                TextButton(onPressed: () => decide(true),
                    child: const Text('Nộp bài')),
              ],
            );
          },
        );
        // Back/barrier dismissal retires these actions as well.
        decisionTaken = true;
        if (confirmed != true) return;
      }
      if (!_current) return;
      final items = ListeningOriginalPractice.grade(_answers, sourceId: _test.id);
      final receipt = ListeningOriginalReceipt.fromItems(items, sourceId: _test.id);
      _invalidateMedia();
      setState(() {
        _submittedItems = items;
        _receipt = receipt;
      });
      await _saveOriginal();
    } finally {
      if (_current) setState(() => _submitting = false);
    }
  }

  Future<void> _saveOriginal() async {
    final receipt = _receipt;
    if (!_current || _saving || receipt == null || _lease.owner == null) return;
    setState(() => _saving = true);
    var saved = false;
    try {
      saved = await receipt.saveSubmission(_lease);
    } catch (_) {
      // Do not claim a receipt when the local transaction fails.
    } finally {
      if (_current && identical(receipt, _receipt)) {
        setState(() {
          _saving = false;
          _saved = saved;
        });
      }
    }
  }

  void _retryOriginal() {
    if (!_current || _saving) return;
    _invalidateMedia();
    setState(() {
      _answers.clear();
      for (final controller in _controllers.values) {
        controller.clear();
      }
      _heardParts.clear();
      _part = 0;
      _source = _defaultSource;
      _audioError = null;
      _submittedItems = null;
      _receipt = null;
      _saved = false;
      _submitting = false;
      _reviewActive = false;
    });
  }

  String _clock(Duration value) =>
      '${value.inMinutes.toString().padLeft(2, '0')}:${(value.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) => StudyTimeRoutePhase(
        active: _current && !_loading && _loadError == null &&
            _test.sections.isNotEmpty && (_receipt == null || _reviewActive),
        child: _receipt != null && _submittedItems != null
            ? ListeningOriginalSummary(
                items: _submittedItems!,
                receipt: _receipt!,
                current: _current,
                saved: _saved,
                saving: _saving,
                guest: _lease.owner == null,
                onSave: _saveOriginal,
                onRetry: _retryOriginal,
                onReviewChanged: (value) {
                  if (_current) setState(() => _reviewActive = value);
                },
              )
            : _buildReferencePage(context),
      );

  bool get _hasReferenceEdits => _current && !_isOriginal &&
      _receipt == null && _answers.isNotEmpty;

  Future<void> _confirmDiscard() async {
    if (!_hasReferenceEdits || _discardOpen) return;
    final editorRoute = ModalRoute.of(context);
    if (editorRoute?.isCurrent != true) return;
    _discardOpen = true;
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      var responded = false;
      final leave = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          final dialogRoute = ModalRoute.of(dialogContext);
          void respond(bool value) {
            // Queued callbacks can only dismiss their own confirmation,
            // never the exercise below or a later route.
            if (responded || !dialogContext.mounted ||
                dialogRoute?.isCurrent != true) {
              return;
            }
            responded = true;
            Navigator.of(dialogContext).pop(value);
          }
          return AlertDialog(
            title: const Text('Rời bài nghe?'),
            content: const Text(
                'Bài chỉ xem không chấm điểm hay lưu lựa chọn. Rời bài sẽ bỏ phần bạn đã điền.'),
            actions: [
              TextButton(onPressed: () => respond(false),
                  child: const Text('Làm tiếp')),
              TextButton(onPressed: () => respond(true),
                  child: const Text('Rời bài')),
            ],
          );
        },
      );
      responded = true;
      if (leave == true && mounted && editorRoute?.isCurrent == true) {
        // Ordinary route disposal retires media; no answer or score is saved.
        Navigator.of(context).pop();
      }
    } finally {
      _discardOpen = false;
    }
  }

  Widget _buildReferencePage(BuildContext context) {
    final title = _test.title.isEmpty ? 'Listening' : _test.title;
    final displayedPart = _part;
    return PopScope<void>(
      canPop: !_hasReferenceEdits,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_confirmDiscard());
      },
      child: Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(leading: const AppBackButton(tooltip: 'Đóng'), title: Text(title)),
      body: ResponsiveContent(
        child: !_current
            ? const Center(child: Text('Phiên đã đổi. Hãy quay lại danh sách đề.'))
            : _loading
                ? const Center(child: CustomLoading())
                : _test.sections.isEmpty || _loadError != null
                    ? Center(child: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(_loadError ?? 'Chưa có nội dung bài nghe.'),
                          TextButton(onPressed: () => _loadDetail(retry: true), child: const Text('Thử lại')),
                        ]),
                      ))
                    : SafeArea(child: _practice()),
      ),
      bottomNavigationBar: !_current || _loading || _test.sections.isEmpty || _loadError != null ||
          MediaQuery.viewInsetsOf(context).bottom > 0
          ? null
          : SafeArea(top: false, child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
              child: displayedPart + 1 < _test.sections.length
                  ? FilledButton(
                      onPressed: () {
                        // Both taps before repaint still belong to the same
                        // displayed Part, not to the newly selected one.
                        if (_part != displayedPart) return;
                        _switchPart(displayedPart + 1);
                      },
                      child: const Text('Part tiếp theo'),
                    )
                  : _isOriginal
                      ? FilledButton(
                          key: const ValueKey('original-listening-submit'),
                          onPressed: _canSubmit ? _submitOriginal : null,
                          child: const Text('Nộp bài'),
                        )
                      : OutlinedButton(onPressed: () => Navigator.maybePop(context), child: const Text('Về danh sách đề')),
            )),
      ),
    );
  }

  Widget _practice() {
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 4, runSpacing: 4, children: [
          for (var index = 0; index < _test.sections.length; index++)
            ChoiceChip(
              key: ValueKey('reference-part-$index'),
              label: Text('Part ${_test.sections[index].partNumber}'),
              selected: _part == index,
              onSelected: (_) => _switchPart(index),
            ),
        ]),
        const SizedBox(height: 4),
        Wrap(spacing: 8, runSpacing: 4, alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Part ${_section.partNumber} · Đã điền ${_partAnswered(_part)}/${_section.questions.length}'),
          Text(_isOriginal ? 'Có chấm' : 'Chỉ xem'),
        ]),
        const SizedBox(height: 4),
        LinearProgressIndicator(
          semanticsLabel: 'Tiến độ Part',
          value: _section.questions.isEmpty ? 0 : _partAnswered(_part) / _section.questions.length,
          minHeight: 5, color: Theme.of(context).progressIndicatorTheme.color,
          backgroundColor: AppColors.of(context).surfaceContainerHighest,
        ),
        const SizedBox(height: 4),
        Text('Đã làm: $_answered/${_test.totalQuestions}', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 6),
        _player(),
        if (_isOriginal) ...[
          const SizedBox(height: 4),
          Text('Đã nghe trọn vẹn ${_heardParts.length}/${_test.sections.length} Part',
              key: const ValueKey('original-listening-heard')),
          if (!_heardParts.contains(_part) && !_playing)
            const Text('Nghe bản đọc máy trước khi trả lời.'),
          if (_part == _test.sections.length - 1 && !_canSubmit)
            const Text('Nghe hết 4 Part để nộp bài.'),
        ],
      ]),
    );
    final questions = [
      if (_section.sectionTitle.trim().isNotEmpty)
        Text(_section.sectionTitle, style: Theme.of(context).textTheme.titleMedium),
      if (_section.sectionInstruction.trim().isNotEmpty)
        Padding(padding: const EdgeInsets.only(top: 4, bottom: 8),
            child: Text(_section.sectionInstruction)),
      for (var index = 0; index < _section.questions.length; index++)
        _question(index, _section.questions[index]),
      if (_section.questions.isEmpty) const Text('Chưa có câu hỏi cho Part này.'),
    ];
    return LayoutBuilder(builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      // On a 640dp viewport, the full player/progress header alone can
      // exceed the available body. Keep the existing single scroll view
      // whenever there is not enough room to pin it and show questions.
      final minPinnedBodyHeight = 600 * scale.clamp(1.0, 1.3);
      if (constraints.maxHeight < minPinnedBodyHeight || scale > 1.3) {
        return ListView(controller: _scroll, padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          children: [header, ...questions]);
      }
      return Column(children: [
        header,
        Expanded(child: ListView(controller: _scroll,
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 16), children: questions)),
      ]);
    });
  }

  Widget _player() {
    final colors = AppColors.of(context);
    final enabled = _source != _Source.unavailable;
    final seekable = _source == _Source.original && _prepared &&
        _duration > Duration.zero && !_starting;
    final fill = _audioError == null ? colors.secondaryContainer : colors.errorContainer;
    final ink = _audioError == null ? colors.onSecondaryContainer : colors.onErrorContainer;
    final title = _source == _Source.original ? 'Bản ghi gốc'
        : _source == _Source.bundled ? 'Bản đọc máy có sẵn'
        : _source == _Source.machine ? 'Bản đọc máy' : 'Chưa có âm thanh';
    final playLabel = _source == _Source.bundled ? 'Nghe bản đọc có sẵn'
        : _source == _Source.machine ? 'Nghe bản đọc máy' : 'Nghe bản ghi gốc';
    return Container(
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _audioError == null ? colors.outline : colors.error)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: ink))),
          if (enabled) IconButton(
            tooltip: 'Cài đặt âm thanh',
            onPressed: _starting ? null : _settings,
            icon: Icon(Icons.settings_outlined, color: ink),
          ),
        ]),
        if (_source == _Source.bundled)
          Text(ListeningOriginalAudio.voiceLabel, style: TextStyle(color: ink)),
        if (!enabled)
          Text('Phần này chưa có audio khả dụng. Không có bản đọc thay thế.',
              style: TextStyle(color: ink))
        else ...[
          if (_audioError != null)
            Row(children: [
              Expanded(child: Text(_audioError!, style: TextStyle(color: ink))),
              FilledButton(onPressed: _starting ? null : _toggle, child: const Text('Thử lại')),
            ])
          else
            Row(children: [
              IconButton(
                tooltip: _playing ? 'Tạm dừng' : playLabel,
                style: IconButton.styleFrom(backgroundColor: AppColors.green, foregroundColor: AppColors.ink),
                onPressed: _starting ? null : _toggle,
                icon: Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
              ),
              const SizedBox(width: 8),
              Expanded(child: _starting
                  ? Text('Đang chuẩn bị...', style: TextStyle(color: ink))
                  : _isAudioSource(_source) && _duration > Duration.zero
                      ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${_clock(_position)} / ${_clock(_duration)}', style: TextStyle(color: ink)),
                          if (_source == _Source.bundled)
                            LinearProgressIndicator(
                              semanticsLabel: 'Tiến độ bản đọc có sẵn',
                              value: (_position.inMilliseconds / _duration.inMilliseconds)
                                  .clamp(0.0, 1.0).toDouble(),
                              color: ink,
                              backgroundColor: fill,
                            )
                          else
                            Slider(
                              value: _position.inMilliseconds.toDouble().clamp(0, _duration.inMilliseconds.toDouble()).toDouble(),
                              max: _duration.inMilliseconds.toDouble(),
                              onChanged: seekable ? (v) => _seek(Duration(milliseconds: v.round())) : null,
                            ),
                        ])
                      : Text(_source == _Source.machine
                          ? (_playing ? 'Đang đọc máy' : playLabel)
                          : (_playing ? 'Đang phát' : playLabel), style: TextStyle(color: ink))),
            ]),
          if (seekable)
            Wrap(alignment: WrapAlignment.center, children: [
              IconButton(tooltip: 'Lùi 5s', icon: Icon(Icons.replay_5_rounded, color: ink),
                onPressed: () => _seek(_position - const Duration(seconds: 5))),
              IconButton(tooltip: 'Tiến 5s', icon: Icon(Icons.forward_5_rounded, color: ink),
                onPressed: () => _seek(_position + const Duration(seconds: 5))),
            ]),
          if (_bundledReference != null && _machineText != null)
            TextButton(
              onPressed: _switchSource,
              child: Text(_source == _Source.bundled
                  ? 'Chọn giọng đọc thiết bị' : 'Chọn bản đọc có sẵn',
                  style: TextStyle(color: ink)),
            )
          else if (_originalUrl != null && _machineText != null)
            TextButton(
              onPressed: _switchSource,
              child: Text(_source == _Source.original ? 'Chọn bản đọc máy' : 'Chọn bản ghi gốc',
                  style: TextStyle(color: ink)),
            ),
        ],
      ]),
    );
  }

  /// Only a uniquely labelled, explicit option code may be used as a
  /// matching dropdown value. Ambiguous source labels remain visible choices.
  List<({String value, String label})>? _verifiedOptions(List<String> options) {
    final values = <String>{};
    final result = <({String value, String label})>[];
    for (final option in options) {
      final match = RegExp(r'^([A-Za-z])\s*[.)\-:]\s*(.+)$').firstMatch(option.trim());
      if (match == null || match.group(2)!.trim().isEmpty) return null;
      final value = match.group(1)!.toUpperCase();
      if (!values.add(value)) return null;
      result.add((value: value, label: option));
    }
    return result.isEmpty ? null : result;
  }

  Widget _input(String id) {
    final controller = _controllers.putIfAbsent(id, () => TextEditingController(text: _answers[id] ?? ''));
    final focus = _fieldFocus.putIfAbsent(id, FocusNode.new);
    return TextField(
      key: ValueKey('reference-answer-$id'),
      controller: controller,
      focusNode: focus,
      enabled: _canAnswer,
      // No forced numeric keyboard: leading zero, spaces or words may be
      // valid unless the source explicitly supplies a verified input type.
      keyboardType: TextInputType.text,
      decoration: const InputDecoration(hintText: 'Nhập đáp án', contentPadding: EdgeInsets.all(10)),
      onChanged: (value) => _answer(id, value),
    );
  }

  Widget _gap(String id, ListeningQuestion q) {
    final exact = RegExp(r'\[' + q.questionNumber.toString() + r'\]').allMatches(q.questionText).toList();
    final underscores = RegExp(r'_{2,}').allMatches(q.questionText).toList();
    final match = exact.length == 1 ? exact.single
        : exact.isEmpty && underscores.length == 1 ? underscores.single : null;
    if (match == null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(q.questionText),
        const SizedBox(height: 6),
        _input(id),
      ]);
    }
    final before = q.questionText.substring(0, match.start).trim();
    final after = q.questionText.substring(match.end).trim();
    return LayoutBuilder(builder: (context, c) => Wrap(
      crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 6, children: [
        if (before.isNotEmpty) Text(before),
        SizedBox(width: c.maxWidth < 150 ? c.maxWidth : 150, child: _input(id)),
        if (after.isNotEmpty) Text(after),
      ],
    ));
  }

  Widget _question(int index, ListeningQuestion q) {
    final id = _identity(_part, index);
    final colors = AppColors.of(context);
    final options = (q.options ?? const <String>[]).where((value) => value.trim().isNotEmpty).toList();
    final verified = _verifiedOptions(options);
    final values = verified ?? [
      for (var i = 0; i < options.length; i++) (value: 'option:$i', label: options[i]),
    ];
    Widget input;
    if (q.type == QuestionType.gapFill) {
      input = _gap(id, q);
      if (options.isNotEmpty) {
        // A supplied word bank is reference content, not a guessed selection.
        input = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          input,
          const SizedBox(height: 6),
          for (final choice in options) Text(choice),
        ]);
      }
    } else if (options.isEmpty) {
      input = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(q.questionText),
        const SizedBox(height: 6),
        const Text('Chưa có lựa chọn cho câu này.'),
      ]);
    } else if (q.type == QuestionType.matching && verified != null) {
      input = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(q.questionText),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          key: ValueKey('reference-matching-$id'),
          initialValue: values.any((item) => item.value == _answers[id]) ? _answers[id] : null,
          isExpanded: true,
          itemHeight: null,
          decoration: const InputDecoration(hintText: 'Chọn đáp án'),
          selectedItemBuilder: (_) => [for (final option in values)
            Align(alignment: Alignment.centerLeft,
              child: Text(option.label, maxLines: 1, overflow: TextOverflow.ellipsis))],
          items: [for (final option in values)
            DropdownMenuItem(value: option.value,
                child: Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: Text(option.label)))],
          onChanged: _canAnswer ? (value) { if (value != null) _answer(id, value); } : null,
        ),
      ]);
    } else {
      input = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(q.questionText),
        const SizedBox(height: 6),
        for (final option in values)
          Container(
            margin: const EdgeInsets.only(bottom: 5),
            decoration: BoxDecoration(
              color: _answers[id] == option.value ? colors.primaryContainer : colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: colors.outline),
            ),
            child: Material(color: Colors.transparent, child: InkWell(
              key: ValueKey('reference-option-$id-${option.value}'),
              onTap: _canAnswer ? () => _answer(id, option.value) : null,
              borderRadius: BorderRadius.circular(8),
              child: Padding(padding: const EdgeInsets.all(10),
                child: Row(children: [
                  Icon(_answers[id] == option.value ? Icons.radio_button_checked : Icons.radio_button_off,
                    color: _answers[id] == option.value ? colors.onPrimaryContainer : colors.onSurface),
                  const SizedBox(width: 8),
                  Expanded(child: Text(option.label, style: TextStyle(
                    color: _answers[id] == option.value ? colors.onPrimaryContainer : colors.onSurface))),
                ])),
            )),
          ),
      ]);
    }
    return Container(
      key: _questionKeys.putIfAbsent(id, GlobalKey.new),
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(10),
      decoration: LearnHub.surface(context, depth: 0, radius: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: _answers.containsKey(id) ? LearnHub.sky : colors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text('${q.questionNumber}', textAlign: TextAlign.center,
            style: TextStyle(color: _answers.containsKey(id) ? LearnHub.ink : colors.onSurface)),
        ),
        const SizedBox(width: 8),
        Expanded(child: input),
      ]),
    );
  }
}
