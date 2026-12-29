import '../../../../core/widgets/custom_loading.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../app/theme.dart';
import '../../../../app/routes/study_time_tracking.dart';
import '../../../../core/storage/user_scope.dart';
import '../../../../services/dictation_score_repository.dart';
import '../../../../services/listening_service.dart';
import '../models/dictation_model.dart';
import '../data/dictation_original_practice.dart';
import '../models/dictation_practice_evidence.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/learn_hub.dart';

class ListeningDictationScreen extends StatefulWidget {
  final DictationExercise? exercise;
  final UserLease? launchLease;
  /// A wrong-only child is for review, not a new original score.
  final bool isWrongReview;

  /// Low-level stop dependency for a deterministic media-race widget test.
  final Future<void> Function()? stopRecordedAudio;
  final Future<void> Function(String url, double speed)? playRecordedAudio;
  // Test seam: true means this exact bundled file completed, not just started.
  final Future<bool> Function(String asset, double speed)? playBundledAudio;

  const ListeningDictationScreen({
    super.key,
    this.exercise,
    this.launchLease,
    this.isWrongReview = false,
    this.stopRecordedAudio,
    this.playRecordedAudio,
    this.playBundledAudio,
  });

  @override
  State<ListeningDictationScreen> createState() =>
      _ListeningDictationScreenState();
}

class _ListeningDictationScreenState extends State<ListeningDictationScreen> {
  late DictationExercise _exercise;
  bool _isLoadingDetail = false;
  String? _loadError;
  late final AudioPlayer _audioPlayer = AudioPlayer();
  AudioPlayer? _bundledPlayer;
  Completer<bool>? _bundledCompletion;
  bool _deviceSpeechForOriginal = false;
  late final FlutterTts _flutterTts = FlutterTts();
  bool _mediaInitialized = false;
  final TextEditingController _inputController = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();
  StreamSubscription? _playerStateSub;

  int _currentIndex = 0;
  bool _isPlaying = false;
  bool _recordedRequested = false;
  bool _isSlow = false;
  bool _accentChanged = false;
  bool _voiceSettingsOpen = false;
  int _playbackGeneration = 0;
  String? _audioError;
  DictationSentence? _failedSentence;
  bool _failedSlow = false;
  bool _failedWasTts = false;
  final _ttsOverrides = <DictationSentence>{};
  // The receipt is a listening exercise's first checked response, not a text
  // guess. Only successful playback for this exact sentence in this session
  // can unlock it. Native media need only start; Web TTS must acknowledge its
  // supported completion contract to establish successful playback.
  final _heardGeneration = <DictationSentence, int>{};
  String? _bundledAsset(DictationSentence sentence) =>
      DictationOriginalPractice.assetFor(_exercise, sentence,
          wrongReview: widget.isWrongReview);

  bool _usesBundled(DictationSentence sentence) =>
      _bundledAsset(sentence) != null && !_deviceSpeechForOriginal;

  bool _isTts(DictationSentence sentence) =>
      !_usesBundled(sentence) &&
      (sentence.audioUrl?.trim().isNotEmpty != true ||
       _ttsOverrides.contains(sentence));

  String _audioSourceLabel(DictationSentence sentence) {
    if (_usesBundled(sentence)) return DictationOriginalPractice.sourceVoice;
    if (_isTts(sentence)) {
      return 'Giọng đọc hệ thống · ${_selectedAccent == 'en-GB' ? 'Anh–Anh' : 'Anh–Mỹ'}';
    }
    return 'Bản thu của bài học';
  }
  bool _showHint = false;
  bool _isChecked = false;
  bool _isRevealed = false;
  double _lastAccuracy = 0.0;
  bool _isFinished = false;


  String _selectedAccent = 'en-GB'; // 'en-GB' (UK) or 'en-US' (US)

  // Track progress and answers across sentences
  final Map<int, String> _userAnswers = {}; // editable drafts only
  final Map<int, String> _feedbackAnswers = {};
  final _originalFeedback = <int>{};
  final _revealedIndices = <int>{};
  final _evidence = DictationPracticeEvidence();
  bool _reviewOpening = false;
  late final UserLease _lease = widget.launchLease ?? UserScope.instance.capture();
  late final DictationScoreRepository _scores = DictationScoreRepository();
  DictationPracticeScore? _originalScore;
  DictationTextSnapshot? _systemTtsSnapshot, _originalSystemTtsSnapshot;
  DictationExercise? _systemTtsSnapshotRequest;
  int _systemTtsSnapshotRevision = 0;
  bool _nativeCompletionUnavailable = false;
  bool _savingSystemTts = false, _systemTtsSaveFailed = false;
  bool _expired = false;
  bool _savingScore = false, _scoreSaved = false, _saveFailed = false;
  bool get _current => !_expired && _lease.isCurrent;

  bool _isActivePlayback(int generation) =>
      mounted && _current && generation == _playbackGeneration;

  @override
  void initState() {
    super.initState();
    _lease.scope.addListener(_accountChanged);
    _exercise = widget.exercise ??
        const DictationExercise(
          id: '',
          title: 'Chép chính tả',
          bandLevel: 'Band 6.0 - 7.5',
          sourceTopic: '',
          durationMinutes: 5,
          sentences: [],
        );
    if (!_current) {
      _expired = true;
      return;
    }
    _mediaInitialized = true;
    _initAudioPlayer();
    _initTts();

    if (_exercise.sentences.isNotEmpty) {
      _prepareSystemTtsSnapshot(_exercise);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _bundledAsset(_exercise.sentences.first) == null) {
          _playCurrentSentence(isSlow: _isSlow);
        }
      });
    } else {
      _loadExerciseDetail();
    }
  }

  void _discardSystemTtsSnapshot() {
    ++_systemTtsSnapshotRevision;
    _systemTtsSnapshot = null;
    _systemTtsSnapshotRequest = null;
  }

  /// Optional current-source proof must never delay ordinary practice. One
  /// bounded exact lookup per materialized exercise; archive/wrong-only,
  /// missing row identity and guest sessions have no companion source.
  void _prepareSystemTtsSnapshot(DictationExercise exercise) {
    if (!_current || _lease.owner == null || widget.isWrongReview ||
        _isFinished || identical(_systemTtsSnapshotRequest, exercise) ||
        exercise.id.isEmpty ||
        exercise.declaredTotalSentences != exercise.sentences.length ||
        exercise.sentences.isEmpty ||
        exercise.sentences.any((sentence) =>
            sentence.sourceRowId == null || sentence.sourceRowId! <= 0 ||
            sentence.sourceExerciseId != exercise.id ||
            _bundledAsset(sentence) != null)) {
      return;
    }
    _systemTtsSnapshotRequest = exercise;
    final revision = ++_systemTtsSnapshotRevision;
    unawaited(_fetchSystemTtsSnapshot(exercise, revision));
  }

  Future<void> _fetchSystemTtsSnapshot(DictationExercise exercise, int revision) async {
    try {
      final snapshot = await ListeningService.effective
          .fetchCurrentDictationTextSnapshot(exercise.id, _lease);
      if (mounted && _current && !_isFinished &&
          revision == _systemTtsSnapshotRevision &&
          identical(_exercise, exercise) && snapshot.matchesExercise(exercise)) {
        _systemTtsSnapshot = snapshot;
      }
    } catch (_) {
      // Source evidence is optional. A failed/unavailable source lookup does
      // not invent progress or block the independent existing first score.
    }
  }

  Future<void> _loadExerciseDetail({bool forceRefresh = false}) async {
    if (!_current) return;
    setState(() {
      _isLoadingDetail = true;
      _loadError = null;
    });
    try {
      DictationExercise target = _exercise;
      if (target.id.isEmpty) {
        final list = await ListeningService.effective
            .fetchDictationExercises(forceRefresh: forceRefresh);
        if (list.isEmpty) {
          throw const FormatException('No dictation exercises on server.');
        }
        target = list.first;
      }
      final detailed = await ListeningService.effective
          .fetchDictationDetail(target, forceRefresh: forceRefresh)
          .timeout(const Duration(seconds: 30));
      if (!mounted || !_current) return;
      setState(() {
        _discardSystemTtsSnapshot();
        _exercise = detailed;
        _isLoadingDetail = false;
      });
      _prepareSystemTtsSnapshot(detailed);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _current && _exercise.sentences.isNotEmpty) {
          _playCurrentSentence(isSlow: false);
        }
      });
    } catch (_) {
      if (!mounted || !_current) return;
      setState(() {
        _loadError = 'Không thể tải nội dung bài chép chính tả từ máy chủ.';
        _isLoadingDetail = false;
      });
    }
  }

  void _accountChanged() {
    if (!mounted || _current || _expired) return;
    setState(() {
      _expired = true;
      _userAnswers.clear();
      _feedbackAnswers.clear();
      _originalFeedback.clear();
      _revealedIndices.clear();
      _evidence.clear();
      _originalScore = null;
      _originalSystemTtsSnapshot = null;
      _discardSystemTtsSnapshot();
      _savingSystemTts = false;
      _systemTtsSaveFailed = false;
      _audioError = null;
      _failedSentence = null;
      _ttsOverrides.clear();
      _heardGeneration.clear();
      _inputController.clear();
    });
    unawaited(_stopAllAudio());
  }

  void _initAudioPlayer() {
    _playerStateSub = _audioPlayer.onPlayerStateChanged.listen((state) {
      if (!mounted || !_current || !_recordedRequested) return;
      if (state == PlayerState.completed || state == PlayerState.stopped) {
        setState(() => _isPlaying = false);
      } else if (state == PlayerState.playing) {
        setState(() => _isPlaying = true);
      }
    });
  }

  Future<void> _initTts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('studydeck_listening_accent');
      if (!_accentChanged && saved != null && (saved == 'en-GB' || saved == 'en-US')) {
        _selectedAccent = saved;
      }

      await _flutterTts.setLanguage(_selectedAccent);
      await _flutterTts.setPitch(1.0);
      await _flutterTts.setSpeechRate(0.46);

      _flutterTts.setCompletionHandler(() {
        if (mounted && _current) setState(() => _isPlaying = false);
      });
    } catch (_) {
      // Graceful fallback if TTS fails on specific hardware
    }
  }

  @override
  void dispose() {
    _lease.scope.removeListener(_accountChanged);
    ++_playbackGeneration;
    _playerStateSub?.cancel();
    unawaited(_stopBundledPlayback());
    if (_mediaInitialized) {
      _audioPlayer.dispose();
      try {
        _flutterTts.stop();
      } catch (_) {}
    }
    _inputController.dispose();
    _inputFocusNode.dispose();
    super.dispose();
  }

  void _unfocus() {
    if (_inputFocusNode.hasFocus) {
      _inputFocusNode.unfocus();
    }
    FocusManager.instance.primaryFocus?.unfocus();
  }

  Future<void> _stopBundledPlayback() async {
    final player = _bundledPlayer;
    final completion = _bundledCompletion;
    _bundledPlayer = null;
    _bundledCompletion = null;
    if (completion != null && !completion.isCompleted) {
      completion.complete(false);
    }
    if (player != null) {
      try {
        await player.stop().timeout(const Duration(seconds: 1));
      } catch (_) {}
      try {
        await player.dispose().timeout(const Duration(seconds: 1));
      } catch (_) {}
    }
  }

  Future<void> _stopAllAudio({int? generation}) async {
    if (generation == null) _evidence.cancelPlayback(_playbackGeneration);
    final request = generation ?? ++_playbackGeneration;
    if (_bundledPlayer != null || _bundledCompletion != null) {
      await _stopBundledPlayback();
      if (request != _playbackGeneration) return;
    }
    // A TTS-only lesson has never started the independent recorded player.
    // Waiting for its native initialization/stop can strand valid speech.
    if (_recordedRequested || widget.stopRecordedAudio != null) {
      try {
        await (widget.stopRecordedAudio ?? _audioPlayer.stop)();
      } catch (_) {}
      if (request != _playbackGeneration) return;
      _recordedRequested = false;
    }
    // A delayed stop belonging to a previous sentence must not launch any
    // additional TTS commands after a newer request has taken ownership.
    if (request != _playbackGeneration) return;
    try {
      await _flutterTts.stop();
    } catch (_) {}
    if (mounted && request == _playbackGeneration) {
      setState(() => _isPlaying = false);
    }
  }

  void _playCurrentSentence({required bool isSlow}) {
    if (!_current || _isFinished || _exercise.sentences.isEmpty) return;
    unawaited(
      _playSentence(_exercise.sentences[_currentIndex], isSlow: isSlow),
    );
  }

  void _playSpecificSentence(DictationSentence sentence) {
    if (!_current) return;
    unawaited(_playSentence(sentence, isSlow: false));
  }

  Future<void> _playSentence(DictationSentence sentence,
      {required bool isSlow}) async {
    _evidence.cancelPlayback(_playbackGeneration);
    final generation = ++_playbackGeneration;
    final speed = isSlow ? 0.75 : 1.0;
    final useTts = _isTts(sentence);
    final bundled = _usesBundled(sentence) ? _bundledAsset(sentence) : null;
    final index = _exercise.sentences.indexOf(sentence);
    // Capture before any playback awaits. A later source response must not
    // retrospectively qualify an already started utterance/first check.
    final candidateSource = _systemTtsSnapshot;
    final proofSource = !_isFinished && !widget.isWrongReview &&
            candidateSource?.matchesExercise(_exercise) == true
        ? candidateSource : null;
    if (mounted && _current) {
      setState(() {
        _audioError = null;
        _failedSentence = null;
      });
    }
    final stopping = _stopAllAudio(generation: generation);
    if (kIsWeb && useTts && bundled == null) {
      try {
        await stopping.timeout(const Duration(seconds: 5));
      } on TimeoutException {
        _markAudioFailure(sentence, isSlow: isSlow, wasTts: true,
            generation: generation, ttsMessage: _webTtsTimeoutMessage);
        return;
      }
    } else {
      await stopping;
    }
    if (!_isActivePlayback(generation)) return;
    if (!_isFinished && !widget.isWrongReview && index >= 0) {
      _evidence.beginPlayback(index, generation, systemTts: useTts && bundled == null);
    }

    if (bundled != null) {
      await _playBundledSentence(sentence, bundled, speed,
          generation: generation, isSlow: isSlow);
      return;
    }

    if (!useTts) {
      _recordedRequested = true;
      try {
        final url = sentence.audioUrl!.trim();
        if (widget.playRecordedAudio != null) {
          await widget.playRecordedAudio!(url, speed);
        } else {
          await _audioPlayer.setPlaybackRate(speed);
          if (!_isActivePlayback(generation)) return;
          await _audioPlayer.play(UrlSource(url));
        }
        if (_isActivePlayback(generation)) {
          setState(() {
            _isPlaying = true;
            _heardGeneration.putIfAbsent(sentence, () => generation);
          });
        }
        return;
      } catch (_) {
        // A failed recording must not silently become synthetic speech.
        _markAudioFailure(sentence, isSlow: isSlow, wasTts: false,
            generation: generation);
        return;
      }
    }

    if (_isActivePlayback(generation)) {
      await _speakTts(sentence, isSlow: isSlow, generation: generation,
          index: index, proofSource: proofSource);
    }
  }

  // A distinct player per exact request isolates late onComplete events from
  // stopped or superseded clips. Before completion, Check remains disabled.
  Future<void> _playBundledSentence(DictationSentence sentence, String asset,
      double speed, {required int generation, required bool isSlow}) async {
    AudioPlayer? player;
    StreamSubscription<void>? completed;
    StreamSubscription<PlayerState>? states;
    try {
      if (!_isActivePlayback(generation)) return;
      setState(() => _isPlaying = true);
      bool success;
      final injected = widget.playBundledAudio;
      if (injected != null) {
        success = await injected(asset, speed);
      } else {
        final active = AudioPlayer();
        player = active;
        _bundledPlayer = active;
        final completion = Completer<bool>();
        _bundledCompletion = completion;
        completed = active.onPlayerComplete.listen((_) {
          if (!completion.isCompleted) completion.complete(true);
        }, onError: (Object _) {
          if (!completion.isCompleted) completion.complete(false);
        });
        states = active.onPlayerStateChanged.listen((state) {
          // Explicit stop before completion is not listening evidence.
          if (state == PlayerState.stopped && !completion.isCompleted &&
              !_isActivePlayback(generation)) {
            completion.complete(false);
          }
        });
        await active.setReleaseMode(ReleaseMode.stop);
        if (!_isActivePlayback(generation)) return;
        await active.setSource(AssetSource(asset));
        if (!_isActivePlayback(generation)) return;
        await active.setPlaybackRate(speed);
        if (!_isActivePlayback(generation)) return;
        await active.resume();
        if (!_isActivePlayback(generation)) return;
        success = await completion.future.timeout(const Duration(seconds: 30));
      }
      if (!_isActivePlayback(generation)) return;
      if (success) {
        setState(() {
          _isPlaying = false;
          _heardGeneration.putIfAbsent(sentence, () => generation);
        });
      } else {
        _markAudioFailure(sentence, isSlow: isSlow, wasTts: false,
            wasBundled: true, generation: generation);
      }
    } catch (_) {
      _markAudioFailure(sentence, isSlow: isSlow, wasTts: false,
          wasBundled: true, generation: generation);
    } finally {
      await completed?.cancel();
      await states?.cancel();
      if (player != null && identical(_bundledPlayer, player)) {
        await _stopBundledPlayback();
      }
    }
  }

  void _markAudioFailure(DictationSentence sentence, {
    required bool isSlow,
    required bool wasTts,
    bool wasBundled = false,
    required int generation,
    String? ttsMessage,
  }) {
    if (!_isActivePlayback(generation)) return;
    _evidence.markPlaybackFailed(_exercise.sentences.indexOf(sentence), generation);
    setState(() {
      _isPlaying = false;
      _audioError = wasTts
          ? ttsMessage ?? 'Chưa phát được giọng đọc hệ thống.'
          : wasBundled
              ? 'Chưa phát được bản đọc máy có sẵn.'
              : 'Chưa phát được bản thu của câu này.';
      _failedSentence = sentence;
      _failedSlow = isSlow;
      _failedWasTts = wasTts;
      // If this request was our only successful start and now failed, revoke
      // it. A different sentence or an older successful replay is unaffected.
      if (_heardGeneration[sentence] == generation) {
        _heardGeneration.remove(sentence);
      }
    });
  }

  static const _webTtsTimeoutMessage =
      'Bộ đọc trên trình duyệt không phản hồi. Thử nghe lại hoặc đổi giọng.';

  Future<T> _boundedWebTtsSetup<T>(Future<T> command) => kIsWeb
      ? command.timeout(const Duration(seconds: 5))
      : command;

  String get _webVoiceUnavailableMessage =>
      'Chưa chọn được giọng ${_selectedAccent == 'en-GB' ? 'Anh–Anh' : 'Anh–Mỹ'} '
      'trên trình duyệt. Hãy thử đổi giọng trong cài đặt.';

  Future<void> _speakTts(DictationSentence sentence,
      {required bool isSlow, required int generation, required int index,
      DictationTextSnapshot? proofSource}) async {
    if (!_isActivePlayback(generation)) return;
    var nativeCompletionConfirmed = false;
    try {
      // _playSentence already stopped the old backend for this generation.
      final available = await _boundedWebTtsSetup(
          _flutterTts.isLanguageAvailable(_selectedAccent));
      if (!_isActivePlayback(generation)) return;
      if (kIsWeb && available != true) {
        _markAudioFailure(sentence, isSlow: isSlow, wasTts: true,
            generation: generation, ttsMessage: _webVoiceUnavailableMessage);
        return;
      }
      if (!kIsWeb && (available == false || available == 0 || available == null)) {
        throw StateError('Speech language unavailable');
      }
      final language = await _boundedWebTtsSetup(
          _flutterTts.setLanguage(_selectedAccent));
      if (!_isActivePlayback(generation)) return;
      if (language == false || language == 0) {
        if (kIsWeb) {
          _markAudioFailure(sentence, isSlow: isSlow, wasTts: true,
              generation: generation, ttsMessage: _webVoiceUnavailableMessage);
          return;
        }
        throw StateError('Speech language unavailable');
      }
      await _boundedWebTtsSetup(
          _flutterTts.setSpeechRate(isSlow ? 0.30 : 0.46));
      if (!_isActivePlayback(generation)) return;
      // Existing Web contract already awaits the utterance's onEnd. On
      // Android, pinned flutter_tts uses 1 for completion only after the
      // explicit awaitSpeakCompletion(true) ACK and language selection ACK.
      // Dispatch alone (or an unsupported native platform) stays base-only.
      final wantsAndroidProof = !kIsWeb && proofSource != null &&
          defaultTargetPlatform == TargetPlatform.android &&
          !_nativeCompletionUnavailable &&
          (available == true || available == 1) && language == 1;
      if (wantsAndroidProof) {
        try {
          nativeCompletionConfirmed = await _flutterTts.awaitSpeakCompletion(true)
              .timeout(const Duration(seconds: 2)) == 1;
        } catch (_) {
          nativeCompletionConfirmed = false;
        }
        if (!_isActivePlayback(generation)) return;
        if (!nativeCompletionConfirmed) {
          _nativeCompletionUnavailable = true;
          // Preserve existing ordinary native behavior; not a completion ACK.
          await _flutterTts.awaitSpeakCompletion(false);
        }
      } else {
        final completionEnabled = await _boundedWebTtsSetup(
            _flutterTts.awaitSpeakCompletion(kIsWeb));
        if (!_isActivePlayback(generation)) return;
        if (kIsWeb && completionEnabled != 1) {
          throw StateError('Browser speech unavailable');
        }
      }
      if (!_isActivePlayback(generation)) return;
      setState(() => _isPlaying = true);
      _flutterTts.setErrorHandler((_) => _markAudioFailure(
          sentence, isSlow: isSlow, wasTts: true, generation: generation));
      final speech = _flutterTts.speak(sentence.targetText);
      final result = kIsWeb
          ? await speech.timeout(const Duration(seconds: 60))
          : nativeCompletionConfirmed
              ? await speech.timeout(const Duration(seconds: 30))
              : await speech;
      // flutter_tts Web returns null on utterance completion only after
      // language availability and awaitSpeakCompletion acknowledged above.
      if (result != 1 && !(kIsWeb && result == null)) {
        _markAudioFailure(sentence, isSlow: isSlow, wasTts: true,
            generation: generation);
      } else if (_isActivePlayback(generation) &&
          _failedSentence != sentence) {
        setState(() {
          _heardGeneration.putIfAbsent(sentence, () => generation);
          if (kIsWeb || nativeCompletionConfirmed) _isPlaying = false;
        });
        if (proofSource?.matchesExercise(_exercise) == true &&
            index >= 0 && !_isFinished && !widget.isWrongReview) {
          _evidence.confirmSystemTtsCompletion(index, generation,
              confirmedByPlugin: kIsWeb || nativeCompletionConfirmed);
        }
      }
    } on TimeoutException {
      if (_isActivePlayback(generation) && nativeCompletionConfirmed) {
        _nativeCompletionUnavailable = true;
      }
      _markAudioFailure(sentence, isSlow: isSlow, wasTts: true,
          generation: generation,
          ttsMessage: kIsWeb ? _webTtsTimeoutMessage : null);
      // Retire only the still-current timed-out request. A late browser
      // completion cannot unlock checking, and a later retry owns its lease.
      if (kIsWeb && _isActivePlayback(generation)) {
        unawaited(_stopAllAudio(generation: generation)
            .timeout(const Duration(seconds: 2)).catchError((Object _) {}));
      }
    } catch (_) {
      _markAudioFailure(sentence, isSlow: isSlow, wasTts: true,
          generation: generation);
    }
  }

  Widget _audioFailure() {
    final sentence = _failedSentence;
    if (_audioError == null || sentence == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpace.s8),
        Semantics(
          liveRegion: true,
          child: Text(_audioError!,
              style: TextStyle(color: AppColors.of(context).error)),
        ),
        Wrap(
          spacing: AppSpace.s8,
          children: [
            TextButton(
                onPressed: () => _playSentence(sentence, isSlow: _failedSlow),
                child: const Text('Thử nghe lại')),
            if (!_failedWasTts)
              TextButton(
                onPressed: () {
                  setState(() {
                    if (_bundledAsset(sentence) != null) {
                      _deviceSpeechForOriginal = true;
                    } else {
                      _ttsOverrides.add(sentence);
                    }
                  });
                  unawaited(_playSentence(sentence, isSlow: _failedSlow));
                },
                child: const Text('Dùng giọng đọc hệ thống'),
              ),
            if (_failedWasTts && _bundledAsset(sentence) != null)
              TextButton(
                onPressed: () {
                  setState(() => _deviceSpeechForOriginal = false);
                  unawaited(_playSentence(sentence, isSlow: _failedSlow));
                },
                child: const Text('Dùng bản đọc máy có sẵn'),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _showVoiceSettings() async {
    if (_voiceSettingsOpen || !_current || _isFinished ||
        _exercise.sentences.isEmpty) {
      return;
    }
    // Coalesce repeated launcher taps and bind all dismissals to this sheet.
    _voiceSettingsOpen = true;
    final sentence = _exercise.sentences[_currentIndex];
    bool currentSentence() => mounted && _current && !_isFinished &&
        _currentIndex < _exercise.sentences.length &&
        identical(_exercise.sentences[_currentIndex], sentence);
    var dismissed = false;
    void dismiss(BuildContext sheetContext, [String? choice]) {
      if (dismissed || !sheetContext.mounted ||
          ModalRoute.of(sheetContext)?.isCurrent != true) {
        return;
      }
      dismissed = true;
      Navigator.pop<String>(sheetContext, choice);
    }
    try {
      final bundled = _bundledAsset(sentence) != null;
      final hasRecorded = !bundled && sentence.audioUrl?.trim().isNotEmpty == true;
      final selected = bundled && !_deviceSpeechForOriginal
          ? 'bundle'
          : hasRecorded && !_ttsOverrides.contains(sentence)
              ? 'recording'
              : _selectedAccent;
      // Three source choices plus the sheet header must remain reachable
      // at 320dp and enlarged text. Keep natural height, cap the sheet and
      // scroll its content rather than expanding the practice layout.
      _unfocus();
      final next = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        useSafeArea: true,
        constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .8),
        builder: (ctx) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpace.s16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Expanded(child: Text(hasRecorded ? 'Nguồn âm thanh' : 'Giọng đọc máy',
                      style: Theme.of(ctx).textTheme.titleLarge)),
                  IconButton(
                      tooltip: 'Đóng',
                      onPressed: () => dismiss(ctx),
                      icon: const Icon(Icons.close_rounded)),
                ]),
                for (final entry in [
                  if (bundled) ('bundle', DictationOriginalPractice.sourceVoice),
                  if (hasRecorded) ('recording', 'Bản thu của bài học'),
                  ('en-GB', bundled || hasRecorded
                      ? 'Giọng đọc hệ thống · Anh–Anh' : 'Anh–Anh'),
                  ('en-US', bundled || hasRecorded
                      ? 'Giọng đọc hệ thống · Anh–Mỹ' : 'Anh–Mỹ'),
                ])
                  ListTile(
                    title: Text(entry.$2),
                    trailing: selected == entry.$1
                        ? const Icon(Icons.check_rounded) : null,
                    onTap: () => dismiss(ctx, entry.$1),
                  ),
              ],
            ),
          ),
        ),
      );
      if (next == null || !currentSentence() || next == selected) return;
      await _stopAllAudio();
      if (!currentSentence()) return;
      setState(() {
        if (bundled) _deviceSpeechForOriginal = next != 'bundle';
        if (hasRecorded) {
          if (next == 'recording') {
            _ttsOverrides.remove(sentence);
          } else {
            // A deliberate source choice, never an automatic fallback. Keep
            // it attached to this exact sentence rather than other URL rows.
            _ttsOverrides.add(sentence);
          }
        }
        if (next == 'en-GB' || next == 'en-US') {
          _accentChanged = true;
          _selectedAccent = next;
        }
        _audioError = null;
        _failedSentence = null;
      });
    } finally {
      _voiceSettingsOpen = false;
    }
  }

  void _checkAnswer() {
    if (!_current || _isFinished || _isChecked) return;
    final current = _exercise.sentences[_currentIndex];
    if (!_heardGeneration.containsKey(current)) return;
    final text = _inputController.text.trim();
    if (text.isEmpty) return;

    final accuracy = current.calculateAccuracy(text);
    _userAnswers[_currentIndex] = text;
    _feedbackAnswers[_currentIndex] = text;
    _revealedIndices.remove(_currentIndex);
    if (_evidence.checked(_currentIndex, text,
        selectedSystemTts: _isTts(current))) {
      _originalFeedback.add(_currentIndex);
    } else {
      _originalFeedback.remove(_currentIndex);
    }

    setState(() {
      _isChecked = true;
      _isRevealed = false;
      _lastAccuracy = accuracy;
    });
    _unfocus();
  }

  void _revealAnswer() {
    if (!_current || _isFinished) return;
    final current = _exercise.sentences[_currentIndex];
    _evidence.revealed(_currentIndex);
    _revealedIndices.add(_currentIndex);
    setState(() {
      _isChecked = true;
      _isRevealed = true;
      _showHint = true;
      _lastAccuracy = current.calculateAccuracy(_inputController.text);
    });
    _unfocus();
  }

  void _copyAnswerToInput() {
    if (!_current || _isFinished) return;
    final current = _exercise.sentences[_currentIndex];
    setState(() {
      _inputController.text = current.targetText;
      _userAnswers[_currentIndex] = current.targetText;
      _evidence.revealed(_currentIndex);
      _revealedIndices.add(_currentIndex);
      _isRevealed = true;
      _isChecked = true;
    });
    _unfocus();
  }

  void _resetCurrentSentence() {
    if (!_current || _isFinished) return;
    setState(() {
      _isChecked = false;
      _isRevealed = false;
      _showHint = false;
      _lastAccuracy = 0.0;
      _inputController.clear();
      _userAnswers.remove(_currentIndex);
      _feedbackAnswers.remove(_currentIndex);
      _originalFeedback.remove(_currentIndex);
      _revealedIndices.remove(_currentIndex);
    });
    _autoPlayOrStopOriginal(isSlow: _isSlow);
    _unfocus();
  }

  void _autoPlayOrStopOriginal({required bool isSlow}) {
    final sentence = _exercise.sentences[_currentIndex];
    if (_bundledAsset(sentence) != null) {
      unawaited(_stopAllAudio());
    } else {
      _playCurrentSentence(isSlow: isSlow);
    }
  }

  void _moveFrom(int displayedIndex, int offset) {
    // A second tap before the next frame must not skip or finish a sentence.
    if (!_current || _isFinished || _currentIndex != displayedIndex) return;
    _jumpToSentence(displayedIndex + offset);
  }

  void _jumpToSentence(int index) {
    if (_current && index >= 0 &&
        index < _exercise.sentences.length &&
        index != _currentIndex) {
      _saveCurrentAnswer();
      setState(() {
        _currentIndex = index;
        _loadSentenceState();
      });
      _autoPlayOrStopOriginal(isSlow: _isSlow);
      _unfocus();
    }
  }

  void _saveCurrentAnswer() {
    _userAnswers[_currentIndex] = _inputController.text.trim();
  }

  void _loadSentenceState() {
    final existingAnswer = _userAnswers[_currentIndex] ?? '';
    _inputController.text = existingAnswer;
    _isRevealed = _revealedIndices.contains(_currentIndex);
    _isChecked = _isRevealed ||
        (_feedbackAnswers[_currentIndex] == existingAnswer &&
            existingAnswer.isNotEmpty);
    _showHint = _isRevealed;
    if (_isChecked && existingAnswer.isNotEmpty) {
      _lastAccuracy =
          _exercise.sentences[_currentIndex].calculateAccuracy(existingAnswer);
    } else {
      _lastAccuracy = 0.0;
    }
  }

  DictationExercise? _getNextExercise() {
    final local = DictationOriginalPractice.exercises;
    final originalIndex = local.indexWhere((e) => e.id == _exercise.id);
    if (originalIndex != -1) {
      return originalIndex + 1 < local.length ? local[originalIndex + 1] : null;
    }
    final all = ListeningService.effective.cachedDictationExercises;
    if (all.isEmpty) return null;
    final currentIdx = all.indexWhere((e) => e.id == _exercise.id);
    if (currentIdx != -1 && currentIdx + 1 < all.length) {
      return all[currentIdx + 1];
    }
    return null;
  }

  Future<void> _practiceIncorrectSentences() async {
    if (!_current || _reviewOpening) return;
    final incorrect = _evidence.toReview(_exercise.sentences);
    if (incorrect.isEmpty) return;
    _reviewOpening = true;
    ++_playbackGeneration;
    final reviewEx = DictationExercise(
      id: '${_exercise.id}_review',
      title: '${_exercise.title} (Luyện câu cần ôn)',
      bandLevel: _exercise.bandLevel,
      sourceTopic: _exercise.sourceTopic,
      category: _exercise.category,
      description: 'Luyện lại ${incorrect.length} câu cần ôn',
      durationMinutes: ((incorrect.length / _exercise.sentences.length) *
              _exercise.durationMinutes)
          .ceil()
          .clamp(1, 15),
      sentences: incorrect,
    );
    try {
      // Request both stops at once. The player can be unavailable or a native
      // stop event can be delayed; never let media teardown strand the learner
      // on the result screen. No delayed second stop is started after push.
      try {
        await Future.wait([
          if (_recordedRequested || widget.stopRecordedAudio != null)
            (widget.stopRecordedAudio ?? _audioPlayer.stop)(),
          _flutterTts.stop(),
          if (_bundledPlayer != null || _bundledCompletion != null)
            _stopBundledPlayback(),
        ]).timeout(const Duration(seconds: 1));
      } catch (_) {
        // The retry can still open even when audio is unavailable.
      }
      if (!mounted || !_current) return;
      _recordedRequested = false;
      setState(() => _isPlaying = false);
      // The retry has its own session evidence; Back restores this result.
      await Navigator.push(
        context,
        MaterialPageRoute(
          settings: activeStudyRouteSettings,
          builder: (context) => ListeningDictationScreen(
              exercise: reviewEx, isWrongReview: true, launchLease: _lease,
              stopRecordedAudio: widget.stopRecordedAudio,
              playRecordedAudio: widget.playRecordedAudio,
              playBundledAudio: widget.playBundledAudio),
        ),
      );
    } finally {
      _reviewOpening = false;
    }
  }

  bool _confirmingFinish = false;

  Future<void> _showFinishConfirmation() async {
    if (!_current || _isFinished || _confirmingFinish) return;
    _confirmingFinish = true;
    _stopAllAudio();
    final completedCount = _evidence.checkedCount;
    final total = _exercise.sentences.length;

    // Both actions belong to this particular dialog, not to whatever route
    // is current when a queued callback runs. Consume either action once.
    var dismissed = false;
    bool dismissDialog(BuildContext dialogContext) {
      if (dismissed ||
          !dialogContext.mounted ||
          ModalRoute.of(dialogContext)?.isCurrent != true) {
        return false;
      }
      dismissed = true;
      Navigator.pop(dialogContext);
      return true;
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(
          'Kết thúc bài học?',
          style: Theme.of(context)
              .textTheme
              .titleMedium!
              .copyWith(fontWeight: FontWeight.bold),
        ),
        content: Text(
          'Bạn đã làm được $completedCount/$total câu. Bạn có muốn xem tổng kết kết quả ngay bây giờ?',
          style: Theme.of(context)
              .textTheme
              .bodyMedium!
              .copyWith(color: AppColors.of(context).onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () {
              dismissDialog(ctx);
            },
            child: Text('Luyện tiếp',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium!
                    .copyWith(color: AppColors.of(context).onSurfaceVariant)),
          ),
          ElevatedButton(
            onPressed: () {
              if (!dismissDialog(ctx) ||
                  !mounted ||
                  !_current ||
                  _isFinished) {
                return;
              }
              setState(() => _isFinished = true);
              _retainOriginalScore();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.of(context).primary,
              foregroundColor: AppColors.of(context).onPrimary,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button)),
            ),
            child: const Text('Xem kết quả'),
          ),
        ],
      ),
    ).whenComplete(() => _confirmingFinish = false);
  }

  void _retainOriginalScore() {
    if (!_current || widget.isWrongReview || _lease.owner == null ||
        _exercise.id.trim().isEmpty || _evidence.checkedCount == 0) {
      return;
    }
    try {
      _originalScore ??= DictationPracticeScore.fromEvidence(_exercise, _evidence);
      final snapshot = _systemTtsSnapshot;
      if (_evidence.verifiedSystemTtsFirstCheckIndices != null &&
          snapshot?.matchesExercise(_exercise) == true) {
        _originalSystemTtsSnapshot ??= snapshot;
      }
      unawaited(_saveOriginalScore());
    } catch (_) {
      if (mounted && _current) setState(() => _saveFailed = true);
    }
  }

  Future<void> _saveOriginalScore() async {
    final receipt = _originalScore;
    if (!_current || _savingScore || _scoreSaved || receipt == null) return;
    setState(() {
      _savingScore = true;
      _saveFailed = false;
    });
    try {
      await _scores.record(receipt);
      if (mounted && _current) {
        setState(() => _scoreSaved = true);
        await _saveSystemTtsEvidence();
      }
    } catch (_) {
      if (mounted && _current) setState(() => _saveFailed = true);
    } finally {
      if (mounted && _current) setState(() => _savingScore = false);
    }
  }

  Future<void> _saveSystemTtsEvidence() async {
    final snapshot = _originalSystemTtsSnapshot;
    final receipt = _originalScore;
    if (!mounted || !_current || !_scoreSaved || _savingSystemTts ||
        snapshot == null || receipt == null) {
      return;
    }
    setState(() {
      _savingSystemTts = true;
      _systemTtsSaveFailed = false;
    });
    try {
      await _scores.recordSystemTtsEvidence(receipt, _exercise, _evidence, snapshot);
    } catch (_) {
      // The independent V1 score has already saved. Retry companion with
      // the same immutable attempt; never label the base result unsaved.
      if (mounted && _current) setState(() => _systemTtsSaveFailed = true);
    } finally {
      if (mounted && _current) setState(() => _savingSystemTts = false);
    }
  }

  Widget _scoreStatus() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.isWrongReview
              ? 'Lượt ôn không tạo điểm gốc mới.'
              : _evidence.checkedCount == 0
                  ? 'Chưa có câu được kiểm tra để lưu điểm.'
                  : _scoreSaved
                      ? 'Đã lưu kết quả lượt này trên thiết bị.'
                      : _savingScore
                          ? 'Đang lưu kết quả...'
                          : _saveFailed
                              ? 'Chưa lưu được kết quả lượt này.'
                              : 'Kết quả lượt này chưa lưu vào tài khoản.'),
          if (_saveFailed && _originalScore != null)
            TextButton(
              onPressed: _saveOriginalScore,
              child: const Text('Thử lưu lại'),
            ),
          if (_scoreSaved && _systemTtsSaveFailed)
            TextButton(
              onPressed: _savingSystemTts ? null : _saveSystemTtsEvidence,
              child: const Text('Thử lưu tiến độ giọng đọc'),
            ),
        ],
      );

  void _resetExercise() {
    if (!_current || _savingScore || _savingSystemTts) return;
    setState(() {
      _originalScore = null;
      _originalSystemTtsSnapshot = null;
      _discardSystemTtsSnapshot();
      _nativeCompletionUnavailable = false;
      _systemTtsSaveFailed = false;
      _scoreSaved = false;
      _saveFailed = false;
      _currentIndex = 0;
      _isChecked = false;
      _isRevealed = false;
      _showHint = false;
      _lastAccuracy = 0.0;
      _isFinished = false;
      _inputController.clear();
      _userAnswers.clear();
      _feedbackAnswers.clear();
      _originalFeedback.clear();
      _revealedIndices.clear();
      _evidence.clear();
      _heardGeneration.clear();
    });
    _prepareSystemTtsSnapshot(_exercise);
    _autoPlayOrStopOriginal(isSlow: false);
    _unfocus();
  }

  @override
  Widget build(BuildContext context) => StudyTimeRoutePhase(
        active: _current && !_isLoadingDetail && _loadError == null &&
            _exercise.sentences.isNotEmpty && !_isFinished,
        child: _buildExercisePage(context),
      );

  Widget _buildExercisePage(BuildContext context) {
    if (!_current) {
      return Scaffold(
        appBar: AppBar(title: const Text('Chép chính tả')),
        body: const Center(
          child: Text('Phiên luyện đã kết thúc vì tài khoản thay đổi.'),
        ),
      );
    }
    if (_isLoadingDetail || _loadError != null || _exercise.sentences.isEmpty) {
      return Scaffold(
        backgroundColor: AppColors.backgroundOf(context),
        appBar: AppBar(
          backgroundColor: AppColors.of(context).surface,
          elevation: 0.5,
          leading: const AppBackButton(),
          title: Text(
            _exercise.title,
            style: Theme.of(context).textTheme.titleMedium!.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.of(context).onSurface),
          ),
        ),
        body: ResponsiveContent(
          child: Center(
            child: _isLoadingDetail
                ? const CustomLoading()
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_loadError ?? 'Chưa có câu luyện chính tả.'),
                      const SizedBox(height: AppSpace.s8),
                      TextButton(
                        onPressed: () =>
                            _loadExerciseDetail(forceRefresh: true),
                        child: const Text('Thử lại'),
                      ),
                    ],
                  ),
          ),
        ),
      );
    }

    if (_isFinished) {
      return _buildFinishedScreen();
    }

    final displayedIndex = _currentIndex;
    final currentSentence = _exercise.sentences[displayedIndex];
    // Word-match coverage can be 100% even with extra tokens. Exact
    // sentence correctness alone determines whether the answer is green.
    final exactFeedback = currentSentence.isAccurate(_inputController.text);
    final feedbackColor = exactFeedback
        ? LearningArea.vocabulary.foregroundFor(context)
        : AppColors.of(context).error;
    final feedbackBorder = _isChecked && !_isRevealed
        ? OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.input),
            borderSide: BorderSide(
              color: feedbackColor,
              width: 2.5,
            ),
          )
        : null;
    final totalSentences = _exercise.sentences.length;
    final revealInk = LearningArea.vocabulary.foregroundFor(context);
    final completedCount = _evidence.checkedCount;

    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      bottomNavigationBar: _practiceFooter(displayedIndex, totalSentences),
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0.5,
        leading: const AppBackButton(),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _exercise.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.of(context).onSurface),
            ),
            Text(
              'Câu ${_currentIndex + 1}/$totalSentences',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall!
                  .copyWith(color: AppColors.of(context).onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: TextButton.icon(
              onPressed: _showFinishConfirmation,
              icon: Icon(Icons.check_circle_outline_rounded,
                  size: AppDimensions.iconExtraSmall,
                  color: AppColors.of(context).primary),
              label: Text(
                'Kết thúc',
                style: Theme.of(context).textTheme.titleSmall!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).primary),
              ),
              style: TextButton.styleFrom(
                backgroundColor: AppColors.of(context).primaryContainer,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.button)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                minimumSize: const Size(
                    AppDimensions.touchTarget, AppDimensions.buttonMinHeight),
                tapTargetSize: MaterialTapTargetSize.padded,
              ),
            ),
          ),
        ],
      ),
      body: ResponsiveContent(
          child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _unfocus,
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.all(
              AppSpace.pagePadding(MediaQuery.sizeOf(context).width)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Horizontal Sentence Quick Jump Bar
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Wrap(
                  runSpacing: AppSpace.s8,
                  children: List.generate(totalSentences, (idx) {
                    final isCurrent = idx == _currentIndex;
                    final isDone = _evidence.answerAt(idx) != null;
                    final isExact = _evidence.isExact(idx, _exercise.sentences[idx]);

                    Color bg = AppColors.of(context).surfaceContainerHigh;
                    Color text = AppColors.of(context).onSurfaceVariant;
                    Border? border;

                    if (isCurrent) {
                      bg = AppColors.of(context).primary;
                      text = AppColors.of(context).onPrimary;
                    } else if (isDone) {
                      bg = isExact ? const Color(0xFFDCFCE7) : const Color(0xFFFEE2E2);
                      text = isExact ? const Color(0xFF15803D) : const Color(0xFFB91C1C);
                      border = Border.all(color: isExact
                          ? const Color(0xFF86EFAC) : const Color(0xFFFCA5A5));
                    }

                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InkWell(
                        onTap: () => _jumpToSentence(idx),
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          key: ValueKey('dictation-sentence-tab-$idx'),
                          constraints: const BoxConstraints(
                            minWidth: AppDimensions.touchTarget,
                            minHeight: AppDimensions.touchTarget,
                          ),
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: bg,
                            borderRadius: BorderRadius.circular(6),
                            border: border,
                          ),
                          child: Wrap(
                            runSpacing: AppSpace.s8,
                            children: [
                              if (isDone && !isCurrent)
                                Padding(
                                  padding: const EdgeInsets.only(right: 4),
                                  child: Icon(isExact ? Icons.check : Icons.close,
                                      size: AppDimensions.iconExtraSmall,
                                      color: text),
                                ),
                              Text(
                                'Câu ${idx + 1}',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall!
                                    .copyWith(
                                      fontWeight: isCurrent
                                          ? FontWeight.bold
                                          : FontWeight.w500,
                                      color: text,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
              const SizedBox(height: 10),

              // Progress Bar
              LayoutBuilder(builder: (context, constraints) {
                final wording = 'Đã kiểm tra: $completedCount/$totalSentences';
                final labelStyle = Theme.of(context)
                    .textTheme
                    .labelMedium!
                    .copyWith(
                      color: AppColors.of(context).onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    );
                final measurer = TextPainter(
                  text: TextSpan(text: wording, style: labelStyle),
                  textDirection: Directionality.of(context),
                  textScaler: MediaQuery.textScalerOf(context),
                )..layout();
                // Keep the normal compact row, but leave a usable bar even
                // with large text or many digits on a narrow screen.
                final fitsRow = measurer.width + 82 <= constraints.maxWidth;
                measurer.dispose();
                final label = Text(wording, style: labelStyle);
                final bar = ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    // The cursor is shown separately in the app bar.
                    // Visiting a sentence is not first-check evidence.
                    value: completedCount / totalSentences,
                    semanticsLabel: 'Tiến độ kiểm tra câu',
                    minHeight: 4,
                    backgroundColor: AppColors.of(context).outlineVariant,
                    valueColor: AlwaysStoppedAnimation(
                        AppColors.of(context).primary),
                  ),
                );
                return fitsRow
                    ? Row(children: [
                        Expanded(child: bar),
                        const SizedBox(width: 10),
                        label,
                      ])
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          label,
                          const SizedBox(height: AppSpace.s8),
                          bar,
                        ],
                      );
              }),
              const SizedBox(height: AppSpace.s12),

              // 2. Audio Card with Controls (Safe responsive layout)
                Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 16,
                    horizontal: 14,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.of(context).surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.of(context).outline,
                      width: 1.5,
                    ),
                    boxShadow: const [AppColors.cardShadow],
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _audioSourceLabel(currentSentence),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Cài đặt giọng đọc',
                            onPressed: _showVoiceSettings,
                            icon: const Icon(Icons.settings_outlined),
                          ),
                          _DictationHintButton(
                            visible: _showHint,
                            onPressed: () => setState(() => _showHint = !_showHint),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpace.s8),
                      IconButton(
                        tooltip: 'Phát câu nghe',
                        onPressed: () => _playCurrentSentence(isSlow: _isSlow),
                        style: _dictationControlStyle(context, LearnHub.sky),
                        icon: Icon(
                          _isPlaying ? Icons.graphic_eq_rounded : Icons.volume_up_rounded,
                          color: LearnHub.ink,
                          size: AppDimensions.iconLarge,
                        ),
                      ),
                      const SizedBox(height: AppSpace.s8),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: AppSpace.s8,
                        runSpacing: AppSpace.s8,
                        children: [
                          ChoiceChip(
                            label: const Text('1.0x'),
                            selected: !_isSlow,
                            onSelected: (_) => setState(() => _isSlow = false),
                          ),
                          ChoiceChip(
                            label: const Text('0.75x'),
                            selected: _isSlow,
                            onSelected: (_) => setState(() => _isSlow = true),
                          ),
                        ],
                      ),
                      _audioFailure(),
                      if (!_heardGeneration.containsKey(currentSentence) && _audioError == null)
                        Text('Nghe câu trước khi kiểm tra.',
                          style: Theme.of(context).textTheme.bodySmall),

                      // Hint box
                      if (_showHint) ...[
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            currentSentence.effectiveHint,
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                  letterSpacing: 1.1,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF92400E),
                                ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // 3. Sentence Navigation (Câu trước ‹ & Đáp án 👁 & Câu sau ›)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: displayedIndex > 0
                            ? () => _moveFrom(displayedIndex, -1)
                            : null,
                        icon: const Icon(
                          AppIcons.back,
                          size: AppDimensions.navigationIcon,
                        ),
                        label: const Text('Trước'),
                        style: OutlinedButton.styleFrom(
                                                    padding: const EdgeInsets.symmetric(
                            vertical: 8,
                            horizontal: 4,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppRadius.button,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (_isChecked) ...[
                      const SizedBox(width: 6),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _revealAnswer,
                          icon: const Icon(
                            Icons.visibility_rounded,
                            size: AppDimensions.iconExtraSmall,
                          ),
                          label: const Text('Đáp án'),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              vertical: 8,
                              horizontal: 4,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AppRadius.button,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (_currentIndex < totalSentences - 1 && !_isChecked) ...[
                      const SizedBox(width: 6),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: displayedIndex < totalSentences - 1
                              ? () => _moveFrom(displayedIndex, 1)
                              : _showFinishConfirmation,
                          icon: _currentIndex < totalSentences - 1
                              ? null
                              : const Icon(
                                  Icons.check_circle_outline_rounded,
                                  size: AppDimensions.iconExtraSmall,
                                ),
                          label: Text(
                            _currentIndex < totalSentences - 1
                                ? 'Sau'
                                : 'Hoàn tất',
                          ),
                          style: OutlinedButton.styleFrom(
                                                        padding: const EdgeInsets.symmetric(
                              vertical: 8,
                              horizontal: 4,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AppRadius.button,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),

                // 4. Word count indicator & Input TextField
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.of(context).surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Wrap(
                      runSpacing: AppSpace.s8,
                      children: [
                        Icon(Icons.spellcheck_rounded,
                            size: AppDimensions.iconExtraSmall,
                            color: AppColors.of(context).onSurfaceVariant),
                        const SizedBox(width: AppSpace.s4),
                        Text(
                          'Câu gồm ${currentSentence.targetText.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length} từ',
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium!
                              .copyWith(
                                  fontWeight: FontWeight.w600,
                                  color:
                                      AppColors.of(context).onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  if (currentSentence.translationVi.isNotEmpty &&
                      (_showHint || _isChecked || _isRevealed)) ...[
                    const SizedBox(width: AppSpace.s8),
                    Expanded(
                      child: Text(
                        currentSentence.translationVi,
                        style: Theme.of(context).textTheme.bodySmall!.copyWith(
                            fontStyle: FontStyle.italic,
                            color: AppColors.of(context).onSurfaceVariant),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _inputController,
                focusNode: _inputFocusNode,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) {
                  if (_inputController.text.trim().isNotEmpty) {
                    _checkAnswer();
                  }
                },
                maxLines: 3,
                onChanged: (val) {
                  // Rebuild to update button enable state and clear icon
                  setState(() {
                    if (_isChecked && !_isRevealed) {
                      _feedbackAnswers.remove(_currentIndex);
                      _originalFeedback.remove(_currentIndex);
                      _isChecked = false;
                    }
                  });
                },
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium!
                    .copyWith(height: 1.4),
                decoration: InputDecoration(
                  hintText: 'Gõ lại chính xác câu bạn nghe được...',
                  hintStyle: Theme.of(context).textTheme.bodyMedium!.copyWith(
                      color: AppColors.of(context).onSurfaceVariant),
                  contentPadding: const EdgeInsets.all(12),
                  enabledBorder: feedbackBorder,
                  focusedBorder: feedbackBorder,
                  suffixIcon: _inputController.text.isNotEmpty
                      ? IconButton(
                          icon: Icon(Icons.clear_rounded,
                              size: AppDimensions.iconSmall,
                              color: AppColors.of(context).onSurfaceVariant),
                          onPressed: () {
                            _inputController.clear();
                            setState(() {
                              _feedbackAnswers.remove(_currentIndex);
                              _originalFeedback.remove(_currentIndex);
                              _revealedIndices.remove(_currentIndex);
                              _isChecked = false;
                              _isRevealed = false;
                            });
                          },
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 10),


                // 6. Reveal Mode Banner
              if (_isRevealed) ...[
                const SizedBox(height: AppSpace.s12),
                Container(
                  key: const ValueKey('dictation-reveal-panel'),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: LearningArea.vocabulary.backgroundFor(context),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: revealInk),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        runSpacing: AppSpace.s8,
                        children: [
                          Icon(Icons.lightbulb_rounded,
                              size: AppDimensions.iconSmall,
                              color: revealInk),
                          const SizedBox(width: 6),
                          Text(
                            'Đáp án tham khảo:',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall!
                                .copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: revealInk),
                          ),
                          InkWell(
                            onTap: _copyAnswerToInput,
                            child: Wrap(
                              runSpacing: AppSpace.s8,
                              children: [
                                Icon(Icons.copy_rounded,
                                    size: AppDimensions.iconExtraSmall,
                                    color: revealInk),
                                const SizedBox(width: 3),
                                Text('Điền vào ô',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium!
                                        .copyWith(
                                            color: revealInk,
                                            fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text('Xem hoặc điền đáp án không đổi kết quả lần kiểm tra đầu tiên.',
                          style: TextStyle(color: revealInk)),
                      const SizedBox(height: 6),
                      Text(
                        currentSentence.targetText,
                        style: Theme.of(context).textTheme.titleSmall!.copyWith(
                            fontWeight: FontWeight.bold,
                            color: revealInk),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        currentSentence.translationVi,
                        style: Theme.of(context).textTheme.bodySmall!.copyWith(
                            fontStyle: FontStyle.italic,
                            color: revealInk),
                      ),

                    ],
                  ),
                ),
              ],


              // 7. Feedback & Word Diff Box (When checked)
              if (_isChecked && !_isRevealed) ...[
                const SizedBox(height: AppSpace.s12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: feedbackColor.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: feedbackColor.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        runSpacing: AppSpace.s8,
                        children: [
                          Icon(
                            exactFeedback
                                ? Icons.check_circle_rounded
                                : Icons.cancel_rounded,
                            semanticLabel: exactFeedback
                                ? 'Câu đúng'
                                : 'Câu chưa đúng',
                            size: AppDimensions.iconSmall,
                            color: feedbackColor,
                          ),
                          const SizedBox(width: AppSpace.s8),
                          Text(
                            'Từ đáp án khớp: ${(_lastAccuracy * 100).toInt()}%',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall!
                                .copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.of(context).onSurface,
                                ),
                          ),
                          InkWell(
                            onTap: () => _playCurrentSentence(isSlow: true),
                            borderRadius: BorderRadius.circular(AppRadius.button),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                minWidth: AppDimensions.touchTarget,
                                minHeight: AppDimensions.touchTarget,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.volume_up_rounded,
                                        size: AppDimensions.iconExtraSmall,
                                        color: AppColors.of(context).primary),
                                    const SizedBox(width: 3),
                                    Text('Nghe lại',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelMedium!
                                            .copyWith(
                                                color: AppColors.of(context).primary,
                                                fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpace.s8),
                      if (!exactFeedback && _lastAccuracy == 1)
                        const Text('Đã khớp đủ từ của đáp án; kiểm tra từ dư và khoảng trắng.'),
                      if (!_originalFeedback.contains(_currentIndex))
                        const Text('Luyện lại · không đổi kết quả lần kiểm tra đầu tiên.'),
                      Text(
                        'So sánh câu nghe được:',
                        style: Theme.of(context)
                            .textTheme
                            .labelMedium!
                            .copyWith(
                                fontWeight: FontWeight.bold,
                                color: AppColors.of(context).onSurfaceVariant),
                      ),
                      const SizedBox(height: 6),
                      _buildWordDiffComparison(
                          _inputController.text, currentSentence),
                      const SizedBox(height: AppSpace.s8),
                      Text(
                        currentSentence.translationVi,
                        style: Theme.of(context).textTheme.bodySmall!.copyWith(
                            fontStyle: FontStyle.italic,
                            color: AppColors.of(context).onSurfaceVariant),
                      ),
                    ],
                  ),
                ),

              ],
              const SizedBox(height: AppSpace.s32),
            ],
          ),
        ),
      )),
    );
  }

  Widget _practiceFooter(int displayedIndex, int total) {
    final colors = AppColors.of(context);
    final canCheck = _inputController.text.trim().isNotEmpty &&
        _heardGeneration.containsKey(_exercise.sentences[displayedIndex]);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSpace.readingWidth),
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.s16),
              child: Row(children: [
                if (_isChecked) ...[
                  OutlinedButton(
                    onPressed: _resetCurrentSentence,
                    child: const Text('Làm lại'),
                  ),
                  const SizedBox(width: AppSpace.s8),
                ],
                Expanded(
                  child: ElevatedButton(
                    onPressed: _isChecked
                        ? displayedIndex < total - 1
                            ? () => _moveFrom(displayedIndex, 1)
                            : _showFinishConfirmation
                        : canCheck ? _checkAnswer : null,
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      backgroundColor: _isChecked
                          ? const Color(0xFF007D53) : colors.primary,
                      foregroundColor: _isChecked ? Colors.white : colors.onPrimary,
                    ),
                    child: Text(_isChecked
                        ? (displayedIndex < total - 1
                            ? 'Câu tiếp theo' : 'Hoàn thành bài tập')
                        : 'Kiểm tra câu trả lời', textAlign: TextAlign.center),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  // The reference word chips use the same LCS as the displayed coverage.
  Widget _buildWordDiffComparison(String userText, DictationSentence sentence) {
    final colors = AppColors.of(context);
    final words = sentence.alignTargetWords(userText);

    return Wrap(
      spacing: 5,
      runSpacing: 5,
      children: words.map((word) {
        final matched = word.matched;
        final fill = matched == null
            ? colors.surfaceContainerHigh
            : matched
                ? const Color(0xFFDCFCE7)
                : const Color(0xFFFEE2E2);
        final border = matched == null
            ? colors.outlineVariant
            : matched
                ? const Color(0xFF86EFAC)
                : const Color(0xFFFCA5A5);
        final ink = matched == null
            ? colors.onSurfaceVariant
            : matched
                ? const Color(0xFF15803D)
                : const Color(0xFFB91C1C);
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: border),
          ),
          child: Text(
            word.text,
            style: Theme.of(context).textTheme.labelMedium!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: ink,
                ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildFinishedScreen() {
    final total = _exercise.sentences.length;
    final done = _evidence.checkedCount;

    final perfectCount = _evidence.exactCount(_exercise.sentences);
    final average = _evidence.average(_exercise.sentences);
    final avgAccuracy = average == null ? null : (average * 100).toInt();
    final nextExercise = _getNextExercise();
    final hasErrorsToReview = (total - perfectCount) > 0;

    final String feedbackBadge = avgAccuracy == null
        ? 'Chưa kiểm tra câu nào'
        : 'Kết quả lần kiểm tra đầu tiên';
    final feedbackColor = AppColors.of(context).onSurfaceVariant;

    return Scaffold(
      backgroundColor: AppColors.of(context).surfaceContainerLow,
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0.5,
        leading: const AppBackButton(),
        title: Text(
          'Tổng Kết Bài Học',
          style: Theme.of(context).textTheme.titleMedium!.copyWith(
                color: AppColors.of(context).onSurface,
                fontWeight: FontWeight.bold,
              ),
        ),
      ),
      body: ResponsiveContent(
          child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          // 1. Header Card with score
          const Text('Tự luyện · Không phải điểm đánh giá chính thức.'),
          const SizedBox(height: AppSpace.s8),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.of(context).surface,
              borderRadius: BorderRadius.circular(12),
              border:
                  Border.all(color: AppColors.of(context).outline, width: 1.5),
              boxShadow: const [
                AppColors.cardShadow,
              ],
            ),
            child: Column(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: LearningArea.vocabulary.backgroundFor(context),
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: Icon(Icons.celebration_rounded,
                      color: LearningArea.vocabulary.foregroundFor(context),
                      size: AppDimensions.iconExtraLarge),
                ),
                const SizedBox(height: AppSpace.s12),
                Text(
                  'Kết quả lượt luyện',
                  style: Theme.of(context).textTheme.titleLarge!.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.of(context).onSurface),
                ),
                const SizedBox(height: AppSpace.s4),
                Text(
                  _exercise.title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.of(context).primary),
                ),
                const SizedBox(height: AppSpace.s8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: feedbackColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    feedbackBadge,
                    style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold, color: feedbackColor),
                  ),
                ),
                const SizedBox(height: AppSpace.s16),
                Divider(
                    height: 1,
                    color: AppColors.of(context).surfaceContainerHigh),
                const SizedBox(height: AppSpace.s16),

                // 3 Stats Boxes
                Row(
                  children: [
                    Expanded(
                      child: _buildResultStatBox(
                        title: 'Từ đáp án khớp',
                        value: avgAccuracy == null ? '—' : '$avgAccuracy%',
                        color: avgAccuracy == null
                            ? AppColors.of(context).onSurfaceVariant
                            : AppColors.of(context).primary,
                      ),
                    ),
                    const SizedBox(width: AppSpace.s8),
                    Expanded(
                      child: _buildResultStatBox(
                        title: 'Đã kiểm tra',
                        value: '$done/$total',
                        color: AppColors.of(context).primary,
                      ),
                    ),
                    const SizedBox(width: AppSpace.s8),
                    Expanded(
                      child: _buildResultStatBox(
                        title: 'Câu đúng',
                        value: done == 0 ? '—' : '$perfectCount câu',
                        color: perfectCount > 0
                            ? LearningArea.vocabulary.foregroundFor(context)
                            : AppColors.of(context).onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.s16),

          const Text('Từ khớp tính theo đáp án đúng thứ tự; câu đúng phải khớp toàn câu. Điểm giữ lần kiểm tra đầu.'),
          const SizedBox(height: AppSpace.s8),
          _scoreStatus(),
          _audioFailure(),
          const SizedBox(height: AppSpace.s16),

          // 2. Action Buttons Section
          if (hasErrorsToReview) ...[
            ElevatedButton.icon(
              onPressed: _practiceIncorrectSentences,
              icon: const Icon(Icons.fitness_center_rounded,
                  size: AppDimensions.iconSmall),
              label: Text(
                'Luyện lại ${total - perfectCount} câu cần ôn',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFC2410C),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.button)),
                padding: const EdgeInsets.symmetric(vertical: 13),
                elevation: 0,
              ),
            ),
            const SizedBox(height: 10),
          ],

          if (nextExercise != null) ...[
            ElevatedButton(
              onPressed: () {
                if (!_current) return;
                _stopAllAudio();
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                      settings: activeStudyRouteSettings,
                      builder: (_) =>
                          ListeningDictationScreen(exercise: nextExercise, launchLease: _lease,
                            playBundledAudio: widget.playBundledAudio)),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.of(context).primary,
                foregroundColor: AppColors.of(context).onPrimary,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.button)),
                padding:
                    const EdgeInsets.symmetric(vertical: 13, horizontal: 16),
                elevation: 0,
              ),
              child: Text(
                'Bài tiếp theo: ${nextExercise.title}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 10),
          ],

          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _savingScore || _savingSystemTts ? null : _resetExercise,
                  icon: const Icon(Icons.replay_rounded,
                      size: AppDimensions.iconExtraSmall),
                  label: const Text('Làm lại từ đầu'),
                  style: OutlinedButton.styleFrom(
                                        shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.button)),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    _stopAllAudio();
                    Navigator.pop(context);
                  },
                  icon: const Icon(Icons.list_alt_rounded,
                      size: AppDimensions.iconExtraSmall),
                  label: const Text('Về danh sách'),
                  style: OutlinedButton.styleFrom(
                                        shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.button)),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),

          // 3. Section Title: Detailed review of all sentences
          Wrap(
            runSpacing: AppSpace.s8,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                'CHI TIẾT TỪNG CÂU VỪA LUYỆN',
                style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.of(context).onSurfaceVariant,
                      letterSpacing: 0.5,
                    ),
              ),
              Text(
                'Chạm 🔊 để nghe lại',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall!
                    .copyWith(color: Colors.grey.shade500),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // List of sentence cards
          ...List.generate(total, (idx) {
            final s = _exercise.sentences[idx];
            final ans = _evidence.answerAt(idx);
            final isAccurate = _evidence.isExact(idx, s);
            final acc = _evidence.accuracyAt(idx, s);
            final pct = acc == null ? null : (acc * 100).toInt();

            final colors = AppColors.of(context);
            final badgeColor = acc == null
                ? colors.onSurfaceVariant
                : isAccurate
                    ? LearningArea.vocabulary.foregroundFor(context)
                    : colors.onErrorContainer;
            final badgeBackground = acc == null
                ? colors.surfaceContainerHigh
                : isAccurate
                    ? LearningArea.vocabulary.backgroundFor(context)
                    : colors.errorContainer;

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.of(context).surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isAccurate
                      ? const Color(0xFFA7F3D0)
                      : AppColors.of(context).outlineVariant,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    runSpacing: AppSpace.s8,
                    children: [
                      Container(
                        key: ValueKey('dictation-result-sentence-$idx'),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: badgeBackground,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          pct == null
                              ? 'Câu ${idx + 1} • Chưa kiểm tra'
                              : 'Câu ${idx + 1} • Khớp $pct% từ đáp án',
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium!
                              .copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: badgeColor),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        icon: Icon(Icons.volume_up_rounded,
                            size: AppDimensions.iconSmall,
                            color: AppColors.of(context).primary),
                        tooltip: 'Nghe lại',
                        onPressed: () => _playSpecificSentence(s),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    s.targetText,
                    style: Theme.of(context).textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).onSurface),
                  ),
                  if (ans != null && !isAccurate) ...[
                    const SizedBox(height: AppSpace.s4),
                    Text(
                      'Bạn gõ: $ans',
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall!
                          .copyWith(color: colors.error),
                    ),
                  ],
                  if (s.translationVi.isNotEmpty) ...[
                    const SizedBox(height: AppSpace.s4),
                    Text(
                      s.translationVi,
                      style: Theme.of(context).textTheme.bodySmall!.copyWith(
                          fontStyle: FontStyle.italic,
                          color: AppColors.of(context).onSurfaceVariant),
                    ),
                  ],
                ],
              ),
            );
          }),
        ],
      )),
    );
  }

  Widget _buildResultStatBox({
    required String title,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.of(context).surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.of(context).outline, width: 1.5),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: Theme.of(context)
                .textTheme
                .titleMedium!
                .copyWith(fontWeight: FontWeight.w700, color: color),
          ),
          const SizedBox(height: 2),
          Text(
            title,
            style: Theme.of(context).textTheme.labelMedium!.copyWith(
                color: AppColors.of(context).onSurfaceVariant,
                fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}

ButtonStyle _dictationControlStyle(BuildContext context, Color tint) {
  final colors = AppColors.of(context);
  final ink = tint == colors.surface ? colors.onSurface : LearnHub.ink;
  return OutlinedButton.styleFrom(
      backgroundColor: tint,
      side: BorderSide(color: tint == colors.surface ? colors.outline : LearnHub.ink, width: 1.8),
      foregroundColor: ink,
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.button),
      ),
    );
}

class _DictationHintButton extends StatelessWidget {
  const _DictationHintButton({required this.visible, required this.onPressed});

  final bool visible;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tooltip = visible ? 'Ẩn gợi ý' : 'Gợi ý';
    return Semantics(
      toggled: visible,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        style: _dictationControlStyle(
          context, visible ? LearnHub.gold : AppColors.of(context).surface,
        ),
        icon: Icon(
          Icons.lightbulb_rounded,
          color: visible
              ? LearnHub.ink
              : LearningArea.grammar.foregroundFor(context),
        ),
      ),
    );
  }
}
