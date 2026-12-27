import '../../../../core/storage/user_scope.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart'
    show kIsWeb, kDebugMode, visibleForTesting, Uint8List;
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:record/record.dart';
import 'package:audioplayers/audioplayers.dart';
import '../../../../core/storage/scoped_temporary_files.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../app/theme.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/learn_hub.dart';
import '../models/speaking_shadowing_model.dart';
import '../data/studydeck_shadowing_audio_data.dart';
import '../services/shadowing_reference_audio.dart';
import '../services/shadowing_audio_pilot.dart';
import '../services/shadowing_self_review.dart';
import '../services/shadowing_completion_store.dart';

/// A widget-test harness only. Production has no pilot transport.
@visibleForTesting
class ShadowingPilotFixture extends InheritedWidget {
  const ShadowingPilotFixture(
      {super.key, required this.pilot, required super.child});
  final ShadowingAudioPilot pilot;
  @override
  bool updateShouldNotify(ShadowingPilotFixture oldWidget) =>
      pilot != oldWidget.pilot;
}

class SpeakingShadowingScreen extends StatefulWidget {
  final ShadowingExercise exercise;
  @visibleForTesting
  final ShadowingReferenceAudio Function()? referenceAudioFactory;

  const SpeakingShadowingScreen({
    super.key,
    required this.exercise,
    this.referenceAudioFactory,
  });

  @override
  State<SpeakingShadowingScreen> createState() =>
      _SpeakingShadowingScreenState();
}

class _SpeakingShadowingScreenState extends State<SpeakingShadowingScreen> {
  final FlutterTts _flutterTts = FlutterTts();
  final ScopedTemporaryFiles _privateMedia = ScopedTemporaryFiles();
  late final _completionStore = ShadowingCompletionStore(expectedLease: _privateMedia.lease);
  final AudioRecorder _audioRecorder = AudioRecorder();
  final AudioPlayer _audioPlayer = AudioPlayer();
  ShadowingReferenceAudio? _referencePlayer;
  StreamSubscription<void>? _referenceEvents;
  Completer<void>? _referenceCompleted;
  final _sampleHeardIds = <String>{};
  bool get _bundledModel => StudyDeckShadowingAudioData.isBundledExercise(widget.exercise.id);

  int _currentIndex = 0;
  bool _isPlayingNative = false;
  bool _isPlayingUser = false;
  bool _isRecording = false;
  bool _startingRecording = false;
  bool _startFailed = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;
  Timer? _recordTimeoutTimer;
  late final Future<bool> _ttsReady;
  int _ttsRequest = 0;
  String? _ttsError;
  double _speechRate = 0.44; // 1.0x normal, 0.35 is 0.75x slow
  String _selectedAccent = 'en-US';

  // Only files prepared by the local decoder for this session qualify.
  final _clips = <String, String>{};
  final _selfReviews = <String, ShadowingSelfReview>{};
  String? _pendingPath;
  int _attempt = 0;
  bool _checking = false;
  ShadowingAttempt? _reviewAttempt;
  ShadowingReview? _review;
  bool _reviewing = false;
  bool _summaryOpen = false;

  void _clearReview() {
    _reviewAttempt = null;
    _review = null;
    _reviewing = false;
  }

  Uint8List? _fixtureBytes(String path) {
    try {
      final file = File(path).openSync();
      try {
        final length = file.lengthSync();
        if (length <= 0 || length > ShadowingAudioPilot.maxBytes) return null;
        final bytes = file.readSync(length);
        return bytes.length == length && file.lengthSync() == length
            ? bytes
            : null;
      } finally {
        file.closeSync();
      }
    } on FileSystemException {
      return null;
    }
  }

  ShadowingAttempt? _prepareReview(String path, Duration duration) {
    if (!kDebugMode || !_current) return null;
    final pilot =
        context.getInheritedWidgetOfExactType<ShadowingPilotFixture>()?.pilot;
    if (pilot == null || !pilot.available) return null;
    // Only in the fixture harness. Never interfere with normal local playback.
    final bytes = _fixtureBytes(path);
    if (bytes == null) return null;
    return pilot.prepare(
        lease: _privateMedia.lease,
        sentence: _currentSentence,
        decodedDuration: duration,
        bytes: bytes);
  }

  Future<bool> _confirmReview() async {
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => ListenableBuilder(
            listenable: UserScope.instance,
            builder: (_, child) => AlertDialog(
              scrollable: true,
              title: const Text('Thử nhận xét bản ghi?'),
              content: Text(_current
                  ? 'Chỉ lượt này dùng bản ghi vừa thu và câu mẫu trong bộ thử cục bộ. '
                      'Không gửi ra mạng, không lưu nhận xét vào hồ sơ. '
                      'Phản hồi mô phỏng, không chấm IELTS. Bạn có thể hủy và vẫn nghe lại.'
                  : 'Phiên luyện đã kết thúc'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Hủy')),
                if (_current)
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Đồng ý lượt này')),
              ],
            ),
          ),
        ) ??
        false;
  }

  Future<void> _requestReview() async {
    final attempt = _reviewAttempt;
    if (attempt == null || !_current || _busy || _isPlayingUser) return;
    bool current() =>
        _current &&
        identical(attempt, _reviewAttempt) &&
        ModalRoute.of(context)?.isCurrent == true;
    setState(() => _reviewing = true);
    final review = await attempt.review(
        askConsent: _confirmReview,
        stillCurrent: () {
          if (!current()) return false;
          final path = _recordedFilePath;
          final bytes = path == null ? null : _fixtureBytes(path);
          return bytes != null && attempt.matches(bytes);
        });
    if (!_current || !identical(attempt, _reviewAttempt)) return;
    final visible = current();
    setState(() {
      _reviewing = false;
      if (review.status != PilotStatus.declined) {
        _reviewAttempt = null;
        if (visible) _review = review;
      }
    });
  }

  Widget _reviewPanel(ShadowingReview review) {
    if (review.status != PilotStatus.reviewed) {
      return Text(review.status == PilotStatus.quota
          ? 'Đã hết lượt thử. Không có đánh giá.'
          : 'Chưa đủ căn cứ để nhận xét. Không có điểm.');
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Nhận xét mô phỏng · Chưa kiểm định · Không phải điểm IELTS'),
      for (final item in review.observations)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(
              '${item.criterion.label} · ${item.startMs}–${item.endMs} ms\n'
              '“${item.excerpt}” · ${item.observation}'),
        ),
    ]);
  }

  String? _clipError;
  bool get _current => mounted && _privateMedia.lease.isCurrent;
  bool get _busy =>
      _startingRecording || _isRecording || _checking || _reviewing;
  String? get _recordedFilePath {
    final path = _clips[_currentSentence.id];
    return path != null && _hasFile(path) ? path : null;
  }

  int get _validRecordingCount =>
      _clips.values.where(_hasFile).length;

  void _sessionChanged() {
    if (!mounted || _privateMedia.lease.isCurrent) return;
    _clips.clear();
    _selfReviews.clear();
    _clearReview();
    _recordTimer?.cancel();
    _recordTimeoutTimer?.cancel();
    if (_isRecording) unawaited(_audioRecorder.cancel());
    unawaited(_audioPlayer.stop());
    unawaited(_stopNativeAudio());
    setState(() => _isRecording = false);
  }

  bool _showTranslation = true;

  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_sessionChanged);
    _ttsReady = _bundledModel ? Future.value(false) : _initTts();
    _initAudioPlayer();

    // Auto-play sentence on screen open
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_current && !_bundledModel && widget.exercise.sentences.isNotEmpty) {
        _playNativeAudio();
      }
    });
  }

  Future<bool> _initTts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('studydeck_listening_accent');
      if (_current && (saved == 'en-GB' || saved == 'en-US')) {
        setState(() => _selectedAccent = saved!);
      }
      await _flutterTts.awaitSpeakCompletion(true)
          .timeout(const Duration(seconds: 5));
      await _flutterTts.setVolume(1.0).timeout(const Duration(seconds: 5));
      await _flutterTts.setPitch(1.0).timeout(const Duration(seconds: 5));
      return true;
    } catch (_) {
      return false;
    }
  }

  void _initAudioPlayer() {
    _audioPlayer.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
      if (state == PlayerState.completed || state == PlayerState.stopped) {
        setState(() => _isPlayingUser = false);
      } else if (state == PlayerState.playing) {
        setState(() => _isPlayingUser = true);
      }
    });
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_sessionChanged);
    _ttsRequest++;
    _recordTimer?.cancel();
    _recordTimeoutTimer?.cancel();
    try {
      if (!_bundledModel) _flutterTts.stop();
      unawaited(_disposeReference());
      _audioPlayer.stop();
      _audioPlayer.dispose();
      _audioRecorder.dispose();
    } catch (_) {}
    super.dispose();
  }

  ShadowingSentence get _currentSentence =>
      widget.exercise.sentences[_currentIndex];

  Future<void> _playNativeAudio() async {
    if (!_current || _busy || widget.exercise.sentences.isEmpty) return;
    if (_bundledModel) {
      await _playBundledModel();
      return;
    }
    final token = ++_ttsRequest;
    final sentence = _currentSentence;
    bool current() => _current && !_busy && token == _ttsRequest &&
        sentence.id == _currentSentence.id;
    try {
      await _audioPlayer.stop();
      await _flutterTts.stop().timeout(const Duration(seconds: 3));
      if (!current()) return;
      final ready = await _ttsReady;
      if (!current()) return;
      if (!ready) throw StateError('TTS unavailable');
      final accent = _selectedAccent;
      final rate = _speechRate;
      final available = await _flutterTts.isLanguageAvailable(accent)
          .timeout(const Duration(seconds: 5));
      if (!current()) return;
      if (available != true && available != 1) {
        setState(() => _ttsError =
            'Thiết bị chưa có giọng đã chọn. Hãy chọn giọng khác trong Cài đặt.');
        return;
      }
      await _flutterTts.setLanguage(accent).timeout(const Duration(seconds: 5));
      await _flutterTts.setSpeechRate(rate).timeout(const Duration(seconds: 5));
      if (!current()) return;
      setState(() {
        _isPlayingNative = true;
        _isPlayingUser = false;
        _ttsError = null;
      });
      // Device TTS is the actual source, never claim native-speaker audio.
      final wordCount = sentence.englishText.split(' ').length;
      final maxSeconds = (wordCount * 1.2).clamp(8.0, 30.0).toInt();
      final result = await _flutterTts.speak(sentence.englishText)
          .timeout(Duration(seconds: maxSeconds));
      if (!current()) return;
      if (result != 1 && !(kIsWeb && result == null)) {
        setState(() => _ttsError = 'Chưa phát được câu mẫu. Hãy thử lại.');
      }
    } on TimeoutException {
      if (current()) {
        try {
          await _flutterTts.stop().timeout(const Duration(seconds: 3));
        } catch (_) {}
        if (current()) {
          setState(() => _ttsError = 'Bộ đọc không phản hồi. Hãy thử lại.');
        }
      }
    } catch (_) {
      if (current()) {
        setState(() => _ttsError = 'Chưa phát được câu mẫu. Hãy thử lại.');
      }
    } finally {
      if (current()) setState(() => _isPlayingNative = false);
    }
  }

  Future<void> _disposeReference() async {
    final player = _referencePlayer;
    final events = _referenceEvents;
    final completion = _referenceCompleted;
    _referencePlayer = null;
    _referenceEvents = null;
    _referenceCompleted = null;
    if (completion != null && !completion.isCompleted) completion.complete();
    try { await events?.cancel(); } catch (_) {}
    if (player != null) {
      try { await player.stop().timeout(const Duration(seconds: 3)); } catch (_) {}
      try { await player.dispose().timeout(const Duration(seconds: 3)); } catch (_) {}
    }
  }

  Future<void> _playBundledModel() async {
    final token = ++_ttsRequest;
    final sentence = _currentSentence;
    bool current() => _current && !_busy && !_summaryOpen &&
        token == _ttsRequest && sentence.id == _currentSentence.id;
    if (!current()) return;
    setState(() {
      _isPlayingNative = true;
      _isPlayingUser = false;
      _ttsError = null;
    });
    try {
      await _disposeReference();
      await _audioPlayer.stop();
      if (!current()) return;
      final asset = StudyDeckShadowingAudioData.assetFor(widget.exercise, sentence);
      if (asset == null) throw StateError('Unknown reference');
      await verifyShadowingReferenceAsset(sentence.id, asset)
          .timeout(const Duration(seconds: 8));
      if (!current()) return;
      final player = widget.referenceAudioFactory?.call() ??
          ShadowingBundledReferenceAudio();
      final completion = Completer<void>();
      _referencePlayer = player;
      _referenceCompleted = completion;
      var resumed = false;
      var ended = false;
      var failed = false;
      _referenceEvents = player.completed.listen((_) {
        if (current() && resumed && !completion.isCompleted &&
            identical(player, _referencePlayer)) {
          ended = true;
          completion.complete();
        }
      }, onError: (Object _) {
        if (current() && !completion.isCompleted &&
            identical(player, _referencePlayer)) {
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
      // A resume return, stop, timeout or stale event is not playback evidence.
      if (current() && failed) throw StateError('Reference playback failed');
      if (current() && ended) _sampleHeardIds.add(sentence.id);
    } on TimeoutException {
      if (current()) {
        setState(() => _ttsError =
            'Bản đọc có sẵn không phản hồi. Hãy thử lại.');
      }
    } catch (_) {
      if (current()) {
        setState(() => _ttsError =
            'Không phát được bản đọc US có sẵn. Hãy thử lại.');
      }
    } finally {
      if (current()) {
        await _disposeReference();
        if (current()) setState(() => _isPlayingNative = false);
      }
    }
  }

  Future<void> _stopNativeAudio() async {
    final token = ++_ttsRequest;
    await _disposeReference();
    if (!_bundledModel) {
      try {
        await _flutterTts.stop().timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
    if (mounted && token == _ttsRequest) {
      setState(() => _isPlayingNative = false);
    }
  }

  Future<void> _playRecordedAudio() async {
    final path = _recordedFilePath;
    if (!_current || _busy || path == null) return;
    final id = _currentSentence.id;
    try {
      await _stopNativeAudio();
      if (!_current || _busy || id != _currentSentence.id) return;
      if (_isPlayingUser) {
        await _audioPlayer.stop();
      } else {
        await _audioPlayer.play(DeviceFileSource(path));
        if (!_current || _busy || id != _currentSentence.id) {
          await _audioPlayer.stop();
        } else {
          setState(() => _isPlayingUser = true);
        }
      }
    } catch (_) {
      if (!_current || id != _currentSentence.id) return;
      setState(() {
        _isPlayingUser = false;
        _clearReview();
        _clips.remove(id);
        _selfReviews.remove(id);
        _clipError = 'Không phát được bản ghi. Hãy ghi lại.';
      });
    }
  }

  void _showPermissionDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Wrap(
          runSpacing: AppSpace.s8,
          children: [
            const Icon(Icons.mic_off_rounded,
                color: Color(0xFFEF4444), size: AppDimensions.iconMedium),
            const SizedBox(width: AppSpace.s8),
            Text(
              'Cần Quyền Microphone',
              style: Theme.of(context).textTheme.titleMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurface,
                  ),
            ),
          ],
        ),
        content: Text(
          'StudyDeck AI cần quyền Microphone để ghi âm và nghe lại câu nói của bạn. Vui lòng cấp quyền trong phần Cài đặt thiết bị để tiếp tục bài học.',
          style: Theme.of(context).textTheme.bodyMedium!.copyWith(
              color: AppColors.of(context).onSurfaceVariant, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Để sau',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium!
                    .copyWith(color: AppColors.of(context).onSurfaceVariant)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              _startRecording();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.of(context).primary,
              foregroundColor: AppColors.of(context).onPrimary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.button),
              ),
            ),
            child: const Text('Thử lại'),
          ),
        ],
      ),
    );
  }

  Future<void> _startRecording() async {
    if (kIsWeb || !_current || _busy) return;
    setState(() {
      _clearReview();
      _startingRecording = true;
      _startFailed = false;
      _clipError = null;
    });
    try {
      await _stopNativeAudio();
      await _audioPlayer.stop();

      if (!_current) return;
      setState(() {
        _isPlayingNative = false;
        _isPlayingUser = false;
      });
      final hasPermission = await _audioRecorder.hasPermission();
      if (!_current) return;
      if (!hasPermission) {
        _showPermissionDialog();
        return;
      }

      final tempDir = await _privateMedia.directory();
      if (!_current) return;
      final path =
          '${tempDir.path}/shadowing_${DateTime.now().microsecondsSinceEpoch}_${++_attempt}.m4a';

      await _audioRecorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: path,
      );
      if (!_current) {
        await _audioRecorder.stop();
        return;
      }

      setState(() {
        _pendingPath = path;
        _isRecording = true;
        _recordSeconds = 0;
      });

      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) return;
        setState(() => _recordSeconds++);
      });

      // Kịch bản 7: Tự động ngắt khi chạm mốc 30 giây (Timeout safety)
      _recordTimeoutTimer?.cancel();
      _recordTimeoutTimer = Timer(const Duration(seconds: 30), () {
        if (mounted && _isRecording) {
          _stopRecording();
        }
      });
    } catch (_) {
      if (!_current) return;
      setState(() => _startFailed = true);
    } finally {
      if (_current) setState(() => _startingRecording = false);
    }
  }

  bool _hasFile(String path) {
    try {
      return File(path).lengthSync() > 0;
    } on FileSystemException {
      return false;
    }
  }

  Future<void> _stopRecording() async {
    if (!_current || !_isRecording || _checking) return;
    _recordTimer?.cancel();
    _recordTimeoutTimer?.cancel();
    final expected = _pendingPath;
    final id = _currentSentence.id;
    setState(() {
      _pendingPath = null;
      _isRecording = false;
      _checking = true;
    });
    try {
      final path = await _audioRecorder.stop();
      if (!_current) return;
      if (path == null || path != expected || !_hasFile(path)) {
        _clipError = 'Chưa có bản ghi mới. Hãy thử lại.';
        return;
      }
      // Wall time is not audio evidence. Ask the platform decoder.
      await _audioPlayer.setSource(DeviceFileSource(path));
      if (!_current) return;
      final duration = await _audioPlayer.getDuration();
      if (!_current) return;
      if (duration == null ||
          duration.inMilliseconds < 1500 ||
          !_hasFile(path)) {
        _clipError = 'Cần bản ghi phát được dài ít nhất 1,5 giây.';
        return;
      }
      _clips[id] = path;
      _selfReviews.remove(id);
      _reviewAttempt = _prepareReview(path, duration);
    } catch (_) {
      if (_current) _clipError = 'Không đọc được bản ghi mới. Hãy thử lại.';
    } finally {
      if (_current) setState(() => _checking = false);
    }
  }

  void _openSentence(int index, {bool playModel = true}) {
    if (!_current || _busy || index < 0 || index >= widget.exercise.sentences.length) return;
    if (!playModel || _bundledModel) {
      unawaited(_stopNativeAudio());
      unawaited(_audioPlayer.stop());
    }
    setState(() {
      _clearReview();
      _currentIndex = index;
      _startFailed = false;
      _clipError = null;
      _ttsError = null;
      _recordSeconds = 0;
      _isPlayingUser = false;
      if (_bundledModel) _isPlayingNative = false;
    });
    if (playModel && !_bundledModel) unawaited(_playNativeAudio());
  }

  void _nextSentence(int displayedIndex) {
    if (!_current || _busy || _currentIndex != displayedIndex) return;
    if (displayedIndex < widget.exercise.sentences.length - 1) {
      _openSentence(displayedIndex + 1);
    } else {
      _showCompletionDialog();
    }
  }

  void _showCompletionDialog() {
    if (!_current || _summaryOpen) return;
    _summaryOpen = true;
    unawaited(_stopNativeAudio());
    unawaited(_audioPlayer.stop());
    _clips.removeWhere((_, path) => !_hasFile(path));
    _selfReviews.removeWhere((id, review) =>
        _clips[id] != review.recordingPath);
    final total = widget.exercise.sentences.map((s) => s.id).toSet().length;
    var saving = false;
    String? saveError;
    unawaited(showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (_, updateDialog) => ListenableBuilder(
          listenable: UserScope.instance,
          builder: (_, child) {
            if (!_current) {
              return AlertDialog(
                title: const Text('Phiên luyện đã kết thúc'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Đóng'),
                  ),
                ],
              );
            }
            final count = _validRecordingCount;
            final selfReviewed = _selfReviews.entries.where((entry) =>
                entry.value.score != null &&
                _clips[entry.key] == entry.value.recordingPath &&
                _hasFile(entry.value.recordingPath)).length;
            final colors = AppColors.of(ctx);

            Future<void> finish({bool sessionOnly = false}) async {
              if (!_current || saving) return;
              final ids = {
                for (final entry in _clips.entries)
                  if (_hasFile(entry.value)) entry.key,
              };
              var stored = 0;
              if (!sessionOnly && _privateMedia.lease.owner != null &&
                  ids.isNotEmpty) {
                updateDialog(() {
                  saving = true;
                  saveError = null;
                });
                try {
                  stored = await _completionStore.recordExercise(
                    exercise: widget.exercise,
                    recordedSentenceIds: ids,
                    confirmedAt: DateTime.now().toUtc(),
                  );
                  if (!ctx.mounted || !_current) return;
                  if (stored != ids.length) {
                    throw StateError('Untracked Shadowing source');
                  }
                } catch (_) {
                  if (!ctx.mounted || !_current) return;
                  updateDialog(() {
                    saving = false;
                    saveError = 'Chưa lưu được tiến độ trên thiết bị. Thử lại hoặc hoàn tất chỉ trong phiên.';
                  });
                  return;
                }
                updateDialog(() => saving = false);
              }
              if (!mounted || !ctx.mounted || !_current) return;
              if (stored > 0) {
                ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Tiến độ Shadowing trên thiết bị: $stored câu đã xác nhận.')));
              }
              Navigator.pop(ctx);
              if (mounted) Navigator.pop(context);
            }

            return PopScope(
              canPop: !saving,
              child: AlertDialog(
                scrollable: true,
                title: const Text('Tổng kết Shadowing'),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('$count/$total câu có bản ghi trong phiên này.',
                        style: Theme.of(ctx).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    Text(
                      kIsWeb
                          ? 'Web chưa hỗ trợ ghi âm. Không có bản ghi để nghe lại.'
                          : count == 0
                              ? 'Chưa có bản ghi hợp lệ.'
                              : 'Mỗi câu chỉ tính một lần.',
                    ),
                    const SizedBox(height: 6),
                    const Text('Không chấm điểm phát âm hay IELTS.'),
                    if (selfReviewed > 0) ...[
                      const SizedBox(height: 8),
                      Text('Đã tự đối chiếu $selfReviewed/$count bản ghi.'),
                    ],
                    if (count > 0) ...[
                      const SizedBox(height: 16),
                      Text('Xem lại bản ghi',
                          style: Theme.of(ctx).textTheme.titleSmall),
                      for (var i = 0; i < widget.exercise.sentences.length; i++)
                        if (_clips.containsKey(widget.exercise.sentences[i].id) &&
                            _hasFile(_clips[widget.exercise.sentences[i].id]!))
                          OutlinedButton.icon(
                            key: ValueKey('shadowing-review-$i'),
                            onPressed: saving ? null : () {
                              if (!_current) return;
                              Navigator.pop(ctx);
                              _openSentence(i, playModel: false);
                            },
                            icon: const Icon(Icons.volume_up_outlined),
                            label: Text(_reviewLabel(i)),
                            style: OutlinedButton.styleFrom(
                                foregroundColor: colors.onSurface),
                          ),
                    ],
                    const SizedBox(height: 10),
                    Text(
                      'Bản ghi chỉ dùng trong phiên này, không đồng bộ tài khoản.',
                      style: Theme.of(ctx).textTheme.bodySmall
                          ?.copyWith(color: colors.onSurfaceVariant),
                    ),
                    if (count > 0 && _privateMedia.lease.owner != null) ...[
                      const SizedBox(height: 6),
                      const Text('Khi hoàn tất, chỉ trạng thái xác nhận từng câu được lưu trên thiết bị.'),
                    ],
                    if (saveError != null) ...[
                      const SizedBox(height: 8),
                      Text(saveError!, style: Theme.of(ctx).textTheme.bodySmall
                          ?.copyWith(color: colors.error)),
                    ],
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: saving ? null : () {
                      Navigator.pop(ctx);
                      _clips.clear();
                      _selfReviews.clear();
                      _openSentence(0);
                    },
                    child: const Text('Luyện lại từ đầu'),
                  ),
                  if (saveError != null)
                    TextButton(
                      onPressed: saving ? null : () => unawaited(finish(sessionOnly: true)),
                      child: const Text('Hoàn tất chỉ trong phiên'),
                    ),
                  ElevatedButton(
                    onPressed: saving ? null : () => unawaited(finish()),
                    child: Text(saving ? 'Đang lưu tiến độ…' : 'Hoàn tất'),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ).whenComplete(() {
      _summaryOpen = false;
    }));
  }

  String _reviewLabel(int index) {
    final sentence = widget.exercise.sentences[index];
    final review = _selfReviews[sentence.id];
    final score = review?.score;
    final self = score == null || review!.recordingPath != _clips[sentence.id]
        ? ''
        : ' · Tự đối chiếu $score/${ShadowingSelfReview.criteria.length}';
    return 'Câu ${index + 1} · Có bản ghi$self';
  }

  Widget _selfReviewCard(String path) {
    final id = _currentSentence.id;
    final review = _selfReviews.putIfAbsent(id, () => ShadowingSelfReview(path));
    final score = review.score;
    bool current() => _current && !_busy &&
        _currentSentence.id == id && _recordedFilePath == path &&
        identical(_selfReviews[id], review) &&
        review.recordingPath == path;
    final colors = AppColors.of(context);
    final type = Theme.of(context).textTheme;
    return Container(
      decoration: LearnHub.surface(context),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.card),
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          key: ObjectKey(review),
          title: const Text('Tự đối chiếu bản ghi'),
          subtitle: Text(score == null
              ? '${review.answered}/${ShadowingSelfReview.criteria.length} mục đã chọn'
              : 'Tự đối chiếu: $score/${ShadowingSelfReview.criteria.length} mục đạt'),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Nghe lại câu mẫu và bản ghi của bạn, sau đó tự chọn.'),
            const SizedBox(height: AppSpace.s8),
            for (var i = 0; i < ShadowingSelfReview.criteria.length; i++) ...[
              Text(ShadowingSelfReview.criteria[i], style: type.bodyMedium),
              Wrap(
                spacing: AppSpace.s8,
                children: [
                  for (final achieved in [true, false])
                    ChoiceChip(
                      key: ValueKey('shadowing-self-$i-$achieved'),
                      label: Text(achieved ? 'Đạt' : 'Cần luyện'),
                      selected: review.choice(i) == achieved,
                      selectedColor: colors.primary,
                      labelStyle: type.bodyMedium?.copyWith(
                        color: review.choice(i) == achieved
                            ? colors.onPrimary
                            : colors.onSurface,
                      ),
                      onSelected: (_) {
                        if (current()) {
                          setState(() => review.select(i, achieved));
                        }
                      },
                    ),
                ],
              ),
              const SizedBox(height: AppSpace.s8),
            ],
            const Text('Tự đánh giá của người học. Ứng dụng không phân tích âm thanh hay tính điểm IELTS.'),
          ],
        ),
      ),
    );
  }

  Future<void> _showVoiceSettings() async {
    if (_busy || !_current) return;
    await _stopNativeAudio();
    await _ttsReady;
    if (!mounted) {
      return;
    }
    if (!_current || _busy || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (_, updateSheet) {
          final colors = AppColors.of(sheetContext);
          final type = Theme.of(sheetContext).textTheme;
          Widget choice(String label, bool selected, VoidCallback choose) =>
              ChoiceChip(
                label: Text(label),
                selected: selected,
                selectedColor: colors.primary,
                labelStyle: type.bodyMedium?.copyWith(
                  color: selected ? colors.onPrimary : colors.onSurface,
                ),
                onSelected: (_) => choose(),
              );
          return FractionallySizedBox(
            heightFactor: 0.62,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      Expanded(child: Text('Cài đặt giọng đọc',
                          style: type.titleLarge)),
                      IconButton(
                        tooltip: 'Đóng',
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Giọng máy đọc trên thiết bị',
                                style: type.titleMedium),
                            const SizedBox(height: 8),
                            Wrap(spacing: 8, runSpacing: 6, children: [
                              for (final (code, label) in [
                                ('en-GB', 'Anh (UK)'),
                                ('en-US', 'Mỹ (US)'),
                              ])
                                choice(label, _selectedAccent == code, () {
                                  if (!_current || _busy) return;
                                  setState(() {
                                    _selectedAccent = code;
                                    _ttsError = null;
                                  });
                                  updateSheet(() {});
                                  unawaited(_rememberAccent(code));
                                }),
                            ]),
                            const SizedBox(height: 18),
                            Text('Tốc độ', style: type.titleMedium),
                            const SizedBox(height: 8),
                            Wrap(spacing: 8, children: [
                              for (final (rate, label) in [
                                (0.35, '0.75x'),
                                (0.44, '1.0x'),
                              ])
                                choice(label, _speechRate == rate, () {
                                  if (!_current || _busy) return;
                                  setState(() => _speechRate = rate);
                                  updateSheet(() {});
                                }),
                            ]),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _rememberAccent(String code) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_current && _selectedAccent == code) {
        await prefs.setString('studydeck_listening_accent', code);
      }
    } catch (_) {
      // Playback can still use the current-session setting.
    }
  }

  Widget _modelCard(ShadowingSentence sentence) {
    final colors = AppColors.of(context);
    final type = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: LearnHub.surface(context, radius: AppRadius.card),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(
              child: Text(
                _bundledModel ? 'Bản đọc máy US có sẵn · 1.0x' :
                    'Máy đọc · ${_selectedAccent == 'en-GB' ? 'UK' : 'US'} · '
                    '${_speechRate == 0.44 ? '1.0x' : '0.75x'}',
                style: type.labelMedium?.copyWith(color: colors.onSurfaceVariant),
              ),
            ),
            if (!_bundledModel) IconButton(
              tooltip: 'Cài đặt giọng đọc',
              onPressed: _busy ? null : _showVoiceSettings,
              icon: const Icon(Icons.settings_outlined),
            ),
          ]),
          const SizedBox(height: 4),
          Text(sentence.englishText,
              style: type.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
          if (sentence.phonetic.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(sentence.phonetic,
              style: AppTheme.ipaStyle(
                context: context,
                fontSize: 13,
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.normal,
              )),
          ],
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () =>
                  setState(() => _showTranslation = !_showTranslation),
              icon: const Icon(Icons.translate_rounded, size: 18),
              label: Text(_showTranslation ? 'Ẩn nghĩa' : 'Hiện nghĩa'),
            ),
          ),
          if (_showTranslation)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(8)),
              child: Text(sentence.vietnameseTranslation,
                  style: type.bodyMedium?.copyWith(color: colors.onSurface)),
            ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _busy ? null :
                (_isPlayingNative ? _stopNativeAudio : _playNativeAudio),
            icon: Icon(_isPlayingNative ? Icons.stop_rounded :
                Icons.volume_up_rounded),
            label: Text(_isPlayingNative ? 'Dừng phát' :
                (_bundledModel && !_sampleHeardIds.contains(sentence.id)
                    ? 'Nghe câu mẫu' : 'Nghe lại câu mẫu')),
            style: OutlinedButton.styleFrom(
                foregroundColor: colors.onSurface,
                minimumSize: const Size(0, 44),
                side: BorderSide(color: colors.outline)),
          ),
          if (_bundledModel && _sampleHeardIds.contains(sentence.id))
            Text('Đã nghe trọn câu mẫu', style: type.bodySmall?.copyWith(
                color: colors.onSurfaceVariant)),
          if (_ttsError != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_ttsError!, style: type.bodySmall?.copyWith(
                  color: colors.error)),
            ),
        ],
      ),
    );
  }

  Widget _recordingCard() {
    final colors = AppColors.of(context);
    final type = Theme.of(context).textTheme;
    final clip = _recordedFilePath;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: LearnHub.surface(context, radius: AppRadius.card),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Ghi âm câu của bạn', style: type.titleMedium),
          const SizedBox(height: 9),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Text(
            _isRecording
                ? 'Đang lắng nghe... Hãy nhại lại theo câu mẫu!'
                : _startingRecording
                    ? 'Đang mở micro…'
                    : _startFailed
                        ? 'Không thể bắt đầu ghi âm. Hãy thử lại.'
                        : _clipError ??
                            (_checking
                                ? 'Đang kiểm tra bản ghi…'
                                : clip == null
                                    ? 'Nhấn micro để ghi âm.'
                                    : 'Đã có bản ghi hợp lệ.'),
            textAlign: TextAlign.center,
            style: type.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: _isRecording || _startFailed || _clipError != null
                  ? colors.error
                  : colors.onSurfaceVariant,
            ),
          ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Semantics(
              button: true,
              enabled: !_busy || _isRecording,
              label: _isRecording ? 'Dừng ghi âm' : 'Ghi âm',
              child: GestureDetector(
                onTap: _isRecording ? _stopRecording :
                    (_busy ? null : _startRecording),
                child: Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _isRecording ? colors.errorContainer :
                        (_busy ? colors.surfaceContainerHighest : LearnHub.green),
                  ),
                  child: Icon(
                    _isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                    color: _isRecording ? colors.onErrorContainer :
                        (_busy ? colors.onSurfaceVariant : LearnHub.ink),
                    size: 32,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (_isRecording)
            Text('00:${_recordSeconds.toString().padLeft(2, '0')}',
                textAlign: TextAlign.center,
                style: type.titleMedium?.copyWith(color: colors.error))
          else
            Text(_busy ? 'Vui lòng đợi' : (clip == null ? 'Ghi âm' : 'Ghi lại'),
                textAlign: TextAlign.center, style: type.labelLarge),
          if (clip != null && !_busy) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _playRecordedAudio,
              icon: Icon(_isPlayingUser ? Icons.stop_rounded : Icons.play_arrow),
              label: Text(_isPlayingUser ? 'Dừng nghe' : 'Nghe lại bản ghi'),
              style: OutlinedButton.styleFrom(
                  foregroundColor: colors.onSurface,
                  minimumSize: const Size(0, 44)),
            ),
          ],
          const SizedBox(height: 8),
          Text('Luyện nói theo mẫu · Không chấm điểm IELTS',
              textAlign: TextAlign.center,
              style: type.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
        ],
      ),
    );
  }

  Widget _footer(int total) {
    final displayedIndex = _currentIndex;
    final colors = AppColors.of(context);
    final next = ElevatedButton(
      onPressed: _busy ? null : () => _nextSentence(displayedIndex),
      style: ElevatedButton.styleFrom(
        backgroundColor: LearnHub.green,
        foregroundColor: LearnHub.ink,
        disabledBackgroundColor: colors.surfaceContainerHighest,
        disabledForegroundColor: colors.onSurfaceVariant,
        minimumSize: const Size(0, 48),
      ),
      child: Text(displayedIndex < total - 1
          ? 'Câu tiếp theo'
          : 'Hoàn tất bài luyện', textAlign: TextAlign.center),
    );
    final retry = OutlinedButton(
      onPressed: _busy ? null : () => _openSentence(_currentIndex),
      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
      child: const Text('Luyện lại câu này', textAlign: TextAlign.center),
    );
    return SafeArea(
      top: false,
      child: Align(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppSpace.pageWidth),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            child: LayoutBuilder(builder: (_, constraints) {
              if (constraints.maxWidth < 310 ||
                  MediaQuery.textScalerOf(context).scale(14) > 19) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [retry, const SizedBox(height: 6), next],
                );
              }
              return Row(children: [
                Expanded(child: retry),
                const SizedBox(width: 10),
                Expanded(child: next),
              ]);
            }),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_current) {
      return Scaffold(
        appBar: AppBar(leading: const AppBackButton()),
        body: const Center(child: Text('Phiên luyện đã kết thúc')),
      );
    }
    if (widget.exercise.sentences.isEmpty) {
      return Scaffold(
        appBar: AppBar(leading: const AppBackButton(), title: const Text('Shadowing')),
        body: const Center(child: Text('Chưa có câu luyện.')),
      );
    }
    final displayedIndex = _currentIndex;
    final sentence = _currentSentence;
    final total = widget.exercise.sentences.length;
    final distinct = widget.exercise.sentences.map((s) => s.id).toSet().length;
    final count = _validRecordingCount;
    final colors = AppColors.of(context);
    final type = Theme.of(context).textTheme;
    final progress = count / distinct;
    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(widget.exercise.title, maxLines: 2),
      ),
      bottomNavigationBar: _footer(total),
      body: ResponsiveContent(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                Text('Câu ${_currentIndex + 1}/$total', style: type.titleSmall),
                if (!kIsWeb)
                  Text('Bản ghi hợp lệ: $count/$distinct',
                      style: type.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
              ],
            ),
            if (!kIsWeb) ...[
              const SizedBox(height: 9),
              LinearProgressIndicator(
                key: const ValueKey('shadowing-recording-progress'),
                value: progress,
                minHeight: 6,
                backgroundColor: colors.surfaceContainerHighest,
                color: colors.brightness == Brightness.dark
                    ? LearnHub.mint
                    : colors.primary,
                semanticsLabel: '$count trên $distinct câu có bản ghi hợp lệ',
              ),
            ],
            const SizedBox(height: 14),
            _modelCard(sentence),
            const SizedBox(height: 14),
            if (kIsWeb)
              const Text('Web chưa hỗ trợ ghi âm Shadowing. '
                  'Hãy nghe và đọc theo câu mẫu.')
            else
              _recordingCard(),
            if (!kIsWeb && !_busy && _recordedFilePath != null) ...[
              const SizedBox(height: 14),
              _selfReviewCard(_recordedFilePath!),
            ],
            if (_reviewing) const Text('Đang chờ phản hồi thử…'),
            if (_reviewAttempt != null && !_busy && !_isPlayingUser)
              TextButton(
                onPressed: _requestReview,
                child: const Text('Thử nhận xét cục bộ'),
              ),
            if (_review != null) _reviewPanel(_review!),
            if (_currentIndex > 0)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _busy ? null : () {
                    if (_currentIndex == displayedIndex) {
                      _openSentence(displayedIndex - 1);
                    }
                  },
                  icon: const Icon(Icons.chevron_left),
                  label: const Text('Câu trước'),
                ),
              ),
            const SizedBox(height: 8),
          ],
          ),
        ),
      ),
    );
  }
}
