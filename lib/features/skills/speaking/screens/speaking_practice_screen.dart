import '../../../../shared/widgets/learn_hub.dart';
import '../../../../app/routes/study_time_tracking.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:record/record.dart';
import '../../../../core/storage/scoped_temporary_files.dart';
import '../../../../core/storage/user_scope.dart';
import 'package:file_picker/file_picker.dart';
import '../../../../app/theme.dart';
import '../models/speaking_model.dart';
import '../data/studydeck_speaking_starter_data.dart';
import '../services/shadowing_reference_audio.dart';
import '../services/speaking_text_assessment.dart';
import '../services/speaking_completion_store.dart';
import '../../../../shared/widgets/app_back_button.dart';

class SpeakingPracticeScreen extends StatefulWidget {
  final SpeakingTopic topic;
  final int initialQuestionIndex;
  // Catalog actions retain their owner from tap through first frame. Direct
  // routes without a launch context intentionally capture the current owner.
  final UserLease? launchLease;
  // Optional platform-boundary injection for deterministic file-selection tests.
  final Future<({String path, String name})?> Function()? audioPicker;
  @visibleForTesting
  final ShadowingReferenceAudio Function()? referenceAudioFactory;

  const SpeakingPracticeScreen({
    super.key,
    required this.topic,
    this.initialQuestionIndex = 0,
    this.launchLease,
    this.audioPicker,
    this.referenceAudioFactory,
  });

  @override
  State<SpeakingPracticeScreen> createState() => _SpeakingPracticeScreenState();
}

class _SpeakingPracticeScreenState extends State<SpeakingPracticeScreen> {
  late int _currentIndex;
  bool _showInlineHint = false;
  final FlutterTts _flutterTts = FlutterTts();
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _inputController = TextEditingController();
  final ScopedTemporaryFiles _privateMedia = ScopedTemporaryFiles();
  late final UserLease _sessionLease = widget.launchLease ?? _privateMedia.lease;
  bool _mediaInitialized = false;
  // Web Speaking is text-only. Do not initialize native recorder/player
  // plugins or touch private temporary audio storage on that platform.
  AudioRecorder? _recorder;
  AudioRecorder get _audioRecorder => _recorder ??= AudioRecorder();
  late final AudioPlayer _audioPlayer = AudioPlayer();

  bool _isSpeaking = false;
  int _starterAudioGeneration = 0;
  ShadowingReferenceAudio? _starterPlayer;
  StreamSubscription<void>? _starterEvents;
  Completer<void>? _starterCompletion;
  String? _starterAudioError;
  final _starterHeard = <String>{};
  bool get _bundledStarter => widget.topic.id == StudyDeckSpeakingStarterData.topicId;
  bool _isRecording = false;
  bool _recordingTransition = false;
  String? _recordingError;
  bool _sessionExpired = false;
  bool _leaving = false;
  bool _savingCompletion = false;
  String? _completionError;
  late final _completionStore = SpeakingCompletionStore(expectedLease: _sessionLease);
  bool get _sessionCurrent => !_sessionExpired && _sessionLease.isCurrent &&
      _privateMedia.lease.isCurrent;
  bool get _audioBusy =>
      _isRecording || _recordingTransition || _isPickingAudio || _savingCompletion;

  int _recordSeconds = 0;
  Timer? _recordTimer;
  Timer? _prepTimer;
  int _prepRemaining = 60;
  final _answers =
      <int, ({String text, String? path, String? name, int seconds, bool imported, bool prepared})>{};
  final _contentReviews = <int, SpeakingContentReview>{};
  final _receiptStatuses = <int, SpeakingCompletionWrite>{};
  // The legacy mixed practice route can carry Part 1, 2 and 3 questions
  // together under one topic. Inspect the actual prompts, never just its tag.
  bool get _isPart1 => widget.topic.questions.isNotEmpty &&
      widget.topic.questions.every((q) => q.part == SpeakingPart.part1);
  bool get _validQuestionRange =>
      widget.initialQuestionIndex >= 0 &&
      widget.initialQuestionIndex < widget.topic.questions.length &&
      _currentIndex >= widget.initialQuestionIndex &&
      _currentIndex < widget.topic.questions.length;
  bool _summary = false;
  bool _reviewing = false;
  String get _privacy => _sessionLease.owner == null
      ? 'Chỉ giữ trong phiên này · Không đồng bộ tài khoản'
      : 'Văn bản và bản ghi chỉ giữ trong phiên · Tiến độ lưu trên thiết bị';

  String _clock(int seconds) =>
      '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';

  void _prepare() {
    if (!_sessionCurrent ||
        !_validQuestionRange ||
        _reviewing ||
        _audioBusy ||
        _userAudioPath != null ||
        _prepRemaining == 0 ||
        (_prepTimer?.isActive ?? false) ||
        widget.topic.questions[_currentIndex].part != SpeakingPart.part2) {
      return;
    }
    final initialRemaining = _prepRemaining;
    _prepTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || !_sessionCurrent || _reviewing || _summary) {
        timer.cancel();
        return;
      }
      setState(() {
        _prepRemaining = (initialRemaining - timer.tick).clamp(0, 60);
        if (_prepRemaining == 0) timer.cancel();
      });
    });
    setState(() {});
  }

  Widget _timing(SpeakingQuestion question) {
    final text = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    final preparing = _prepTimer?.isActive ?? false;
    final cue = question.part == SpeakingPart.part2;
    final showPrep = cue && !_isRecording && _userAudioPath == null;
    final target = _clock(question.audioDurationSeconds);
    final timingLabel = kIsWeb
        ? (_bundledStarter ? 'Mục tiêu trả lời · $target' : 'Thời lượng đề bài · $target')
        : _audioImported
            ? 'Tệp âm thanh · ${_audioDuration > Duration.zero ? _clock(_audioDuration.inSeconds) : 'Chưa rõ thời lượng'}'
            : 'Nói · ${_clock(_recordSeconds)} / $target';

    if (question.part == SpeakingPart.part1) {
      return Wrap(
        spacing: 4,
        alignment: WrapAlignment.spaceEvenly,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(timingLabel, style: text.labelMedium),
        ],
      );
    }

    // Preparation is an optional 60s countdown, not a condition for
    // submitting or a mandatory recording length. Starting a real recording
    // cancels the countdown; Part 3 never inherits its remaining time.
    if (showPrep) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: LearnHub.surface(context, depth: 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text('Thời gian chuẩn bị',
                    style: text.titleSmall)),
                const Text('01:00'),
              ],
            ),
            const SizedBox(height: AppSpace.s4),
            if (_prepRemaining > 0)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _reviewing || _audioBusy || preparing
                      ? null
                      : _prepare,
                  icon: const Icon(Icons.timer_outlined, size: 18),
                  label: Text('Chuẩn bị · ${_clock(_prepRemaining)}',
                      style: text.labelLarge?.copyWith(
                          color: colors.onSurface)),
                ),
              )
            else
              Row(
                children: [
                  Icon(Icons.check_circle_outline,
                      color: colors.primary, size: 18),
                  const SizedBox(width: AppSpace.s8),
                  Expanded(
                    child: Text('Đã chuẩn bị', style: text.labelLarge),
                  ),
                ],
              ),
            Text(timingLabel,
                style: text.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant)),
          ],
        ),
      );
    }
    return Semantics(
      liveRegion: false,
      child: Text(timingLabel,
          textAlign: TextAlign.center,
          style: text.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: _isRecording ? colors.error : colors.onSurfaceVariant)),
    );
  }

  String? _userAudioPath;
  String? _userAudioFileName;
  bool _audioImported = false;
  bool _audioPrepared = false;
  bool _isPlayingUserAudio = false;
  // Native play/pause can complete after the question or summary has changed.
  // Keep a single pending toggle, but never block saving a completed answer.
  bool _userPlaybackTransition = false;
  int _userPlaybackGeneration = 0;
  Duration _audioDuration = Duration.zero;
  Duration _audioPosition = Duration.zero;
  bool _isPickingAudio = false;

  bool get _audioAvailable {
    final path = _userAudioPath;
    if (!_audioPrepared || path == null) return false;
    try {
      return File(path).lengthSync() > 0;
    } on FileSystemException {
      return false;
    }
  }

  bool get _hasAnswer =>
      _audioAvailable || _inputController.text.trim().isNotEmpty;
  bool get _canSubmit => _sessionCurrent && !_reviewing && !_audioBusy && _hasAnswer;
  bool get _hasSessionContent => _answers.isNotEmpty || _hasAnswer ||
      _userAudioPath != null || _audioBusy;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialQuestionIndex;
    _sessionLease.scope.addListener(_onScopeChanged);
    // The owner can change after push but before the State is mounted. Do
    // not initialize speech/player/recorder for a stale route.
    if (!_sessionCurrent) {
      _sessionExpired = true;
      return;
    }
    _mediaInitialized = true;
    if (!_bundledStarter) _initTts();
    if (!kIsWeb) _initAudioPlayer();

    // Auto-read question with Examiner voice after first frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_bundledStarter && _validQuestionRange) {
        _playExaminerQuestion();
      }
    });
  }

  void _initAudioPlayer() {
    _audioPlayer.onPlayerStateChanged.listen((state) {
      if (mounted && _sessionCurrent) {
        setState(() {
          _isPlayingUserAudio = state == PlayerState.playing;
        });
      }
    });
    _audioPlayer.onDurationChanged.listen((dur) {
      if (mounted && _sessionCurrent) setState(() => _audioDuration = dur);
    });
    _audioPlayer.onPositionChanged.listen((pos) {
      if (mounted && _sessionCurrent) setState(() => _audioPosition = pos);
    });
  }

  Future<void> _initTts() async {
    try {
      _flutterTts.setCompletionHandler(() {
        if (mounted) setState(() => _isSpeaking = false);
      });
      _flutterTts.setErrorHandler((_) {
        if (mounted) setState(() => _isSpeaking = false);
      });
      await _flutterTts.setLanguage("en-GB");
      await _flutterTts.setSpeechRate(0.46);
      await _flutterTts.setPitch(1.0);
    } catch (_) {}
  }

  Future<void> _disposeStarterReference() async {
    final player = _starterPlayer;
    final events = _starterEvents;
    final completed = _starterCompletion;
    _starterPlayer = null;
    _starterEvents = null;
    _starterCompletion = null;
    if (completed != null && !completed.isCompleted) completed.complete();
    try { await events?.cancel(); } catch (_) {}
    if (player != null) {
      try { await player.stop().timeout(const Duration(seconds: 3)); } catch (_) {}
      try { await player.dispose().timeout(const Duration(seconds: 3)); } catch (_) {}
    }
  }

  Future<void> _stopExaminer() async {
    if (_bundledStarter) {
      _starterAudioGeneration++;
      await _disposeStarterReference();
      return;
    }
    try {
      await _flutterTts.stop();
    } catch (_) {
      // Speech synthesis may not be installed on this device.
    }
  }

  Future<void> _stopStarterFromButton() async {
    if (!mounted || !_sessionCurrent) return;
    // _stopExaminer invalidates the generation and detaches the old player
    // synchronously. Let the control reflect Stop immediately; the old
    // cleanup cannot affect a new playback attempt.
    final stopping = _stopExaminer();
    setState(() => _isSpeaking = false);
    await stopping;
  }

  Future<void> _playStarterExaminer() async {
    final index = _currentIndex;
    final q = widget.topic.questions[index];
    final generation = ++_starterAudioGeneration;
    bool current() => mounted && _sessionCurrent && !_audioBusy && !_summary &&
        _validQuestionRange && _currentIndex == index &&
        widget.topic.questions[index].id == q.id &&
        generation == _starterAudioGeneration;
    if (!current()) return;
    setState(() {
      _isSpeaking = true;
      _starterAudioError = null;
    });
    try {
      await _disposeStarterReference();
      if (_isPlayingUserAudio && !kIsWeb) await _stopUserAudio();
      if (!current()) return;
      final asset = StudyDeckSpeakingStarterData.assetFor(widget.topic, q);
      final digest = StudyDeckSpeakingStarterData.audioSha256[q.id];
      if (asset == null || digest == null) throw StateError('Unknown prompt');
      await verifyBundledSpeakingReference(asset, digest)
          .timeout(const Duration(seconds: 8));
      if (!current()) return;
      final player = widget.referenceAudioFactory?.call() ??
          ShadowingBundledReferenceAudio();
      final completion = Completer<void>();
      _starterPlayer = player;
      _starterCompletion = completion;
      var resumed = false;
      var ended = false;
      var failed = false;
      _starterEvents = player.completed.listen((_) {
        if (current() && resumed && identical(player, _starterPlayer) &&
            !completion.isCompleted) {
          ended = true;
          completion.complete();
        }
      }, onError: (Object _) {
        if (current() && identical(player, _starterPlayer) &&
            !completion.isCompleted) {
          failed = true;
          completion.complete();
        }
      });
      await player.prepare(asset).timeout(const Duration(seconds: 8));
      if (!current()) return;
      await player.resume().timeout(const Duration(seconds: 5));
      if (!current()) return;
      resumed = true;
      await completion.future.timeout(const Duration(seconds: 30));
      if (current() && failed) throw StateError('Playback failed');
      if (current() && ended) _starterHeard.add(q.id);
    } catch (_) {
      if (current()) {
        setState(() => _starterAudioError =
            'Không phát được bản đọc US có sẵn. Hãy thử lại.');
      }
    } finally {
      if (current()) {
        await _disposeStarterReference();
        if (current()) setState(() => _isSpeaking = false);
      }
    }
  }

  Future<void> _stopUserAudio() async {
    _userPlaybackGeneration++;
    if (kIsWeb) return;
    try {
      await _audioPlayer.stop();
    } catch (_) {
      // Media may already have been released by the platform.
    }
  }

  Future<void> _stopExpiredRecording() async {
    if (kIsWeb) return;
    try {
      await _audioRecorder.stop();
    } catch (_) {}
  }

  void _onScopeChanged() {
    if (!mounted || _sessionCurrent || _sessionExpired) return;
    if (_isRecording && !_recordingTransition) unawaited(_stopExpiredRecording());
    _stopMedia();
    setState(() {
      _sessionExpired = true;
      _answers.clear();
      _contentReviews.clear();
      _receiptStatuses.clear();
      _starterHeard.clear();
      _starterAudioError = null;
      _savingCompletion = false;
      _completionError = null;
      _inputController.clear();
      _userAudioPath = null;
      _userAudioFileName = null;
      _audioImported = false;
      _audioPrepared = false;
      _isRecording = false;
      _recordingError = null;
      _recordSeconds = 0;
      _audioPosition = Duration.zero;
      _audioDuration = Duration.zero;
      _summary = false;
      _reviewing = false;
    });
  }

  @override
  void dispose() {
    _sessionLease.scope.removeListener(_onScopeChanged);
    _prepTimer?.cancel();
    _recordTimer?.cancel();
    if (_mediaInitialized) {
      unawaited(_stopExaminer());
      if (!kIsWeb) {
        _audioPlayer.dispose();
        _recorder?.dispose();
      }
    }
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _playExaminerQuestion() async {
    if (!_sessionCurrent || _audioBusy || !_validQuestionRange) return;
    if (_bundledStarter) {
      await _playStarterExaminer();
      return;
    }
    try {
      if (_isPlayingUserAudio) await _audioPlayer.stop();
      await _flutterTts.stop();
      if (!mounted || !_sessionCurrent || _audioBusy || _summary) return;
      setState(() => _isSpeaking = true);
      final q = widget.topic.questions[_currentIndex];
      await _flutterTts.speak(q.questionText);
      // A platform speak operation may finish starting after scope revocation.
      // Stop it again rather than letting a delayed examiner continue.
      if (!mounted || !_sessionCurrent) await _stopExaminer();
    } catch (_) {
      if (mounted) setState(() => _isSpeaking = false);
    }
  }

  Future<void> _toggleRecording() async {
    if (kIsWeb || !_sessionCurrent || _reviewing || _recordingTransition || _isPickingAudio) {
      return;
    }
    final stopping = _isRecording;
    setState(() {
      _recordingTransition = true;
      _recordingError = null;
    });
    try {
      if (stopping) {
        _recordTimer?.cancel();
        final path = await _audioRecorder.stop();
        if (!mounted || !_sessionCurrent) return;
        final file = path == null || path.isEmpty ? null : File(path);
        final hasAudio =
            file != null && file.existsSync() && file.lengthSync() > 0;
        setState(() {
          _isRecording = false;
          if (hasAudio) {
            _userAudioPath = path;
            _userAudioFileName = 'Bản ghi âm trực tiếp (${_recordSeconds}s)';
            _audioImported = false;
            _audioPrepared = false;
          } else {
            _recordingError = 'Chưa thu được âm thanh. Hãy thử ghi lại.';
          }
        });
        if (!hasAudio) return;
        try {
          await _audioPlayer.setSource(DeviceFileSource(path!))
              .timeout(const Duration(seconds: 8));
          if (mounted && _sessionCurrent && _userAudioPath == path) {
            setState(() => _audioPrepared = true);
          }
        } catch (_) {
          if (mounted && _sessionCurrent) {
            setState(() => _recordingError =
                'Đã có bản ghi âm nhưng chưa phát được. Hãy thử nghe lại.');
          }
        }
      } else {
        final hasPermission = await _audioRecorder.hasPermission();
        if (!mounted || !_sessionCurrent) return;
        if (!hasPermission) {
          setState(() => _recordingError =
              'Chưa có quyền micro. Hãy cấp quyền rồi thử lại, hoặc tải tệp ghi âm.');
          return;
        }
        if (_audioPlayer.state == PlayerState.playing) {
          await _audioPlayer.stop();
        }
        if (_isSpeaking) {
          if (_bundledStarter) {
            await _stopExaminer();
          } else {
            await _flutterTts.stop();
          }
          if (!mounted || !_sessionCurrent) return;
          setState(() => _isSpeaking = false);
        }
        final tempDir = await _privateMedia.directory();
        if (!mounted || !_sessionCurrent) return;
        final filePath =
            '${tempDir.path}/speaking_${DateTime.now().millisecondsSinceEpoch}.m4a';
        await _audioRecorder.start(
          const RecordConfig(encoder: AudioEncoder.aacLc),
          path: filePath,
        );
        if (!mounted || !_sessionCurrent) {
          await _audioRecorder.stop();
          return;
        }
        setState(() {
          _prepTimer?.cancel();
          _prepRemaining = 0;
          _isRecording = true;
          _recordSeconds = 0;
          _userAudioPath = null;
          _userAudioFileName = null;
          _audioImported = false;
          _audioPrepared = false;
          _audioPosition = Duration.zero;
          _audioDuration = Duration.zero;
        });
        _recordTimer?.cancel();
        _recordTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
          if (mounted && _sessionCurrent) setState(() => _recordSeconds = timer.tick);
        });
      }
    } catch (_) {
      _recordTimer?.cancel();
      if (!mounted || !_sessionCurrent) return;
      setState(() {
        _isRecording = false;
        _recordingError = stopping
            ? 'Không lưu được bản ghi âm. Hãy ghi lại.'
            : 'Không thể bắt đầu ghi âm. Vui lòng thử lại.';
      });
    } finally {
      if (mounted && _sessionCurrent) setState(() => _recordingTransition = false);
    }
  }

  Future<({String path, String name})?> _selectAudioFile() async {
    if (widget.audioPicker != null) return widget.audioPicker!();
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['mp3', 'm4a', 'wav', 'aac'],
    );
    if (picked == null || picked.path == null) return null;
    return (path: picked.path!, name: picked.name);
  }

  Future<void> _pickAudioFile() async {
    if (kIsWeb || !_sessionCurrent || _reviewing || _audioBusy) return;
    setState(() => _isPickingAudio = true);
    try {
      if (_isPlayingUserAudio) await _stopUserAudio();
      if (_bundledStarter && _isSpeaking) {
        await _stopExaminer();
        if (!mounted || !_sessionCurrent) return;
        setState(() => _isSpeaking = false);
      }
      final picked = await _selectAudioFile();
      if (!mounted || !_sessionCurrent || picked == null) return;
      final imported = await _privateMedia.importFile(File(picked.path));
      if (!mounted || !_sessionCurrent) return;
      if (imported.lengthSync() == 0) {
        setState(() => _recordingError = 'Tệp trống. Hãy chọn tệp khác.');
        return;
      }
      // Establish the new local source before duration events can arrive.
      // A decoder failure still allows the user to retry or choose another file.
      setState(() {
        _recordingError = null;
        _prepTimer?.cancel();
        _userAudioPath = imported.path;
        _userAudioFileName = picked.name;
        _audioImported = true;
        _audioPrepared = false;
        _recordSeconds = 0;
        _audioPosition = Duration.zero;
        _audioDuration = Duration.zero;
      });
      try {
        await _audioPlayer.setSource(DeviceFileSource(imported.path))
            .timeout(const Duration(seconds: 8));
        if (mounted && _sessionCurrent && _userAudioPath == imported.path) {
          setState(() => _audioPrepared = true);
        }
      } catch (_) {
        if (mounted && _sessionCurrent) {
          setState(() => _recordingError =
              'Đã chọn tệp nhưng chưa phát được. Hãy thử nghe lại.');
        }
      }
    } catch (_) {
      if (mounted && _sessionCurrent) {
        setState(() =>
            _recordingError = 'Không thể chọn tệp âm thanh. Vui lòng thử lại.');
      }
    } finally {
      if (mounted && _sessionCurrent) setState(() => _isPickingAudio = false);
    }
  }

  Future<void> _togglePlayUserAudio() async {
    if (kIsWeb) return;
    final path = _userAudioPath;
    if (!_sessionCurrent || path == null || _audioBusy ||
        _userPlaybackTransition) {
      return;
    }
    final generation = _userPlaybackGeneration;
    bool currentPlayback() => mounted && _sessionCurrent && !_summary &&
        _userPlaybackGeneration == generation && _userAudioPath == path &&
        !_audioBusy;
    setState(() => _userPlaybackTransition = true);
    try {
      if (_isPlayingUserAudio) {
        await _audioPlayer.pause();
      } else {
        await _stopExaminer();
        if (!currentPlayback()) return;
        setState(() {
          _isSpeaking = false;
          _recordingError = null;
        });
        await _audioPlayer.play(DeviceFileSource(path));
        // An immediate stop may race a pending platform resume. Stop again
        // once that operation returns if its question/media is no longer current.
        if (!currentPlayback()) {
          await _stopUserAudio();
        } else {
          setState(() => _audioPrepared = true);
        }
      }
    } catch (_) {
      if (currentPlayback()) {
        setState(() {
          _audioPrepared = false;
          _recordingError = 'Không phát được âm thanh. Hãy thử lại.';
        });
      }
    } finally {
      if (mounted) setState(() => _userPlaybackTransition = false);
    }
  }

  void _removeUserAudio() {
    if (!_sessionCurrent) return;
    unawaited(_stopUserAudio());
    setState(() {
      _recordSeconds = 0;
      _prepRemaining = 60;
      _recordingError = null;
      _userAudioPath = null;
      _userAudioFileName = null;
      _audioImported = false;
      _audioPrepared = false;
      _isPlayingUserAudio = false;
      _audioPosition = Duration.zero;
      _audioDuration = Duration.zero;
    });
  }

  Future<void> _submitCurrentAnswer({bool sessionOnly = false}) async {
    if (!_canSubmit || _summary || !_validQuestionRange) return;
    FocusScope.of(context).unfocus();
    if (_bundledStarter && _isSpeaking) {
      unawaited(_stopExaminer());
      setState(() => _isSpeaking = false);
    }
    final index = _currentIndex;
    final answer = (
      text: _inputController.text.trim(),
      path: _userAudioPath,
      name: _userAudioFileName,
      seconds: _recordSeconds,
      imported: _audioImported,
      prepared: _audioAvailable,
    );
    final confirmedAt = DateTime.now().toUtc();
    var status = SpeakingCompletionWrite.untracked;
    if (!sessionOnly) {
      setState(() {
        _savingCompletion = true;
        _completionError = null;
      });
      // Freeze response evidence at explicit confirmation. The persistence
      // contract receives only actual prompt identity, timestamp and kind.
      // Neither response text nor media/path is passed to storage.
      try {
        status = await _completionStore.record(
          topic: widget.topic,
          question: widget.topic.questions[index],
          typed: answer.text.isNotEmpty,
          recorded: answer.prepared,
          confirmedAt: confirmedAt,
        );
      } catch (_) {
        if (!mounted || !_sessionCurrent || _currentIndex != index) return;
        setState(() {
          _savingCompletion = false;
          _completionError =
              'Chưa lưu được tiến độ trên thiết bị. Thử lại hoặc tiếp tục chỉ trong phiên.';
        });
        return;
      }
      if (!mounted || !_sessionCurrent || _currentIndex != index) return;
    }
    setState(() {
      _savingCompletion = false;
      _completionError = null;
      _answers[index] = answer;
      _receiptStatuses[index] = status;
    });
    if (index + 1 == widget.topic.questions.length) {
      _showSummary();
    } else {
      _openQuestion(index + 1);
    }
  }

  void _stopMedia() {
    _prepTimer?.cancel();
    _recordTimer?.cancel();
    unawaited(_stopUserAudio());
    unawaited(_stopExaminer());
    _isSpeaking = false;
    _isPlayingUserAudio = false;
  }

  void _openQuestion(int index) {
    if (!_sessionCurrent ||
        index < widget.initialQuestionIndex ||
        index >= widget.topic.questions.length) {
      return;
    }
    _stopMedia();
    final answer = _answers[index];
    setState(() {
      _summary = false;
      _reviewing = answer != null;
      _prepRemaining = 60;
      _currentIndex = index;
      _showInlineHint = false;
      _recordingError = null;
      _starterAudioError = null;
      _completionError = null;
      _recordSeconds = answer?.seconds ?? 0;
      _userAudioPath = answer?.path;
      _userAudioFileName = answer?.name;
      _audioImported = answer?.imported ?? false;
      _audioPrepared = answer?.prepared ?? false;
      _audioPosition = Duration.zero;
      _audioDuration = Duration.zero;
      _inputController.text = answer?.text ?? '';
    });
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
    if (!_reviewing && !_bundledStarter) _playExaminerQuestion();
  }

  void _showSummary() {
    if (!_sessionCurrent) return;
    _stopMedia();
    setState(() {
      _summary = true;
      _reviewing = false;
    });
  }

  Widget _buildSummary() {
    final total = widget.topic.questions.length - widget.initialQuestionIndex;
    final audio = _answers.values.where((a) => a.path != null && a.prepared).length;
    final unverified = _answers.values.where((a) => a.path != null && !a.prepared).length;
    final typed = _answers.values.where((a) => a.text.isNotEmpty).length;
    final saved = _receiptStatuses.values.where((status) =>
        status == SpeakingCompletionWrite.saved ||
        status == SpeakingCompletionWrite.alreadySaved).length;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Tổng kết phiên nói')),
      bottomNavigationBar: SafeArea(
          child: Padding(
        padding: const EdgeInsets.all(16),
        child: FilledButton(
            style: _sessionConfirmStyle(context),
            onPressed: () => Navigator.pop(context),
            child: Text(_bundledStarter ? 'Về phần luyện nói' : 'Về danh sách chủ đề')),
      )),
      body: SafeArea(
          child: ResponsiveContent(
              child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Bạn đã hoàn thành phiên luyện nói!', style: text.titleLarge),
          const SizedBox(height: AppSpace.s12),
          Container(
            decoration: LearnHub.surface(context),
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Icon(Icons.check_circle_outline_rounded,
                    color: AppColors.of(context).primary, size: 40),
                const SizedBox(height: AppSpace.s8),
                Text('Đã hoàn thành ${_answers.length}/$total câu',
                    textAlign: TextAlign.center,
                    style: text.titleLarge?.copyWith(
                        color: AppColors.of(context).onSurface)),
                const SizedBox(height: AppSpace.s4),
                Text('$audio câu có âm thanh · $typed câu có văn bản',
                    textAlign: TextAlign.center,
                    style: text.bodyMedium?.copyWith(
                        color: AppColors.of(context).onSurfaceVariant)),
                const SizedBox(height: AppSpace.s8),
                LinearProgressIndicator(
                  value: _answers.length / total,
                  semanticsLabel: 'Tiến độ phiên nói',
                  color: _sessionProgressColor(context),
                  backgroundColor:
                      AppColors.of(context).surfaceContainerHighest,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.s12),
          const Text('Chỉ giữ trong phiên này. Sau khi rời, không thể xem lại.',
              textAlign: TextAlign.center),
          const Text('Không chấm điểm IELTS · Không đồng bộ tài khoản',
              textAlign: TextAlign.center),
          if (unverified > 0) ...[
            const SizedBox(height: AppSpace.s8),
            Text('$unverified tệp chưa phát được lúc xác nhận; không tính là câu có âm thanh.',
                textAlign: TextAlign.center, style: text.bodyMedium),
          ],
          if (_sessionLease.owner != null) ...[
            const SizedBox(height: AppSpace.s8),
            Text('Tiến độ đã lưu trên thiết bị: $saved/${_answers.length} câu xác nhận.',
                textAlign: TextAlign.center, style: text.bodyMedium),
            if (saved < _answers.length)
              Text('${_answers.length - saved} câu chỉ giữ trong phiên này.',
                  textAlign: TextAlign.center, style: text.bodySmall),
          ],
          if (_contentReviews.values.any((review) => review.isComplete)) ...[
            const SizedBox(height: AppSpace.s8),
            Text(
              'Đã tự đánh giá nội dung ${_contentReviews.values.where((review) => review.isComplete).length}/${_answers.length} câu',
              textAlign: TextAlign.center,
              style: text.bodyMedium,
            ),
          ],
          const SizedBox(height: AppSpace.s20),
          Text('Xem lại câu trả lời', style: text.titleMedium),
          const SizedBox(height: AppSpace.s8),
          if (_isPart1) ...[
            for (final entry in _answers.entries) _buildReviewEntry(entry.key),
          ] else ...[
            if (_answers.keys.any((index) =>
                widget.topic.questions[index].part == SpeakingPart.part1)) ...[
              Text(
                  'Part 1 · ${_answers.keys.where((index) => widget.topic.questions[index].part == SpeakingPart.part1).length} câu hỏi ngắn',
                  style: text.titleSmall),
              const SizedBox(height: AppSpace.s8),
              for (final index in _answers.keys.where((index) =>
                  widget.topic.questions[index].part == SpeakingPart.part1))
                _buildReviewEntry(index),
            ],
            if (_answers.keys.any((index) =>
                widget.topic.questions[index].part == SpeakingPart.part2)) ...[
              Text('Part 2 · Cue Card', style: text.titleSmall),
              const SizedBox(height: AppSpace.s8),
              for (final index in _answers.keys.where((index) =>
                  widget.topic.questions[index].part == SpeakingPart.part2))
                _buildReviewEntry(index),
            ],
            if (_answers.keys.any((index) =>
                widget.topic.questions[index].part == SpeakingPart.part3)) ...[
              Text(
                  'Part 3 · ${_answers.keys.where((index) => widget.topic.questions[index].part == SpeakingPart.part3).length} câu thảo luận',
                  style: text.titleSmall),
              const SizedBox(height: AppSpace.s8),
              for (final index in _answers.keys.where((index) =>
                  widget.topic.questions[index].part == SpeakingPart.part3))
                _buildReviewEntry(index),
            ],
          ],
        ],
      )))),
    );
  }

  Widget _buildReviewEntry(int index) {
    final answer = _answers[index]!;
    final question = widget.topic.questions[index];
    final cue = question.part == SpeakingPart.part2;
    final partIndex = _sectionQuestionNumber(index);
    final media = [
      if (answer.path != null)
        answer.prepared ? 'Âm thanh' : 'Tệp chưa phát được',
      if (answer.text.isNotEmpty) 'Văn bản',
    ].join(' + ');
    final review = _contentReviews[index];
    final selfScore = review?.score;
    final suffix = review == null || review.answered == 0
        ? ''
        : selfScore == null
            ? ' · Tự đánh giá: đã chọn ${review.answered}/${review.criteria.length} mục'
            : ' · Tự đánh giá $selfScore/${review.criteria.length}';
    final needsPractice = <String>[
      if (review != null)
        for (var i = 0; i < review.criteria.length; i++)
          if (review.choice(i) == false) review.criteria[i],
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s12),
      child: DecoratedBox(
        decoration: LearnHub.surface(context),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.card),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            leading: !_isPart1
                ? Icon(answer.prepared
                    ? Icons.volume_up_rounded
                    : Icons.edit_note_rounded)
                : null,
            title: Text(question.questionText),
            subtitle: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(cue
                    ? 'Cue Card · $media$suffix'
                    : 'Câu $partIndex · $media$suffix'),
                for (final criterion in needsPractice)
                  Text('Bạn chọn cần luyện: $criterion'),
              ],
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _openQuestion(index),
          ),
        ),
      ),
    );
  }

  int _sectionQuestionNumber(int index) {
    final part = widget.topic.questions[index].part;
    return widget.topic.questions
        .take(index + 1)
        .where((question) => question.part == part)
        .length;
  }

  int _sectionQuestionCount(SpeakingPart part) => widget.topic.questions
      .where((question) => question.part == part)
      .length;

  Future<void> _confirmLeave() async {
    if (!_sessionCurrent || _leaving || _savingCompletion) return;
    _leaving = true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Rời phiên luyện nói?'),
        content: const Text('Câu trả lời chỉ giữ trong phiên này. Nếu rời, bạn sẽ không thể xem lại.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Tiếp tục luyện')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Rời phiên')),
        ],
      ),
    );
    _leaving = false;
    if (mounted && _sessionCurrent && leave == true) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => StudyTimeRoutePhase(
        active: _sessionCurrent && _validQuestionRange,
        child: _buildSessionPage(context),
      );

  Widget _buildSessionPage(BuildContext context) {
    if (!_sessionCurrent) {
      return Scaffold(
        appBar: AppBar(title: Text(_bundledStarter ? 'Luyện nói StudyDeck' : 'Luyện nói IELTS')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('Phiên luyện nói đã kết thúc. Hãy mở lại chủ đề để luyện tiếp.',
                textAlign: TextAlign.center),
          ),
        ),
      );
    }
    if (!_validQuestionRange) {
      return Scaffold(
        appBar: AppBar(title: Text(_bundledStarter ? 'Luyện nói StudyDeck' : 'Luyện nói IELTS')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('Chưa có câu hỏi để luyện tập. Hãy quay lại danh sách chủ đề.',
                textAlign: TextAlign.center),
          ),
        ),
      );
    }
    if (_summary) return _buildSummary();
    final currentQ = widget.topic.questions[_currentIndex];
    final totalQ = widget.topic.questions.length;
    return PopScope(
      canPop: !_reviewing && !_hasSessionContent,
      onPopInvokedWithResult: (popped, _) {
        if (popped) return;
        if (_reviewing) {
          _showSummary();
        } else if (_hasSessionContent) {
          unawaited(_confirmLeave());
        }
      },
      child: _buildPractice(currentQ, totalQ),
    );
  }

  Color _sessionProgressColor(BuildContext context) =>
      AppColors.of(context).brightness == Brightness.dark
          ? LearnHub.green
          : AppTheme.tintGreenText;

  ButtonStyle _sessionConfirmStyle(BuildContext context) {
    final colors = AppColors.of(context);
    return FilledButton.styleFrom(
      backgroundColor: LearnHub.green,
      foregroundColor: LearnHub.ink,
      disabledBackgroundColor: colors.surfaceContainerHighest,
      disabledForegroundColor: colors.onSurfaceVariant,
      minimumSize: const Size(0, 48),
    );
  }

  String _confirmationLabel(int totalQ) {
    if (_currentIndex + 1 == totalQ) return 'Xác nhận & xem tổng kết';
    final current = widget.topic.questions[_currentIndex].part;
    final next = widget.topic.questions[_currentIndex + 1].part;
    if (current != next) {
      return switch (next) {
        SpeakingPart.part1 => 'Xác nhận & sang Part 1',
        SpeakingPart.part2 => 'Xác nhận & sang Part 2',
        SpeakingPart.part3 => 'Xác nhận & sang Part 3',
      };
    }
    return 'Xác nhận & tiếp tục';
  }

  String _sessionPartLabel() {
    final parts = widget.topic.questions
        .skip(widget.initialQuestionIndex)
        .map((q) => q.part.index + 1)
        .toSet()
        .toList()..sort();
    if (parts.length == 1) return 'Part ${parts.single}';
    return 'Part ${parts.first}–${parts.last}';
  }

  Widget _buildSaveAnswer(int totalQ) {
    final button = FilledButton(
      key: const ValueKey('speaking-save-answer'),
      style: _sessionConfirmStyle(context),
      onPressed: _canSubmit ? () => unawaited(_submitCurrentAnswer()) : null,
      child: Text(_savingCompletion ? 'Đang lưu tiến độ…' : _confirmationLabel(totalQ)),
    );
    if (_completionError == null) return button;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(_completionError!, style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppColors.of(context).error)),
        const SizedBox(height: AppSpace.s8),
        button,
        TextButton(
            onPressed: _canSubmit
                ? () => unawaited(_submitCurrentAnswer(sessionOnly: true))
                : null,
            child: const Text('Tiếp tục chỉ trong phiên')),
      ],
    );
  }

  Widget _buildPractice(SpeakingQuestion currentQ, int totalQ) {
    return Scaffold(
      bottomNavigationBar: !_reviewing
          ? Padding(
              padding: EdgeInsets.only(
                  bottom: MediaQuery.viewInsetsOf(context).bottom),
              child: SafeArea(
                child: Align(
                  alignment: Alignment.topCenter,
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints:
                        const BoxConstraints(maxWidth: AppSpace.pageWidth),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: SizedBox(
                        width: double.infinity,
                        child: _buildSaveAnswer(totalQ),
                      ),
                    ),
                  ),
                ),
              ),
            )
          : null,
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0.5,
        leading: _reviewing
            ? BackButton(onPressed: _showSummary)
            : const AppBackButton(),
        toolbarHeight: 16 + MediaQuery.textScalerOf(context).scale(42),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              switch (currentQ.part) {
                SpeakingPart.part1 => _bundledStarter
                    ? 'Luyện nói StudyDeck'
                    : (_isPart1 ? widget.topic.title : 'Part 1 · Phỏng vấn ngắn'),
                SpeakingPart.part2 => 'Part 2 · Cue Card',
                SpeakingPart.part3 => 'Part 3 · Thảo luận',
              },
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.of(context).onSurface),
            ),
            Text(
              _isPart1
                  ? 'Câu ${_currentIndex + 1}/$totalQ • ${currentQ.part.label}'
                  : 'Câu ${_sectionQuestionNumber(_currentIndex)}/${currentQ.part == SpeakingPart.part2 && !widget.topic.questions.any((q) => q.part == SpeakingPart.part1) ? totalQ : _sectionQuestionCount(currentQ.part)}',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall!
                  .copyWith(color: AppColors.of(context).onSurfaceVariant),
            ),
          ],
        ),
      ),
      body: ResponsiveContent(
          child: SingleChildScrollView(
        controller: _scrollController,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 0. Submission progress (no jump controls).
            _buildQuestionNavigationBar(totalQ),

            // 1. Examiner Card
            _buildExaminerCard(currentQ),
            const SizedBox(height: 14),

            if (!_reviewing) ...[
              if (!kIsWeb || currentQ.part == SpeakingPart.part2) ...[
                _timing(currentQ),
                const SizedBox(height: 8),
              ],
              _buildRecordingSection(),
              const SizedBox(height: 14),
              Text(_privacy, textAlign: TextAlign.center),
              const SizedBox(height: 8),
            ] else ...[
              Text('Câu trả lời của bạn',
                  style: Theme.of(context).textTheme.titleMedium),
              if (_inputController.text.isNotEmpty) Text(_inputController.text),
              _buildUserAudioPlayer(),
              if (_recordingError != null) Text(_recordingError!),
              const SizedBox(height: AppSpace.s8),
              _buildContentReview(currentQ),
              if (currentQ.sampleAnswerBand8.trim().isNotEmpty) ...[
                const SizedBox(height: AppSpace.s8),
                Text('Câu trả lời tham khảo',
                    style: Theme.of(context).textTheme.titleSmall),
                Text(currentQ.sampleAnswerBand8.trim()),
              ],
              const SizedBox(height: AppSpace.s12),
              FilledButton(
                  onPressed: _showSummary, child: const Text('Về tổng kết')),
            ],
            const SizedBox(height: AppSpace.s40),
          ],
        ),
      )),
    );
  }

  Widget _buildQuestionNavigationBar(int totalQ) {
    final sessionTotal = totalQ - widget.initialQuestionIndex;
    final submittedCount = _answers.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: AppSpace.s8,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text('$submittedCount/$sessionTotal câu đã xác nhận',
                  style: Theme.of(context).textTheme.labelMedium),
              if (!_isPart1)
                Text(
                  _sessionPartLabel(),
                  style: Theme.of(context).textTheme.labelSmall,
                ),
            ],
          ),
          const SizedBox(height: AppSpace.s4),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              minHeight: 6,
              value: submittedCount / sessionTotal,
              semanticsLabel:
                  'Tiến độ luyện nói: $submittedCount/$sessionTotal câu đã xác nhận',
              backgroundColor: AppColors.of(context).surfaceContainerHighest,
              color: _sessionProgressColor(context),
            ),
          ),
        ],
      ),
    );
  }

  // Examiner Card
  Widget _buildExaminerCard(SpeakingQuestion q) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.of(context).outline, width: 1.5),
        boxShadow: const [
          AppColors.cardShadow,
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                    switch (q.part) {
                      SpeakingPart.part1 => 'CÂU HỎI',
                      SpeakingPart.part2 => 'ĐỀ BÀI',
                      SpeakingPart.part3 => 'CÂU HỎI PART 3',
                    },
                    style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).primary)),
              ),
              IconButton.outlined(
                onPressed: q.ideaHints.isEmpty && q.usefulVocab.isEmpty
                    ? null
                    : () => setState(() => _showInlineHint = !_showInlineHint),
                tooltip: _showInlineHint ? 'Ẩn gợi ý' : 'Gợi ý',
                isSelected: _showInlineHint,
                icon: const Icon(Icons.lightbulb_outline_rounded, size: 20),
                selectedIcon: const Icon(Icons.lightbulb_rounded, size: 20),
              ),
            ],
          ),
          Text(
            q.questionText,
            style: Theme.of(context).textTheme.titleLarge!.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.of(context).onSurface,
                  height: 1.4,
                ),
          ),
          if (q.cueCardPrompts != null && q.cueCardPrompts!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('You should say:',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF92400E))),
                  const SizedBox(height: 3),
                  ...q.cueCardPrompts!.map((p) => Text('• $p',
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall!
                          .copyWith(color: const Color(0xFF78350F)))),
                ],
              ),
            ),
          ],
          if (_bundledStarter)
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 4),
              child: Text('Bản đọc máy US có sẵn · 1.0x',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.of(context).onSurfaceVariant)),
            ),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _audioBusy ? null : (_bundledStarter && _isSpeaking
                  ? _stopStarterFromButton : _playExaminerQuestion),
              icon: Icon(
                _bundledStarter && _isSpeaking ? Icons.stop_rounded :
                    (_isSpeaking ? Icons.volume_up_rounded : Icons.volume_up_outlined),
                size: 18,
              ),
              label: Text(_bundledStarter
                  ? (_isSpeaking ? 'Dừng phát' : (_starterHeard.contains(q.id)
                      ? 'Nghe lại câu hỏi' : 'Nghe câu hỏi'))
                  : (_isSpeaking ? 'Đang đọc…' : 'Nghe câu hỏi')),
              style: OutlinedButton.styleFrom(
                backgroundColor: AppColors.of(context).surface,
                foregroundColor: AppColors.of(context).onSurface,
                disabledBackgroundColor:
                    AppColors.of(context).surfaceContainerHighest,
                disabledForegroundColor:
                    AppColors.of(context).onSurfaceVariant,
                side: BorderSide(color: AppColors.of(context).outline),
              ),
            ),
          ),
          if (_bundledStarter && _starterHeard.contains(q.id))
            Text('Đã nghe trọn câu hỏi',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.of(context).onSurfaceVariant)),
          if (_bundledStarter && _starterAudioError != null)
            Text(_starterAudioError!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.of(context).error)),
          if (_showInlineHint) _buildInlineHint(q),
        ],
      ),
    );
  }

  Widget _buildInlineHint(SpeakingQuestion q) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const ValueKey('speaking-part1-inline-hint'),
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF7D6),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.lightbulb_outline_rounded,
                size: 18, color: Color(0xFF713F12)),
            const SizedBox(width: AppSpace.s8),
            Expanded(
              child: DefaultTextStyle.merge(
                style: theme.textTheme.bodySmall!.copyWith(
                  color: const Color(0xFF422006),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        q.part == SpeakingPart.part1
                            ? 'Gợi ý dàn ý A.R.E.A'
                            : 'Gợi ý trả lời',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    ...q.ideaHints.map((hint) => Text(hint)),
                    ...q.usefulVocab
                        .map((item) => Text('${item.word}: ${item.meaning}')),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String get _audioStatus {
    if (kIsWeb) {
      return 'Trên web, hãy nhập câu trả lời. Ghi âm và chọn tệp chỉ có trong ứng dụng.';
    }
    if (_isPickingAudio) return 'Đang chọn tệp…';
    if (_recordingTransition) {
      return _isRecording ? 'Đang lưu bản ghi…' : 'Đang mở micro…';
    }
    if (_recordingError != null) return _recordingError!;
    if (_isRecording) return 'Đang ghi âm · ${_clock(_recordSeconds)}';
    if (_userAudioPath != null) {
      if (!_audioAvailable) return 'Tệp chưa phát được. Nghe lại hoặc nhập văn bản.';
      return _audioImported
          ? 'Đã chọn tệp âm thanh · Có thể nghe lại'
          : 'Đã có bản ghi âm · Có thể nghe lại';
    }
    return 'Ghi âm câu trả lời hoặc chọn tệp có sẵn.';
  }

  Widget _buildContentReview(SpeakingQuestion question) {
    final index = _currentIndex;
    final answer = _answers[index]!;
    final review = _contentReviews.putIfAbsent(
        index, () => SpeakingContentReview(question));
    bool isCurrent() => _sessionCurrent && _reviewing &&
        _currentIndex == index && identical(_contentReviews[index], review);
    final evidence = SpeakingTextEvidence.observe(question, answer.text);
    final text = Theme.of(context).textTheme;
    final score = review.score;
    return Container(
      decoration: LearnHub.surface(context),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.card),
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          key: ValueKey('speaking-content-review-$index'),
          title: const Text('Tự đánh giá nội dung'),
          subtitle: Text(score == null
              ? '${review.answered}/${review.criteria.length} mục đã chọn'
              : 'Tự đánh giá: $score/${review.criteria.length} mục đạt'),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (evidence != null) ...[
              Text('Văn bản đã nhập: ${evidence.wordCount} từ (ước lượng)',
                  style: text.bodyMedium),
              if (evidence.vocabularyMatches.isNotEmpty)
                Text('Từ gợi ý xuất hiện: ${evidence.vocabularyMatches.join(', ')}. '
                    'Chỉ ghi nhận từ xuất hiện, không đánh giá cách dùng.'),
            ],
            const SizedBox(height: AppSpace.s8),
            Text(
                answer.path == null || !answer.prepared
                    ? 'Đọc lại câu trả lời rồi tự chọn mức hoàn thành.'
                    : 'Nghe lại bản ghi hoặc đọc văn bản rồi tự chọn. Ứng dụng không phân tích bản ghi.',
                style: text.bodySmall),
            const SizedBox(height: AppSpace.s8),
            for (var i = 0; i < review.criteria.length; i++) ...[
              Text(review.criteria[i], style: text.bodyMedium),
              Wrap(
                spacing: AppSpace.s8,
                children: [
                  ChoiceChip(
                    key: ValueKey('speaking-content-yes-$i'),
                    label: const Text('Đạt'),
                    selected: review.choice(i) == true,
                    onSelected: (_) {
                      if (isCurrent()) {
                        setState(() => review.select(i, true));
                      }
                    },
                  ),
                  ChoiceChip(
                    key: ValueKey('speaking-content-no-$i'),
                    label: const Text('Cần luyện'),
                    selected: review.choice(i) == false,
                    onSelected: (_) {
                      if (isCurrent()) {
                        setState(() => review.select(i, false));
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.s8),
            ],
            const Text('Đây là kết quả tự đánh giá nội dung, không phải '
                'điểm IELTS, phát âm, ngữ pháp hay độ trôi chảy.'),
          ],
        ),
      ),
    );
  }

  Widget _buildAnswerInput() {
    return TextField(
      controller: _inputController,
      onChanged: (_) => setState(() {}),
      readOnly: _reviewing || _audioBusy,
      minLines: kIsWeb ? 4 : 2,
      maxLines: kIsWeb ? 6 : 4,
      decoration: InputDecoration(
        labelText: kIsWeb
            ? 'Trả lời bằng văn bản'
            : 'Câu trả lời (tùy chọn nhập)',
        alignLabelWithHint: true,
        hintText: 'Nhập câu trả lời tiếng Anh',
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.button),
        ),
      ),
    );
  }

  Widget _buildRecordingSection() {
    final colors = AppColors.of(context);
    if (kIsWeb) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildAnswerInput(),
          const SizedBox(height: AppSpace.s8),
          Text(_audioStatus, style: Theme.of(context).textTheme.bodySmall),
        ],
      );
    }
    final audioActionStyle = OutlinedButton.styleFrom(
      minimumSize: const Size(0, 44),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      foregroundColor: colors.onSurface,
      side: BorderSide(color: colors.outline),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.button),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
          if (_userAudioPath != null) ...[
            _buildUserAudioPlayer(),
            const SizedBox(height: AppSpace.s8),
          ],
          Wrap(
            spacing: 8,
            runSpacing: AppSpace.s8,
            alignment: WrapAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: kIsWeb ||
                        _reviewing ||
                        _recordingTransition ||
                        _isPickingAudio
                    ? null
                    : _toggleRecording,
                style: audioActionStyle.copyWith(
                  backgroundColor: WidgetStateProperty.resolveWith(
                    (states) => states.contains(WidgetState.disabled)
                        ? colors.surfaceContainerHighest
                        : (_isRecording
                            ? colors.errorContainer
                            : LearnHub.green),
                  ),
                  foregroundColor: WidgetStateProperty.resolveWith(
                    (states) => states.contains(WidgetState.disabled)
                        ? colors.onSurfaceVariant
                        : (_isRecording
                            ? colors.onErrorContainer
                            : LearnHub.ink),
                  ),
                ),
                icon: Icon(
                  _isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                  size: AppDimensions.iconSmall,
                ),
                label: Text(_isRecording
                    ? 'Dừng ghi âm'
                    : (_userAudioPath != null
                        ? 'Ghi lại'
                        : 'Ghi âm')),
              ),
              OutlinedButton.icon(
                onPressed:
                    kIsWeb || _reviewing || _audioBusy ? null : _pickAudioFile,
                icon: const Icon(Icons.file_upload_outlined,
                    size: AppDimensions.iconSmall),
                label: Text(_userAudioPath != null
                    ? 'Thay tệp âm thanh'
                    : 'Chọn tệp âm thanh'),
                style: audioActionStyle.copyWith(
                  backgroundColor: WidgetStateProperty.resolveWith((states) =>
                      states.contains(WidgetState.disabled)
                          ? colors.surfaceContainerHighest
                          : LearnHub.sky),
                  foregroundColor: WidgetStateProperty.resolveWith((states) =>
                      states.contains(WidgetState.disabled)
                          ? colors.onSurfaceVariant
                          : LearnHub.ink),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_recordingError != null || _audioBusy ||
              _userAudioPath != null)
            Semantics(
              liveRegion: true,
              child: Container(
                padding: _recordingError != null
                    ? const EdgeInsets.all(10)
                    : EdgeInsets.zero,
                decoration: _recordingError != null
                    ? BoxDecoration(
                        color: colors.errorContainer,
                        borderRadius: BorderRadius.circular(AppRadius.button),
                      )
                    : null,
                child: Text(
                  _audioStatus,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.w600,
                        color: _recordingError != null
                            ? colors.onErrorContainer
                            : (_isRecording || _recordingError != null
                                ? colors.error
                                : colors.onSurfaceVariant),
                      ),
                ),
              ),
            ),

          const SizedBox(height: AppSpace.s8),
          _buildAnswerInput(),
      ],
    );
  }

  // Audio Player Widget phát lại giọng người dùng
  Widget _buildUserAudioPlayer() {
    if (_userAudioPath == null) return const SizedBox.shrink();

    final posMin = _audioPosition.inMinutes.toString().padLeft(2, '0');
    final posSec = (_audioPosition.inSeconds % 60).toString().padLeft(2, '0');
    final durMin = _audioDuration.inMinutes.toString().padLeft(2, '0');
    final durSec = (_audioDuration.inSeconds % 60).toString().padLeft(2, '0');

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF86EFAC)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.volume_up_rounded,
                  color: Color(0xFF16A34A), size: AppDimensions.iconSmall),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _userAudioFileName ?? 'Bản ghi âm câu trả lời',
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF166534),
                      ),
                ),
              ),
              if (!_reviewing)
                IconButton(
                  icon: const Icon(Icons.close_rounded,
                      size: AppDimensions.iconExtraSmall,
                      color: Color(0xFFEF4444)),
                  tooltip: 'Xóa bản ghi âm',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: _reviewing || _audioBusy ? null : _removeUserAudio,
                ),
            ],
          ),
          const SizedBox(height: AppSpace.s4),
          Row(
            children: [
              SizedBox.square(
                dimension: AppDimensions.touchTarget,
                child: IconButton(
                  key: const ValueKey('speaking-user-audio-playback'),
                  tooltip: _isPlayingUserAudio
                      ? 'Tạm dừng bản ghi âm'
                      : 'Phát lại bản ghi âm',
                  style: IconButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size.square(AppDimensions.touchTarget),
                    visualDensity: VisualDensity.standard,
                    tapTargetSize: MaterialTapTargetSize.padded,
                  ),
                  onPressed: _audioBusy || _userPlaybackTransition
                      ? null : _togglePlayUserAudio,
                  icon: Container(
                    width: 32,
                    height: 32,
                    decoration: const BoxDecoration(
                      color: Color(0xFF16A34A),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _isPlayingUserAudio
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: AppDimensions.iconSmall,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    thumbShape:
                        const RoundSliderThumbShape(enabledThumbRadius: 5),
                    trackHeight: 3,
                    activeTrackColor: const Color(0xFF16A34A),
                    inactiveTrackColor: const Color(0xFF64748B),
                    thumbColor: const Color(0xFF16A34A),
                    overlayShape:
                        const RoundSliderOverlayShape(overlayRadius: 10),
                  ),
                  child: Slider(
                    value: _audioPosition.inMilliseconds
                        .clamp(
                            0,
                            _audioDuration.inMilliseconds > 0
                                ? _audioDuration.inMilliseconds
                                : 1)
                        .toDouble(),
                    max: (_audioDuration.inMilliseconds > 0
                            ? _audioDuration.inMilliseconds
                            : 1)
                        .toDouble(),
                    onChanged: _audioBusy || _audioDuration <= Duration.zero
                        ? null
                        : (val) {
                            _audioPlayer.seek(Duration(milliseconds: val.toInt()));
                          },
                  ),
                ),
              ),
              Text(
                '$posMin:$posSec / ${_audioDuration > Duration.zero ? '$durMin:$durSec' : '--:--'}',
                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    fontWeight: FontWeight.w600,
                    // Player surface is a fixed light tint in both themes.
                    color: const Color(0xFF166534)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
