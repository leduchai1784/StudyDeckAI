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
import '../models/speaking_shadowing_model.dart';
import '../services/shadowing_audio_pilot.dart';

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

  const SpeakingShadowingScreen({
    super.key,
    required this.exercise,
  });

  @override
  State<SpeakingShadowingScreen> createState() =>
      _SpeakingShadowingScreenState();
}

class _SpeakingShadowingScreenState extends State<SpeakingShadowingScreen> {
  final FlutterTts _flutterTts = FlutterTts();
  final ScopedTemporaryFiles _privateMedia = ScopedTemporaryFiles();
  final AudioRecorder _audioRecorder = AudioRecorder();
  final AudioPlayer _audioPlayer = AudioPlayer();

  int _currentIndex = 0;
  bool _isPlayingNative = false;
  bool _isPlayingUser = false;
  bool _isRecording = false;
  bool _startingRecording = false;
  bool _startFailed = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;
  Timer? _recordTimeoutTimer;
  Timer? _safetyTimer;
  double _speechRate = 0.44; // 1.0x normal, 0.35 is 0.75x slow
  String _selectedAccent = 'en-US';

  // Only files prepared by the local decoder for this session qualify.
  final _clips = <String, String>{};
  String? _pendingPath;
  int _attempt = 0;
  bool _checking = false;
  ShadowingAttempt? _reviewAttempt;
  ShadowingReview? _review;
  bool _reviewing = false;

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
  String? get _recordedFilePath => _clips[_currentSentence.id];

  void _sessionChanged() {
    if (!mounted || _privateMedia.lease.isCurrent) return;
    _clips.clear();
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
    _initTts();
    _initAudioPlayer();

    // Auto-play sentence on screen open
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_current) {
        _playNativeAudio();
      }
    });
  }

  Future<void> _initTts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('studydeck_listening_accent');
      if (saved != null && (saved == 'en-GB' || saved == 'en-US')) {
        _selectedAccent = saved;
      }

      await _flutterTts.awaitSpeakCompletion(true);
      await _flutterTts.setVolume(1.0);
      await _flutterTts.setPitch(1.0);
      await _flutterTts.setSpeechRate(_speechRate);

      // Verify language availability, fallback to en-US if en-GB is not installed on device
      final isAvail = await _flutterTts.isLanguageAvailable(_selectedAccent);
      if (isAvail != true && _selectedAccent == 'en-GB') {
        _selectedAccent = 'en-US';
      }
      await _flutterTts.setLanguage(_selectedAccent);

      _flutterTts.setStartHandler(() {
        if (mounted) setState(() => _isPlayingNative = true);
      });
      _flutterTts.setCompletionHandler(() {
        _safetyTimer?.cancel();
        if (mounted) setState(() => _isPlayingNative = false);
      });
      _flutterTts.setCancelHandler(() {
        _safetyTimer?.cancel();
        if (mounted) setState(() => _isPlayingNative = false);
      });
      _flutterTts.setErrorHandler((dynamic msg) {
        _safetyTimer?.cancel();
        if (mounted) setState(() => _isPlayingNative = false);
      });
    } catch (_) {}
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
    _safetyTimer?.cancel();
    _recordTimer?.cancel();
    _recordTimeoutTimer?.cancel();
    try {
      _flutterTts.stop();
      _audioPlayer.stop();
      _audioPlayer.dispose();
      _audioRecorder.dispose();
    } catch (_) {}
    super.dispose();
  }

  ShadowingSentence get _currentSentence =>
      widget.exercise.sentences[_currentIndex];

  Future<void> _playNativeAudio() async {
    if (!_current || _busy) return;
    try {
      await _audioPlayer.stop();
      await _flutterTts.stop();
      _safetyTimer?.cancel();

      if (!_current || _busy) return;
      setState(() {
        _isPlayingNative = true;
        _isPlayingUser = false;
      });

      // Safety timeout: reset status if TTS completion callback does not trigger
      final wordCount = _currentSentence.englishText.split(' ').length;
      final maxSec = (wordCount * 0.8).clamp(4.0, 15.0).toInt();
      _safetyTimer = Timer(Duration(seconds: maxSec), () {
        if (mounted && _isPlayingNative) {
          setState(() => _isPlayingNative = false);
        }
      });

      await _flutterTts.setLanguage(_selectedAccent);
      await _flutterTts.setSpeechRate(_speechRate);
      final result = await _flutterTts.speak(_currentSentence.englishText);

      // If speak returned 0 (error on Android), fallback to en-US immediately
      if (result == 0 && _selectedAccent != 'en-US') {
        _selectedAccent = 'en-US';
        await _flutterTts.setLanguage('en-US');
        await _flutterTts.speak(_currentSentence.englishText);
      }
    } catch (_) {
      _safetyTimer?.cancel();
      if (mounted) setState(() => _isPlayingNative = false);
    }
  }

  Future<void> _stopNativeAudio() async {
    _safetyTimer?.cancel();
    try {
      await _flutterTts.stop();
    } catch (_) {}
    if (mounted) {
      setState(() => _isPlayingNative = false);
    }
  }

  Future<void> _playRecordedAudio() async {
    final path = _recordedFilePath;
    if (!_current || _busy || path == null) return;
    final id = _currentSentence.id;
    try {
      await _flutterTts.stop();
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
      await _flutterTts.stop();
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
      _reviewAttempt = _prepareReview(path, duration);
    } catch (_) {
      if (_current) _clipError = 'Không đọc được bản ghi mới. Hãy thử lại.';
    } finally {
      if (_current) setState(() => _checking = false);
    }
  }

  void _openSentence(int index) {
    if (!_current || _busy) return;
    setState(() {
      _clearReview();
      _currentIndex = index;
      _startFailed = false;
      _clipError = null;
      _recordSeconds = 0;
      _isPlayingUser = false;
    });
    _playNativeAudio();
  }

  void _nextSentence() {
    if (!_current || _busy) return;
    if (_currentIndex < widget.exercise.sentences.length - 1) {
      _openSentence(_currentIndex + 1);
    } else {
      _showCompletionDialog();
    }
  }

  void _showCompletionDialog() {
    unawaited(_stopNativeAudio());
    unawaited(_audioPlayer.stop());
    _clips.removeWhere((_, path) => !_hasFile(path));
    final total = widget.exercise.sentences.map((s) => s.id).toSet().length;
    showDialog<void>(
      context: context,
      builder: (ctx) => ListenableBuilder(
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
          final count = _clips.length;
          return AlertDialog(
            scrollable: true,
            title: const Text('Tổng kết Shadowing'),
            content: Text(
              '$count/$total câu có bản ghi trong phiên này.\n\n'
              '${count == 0 ? "Chưa có bản ghi hợp lệ." : "Mỗi câu chỉ tính một lần."} '
              'Không chấm điểm phát âm hay IELTS.',
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  _clips.clear();
                  _openSentence(0);
                },
                child: const Text('Luyện lại từ đầu'),
              ),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  if (mounted) Navigator.pop(context);
                },
                child: const Text('Hoàn tất'),
              ),
            ],
          );
        },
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
    final sentence = _currentSentence;
    final totalSentences = widget.exercise.sentences.length;

    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0.5,
        leading: const AppBackButton(),
        title: Text(
          widget.exercise.title,
          style: Theme.of(context).textTheme.titleMedium!.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.of(context).onSurface,
              ),
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 14),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.of(context).primaryContainer,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                  color: AppColors.of(context).primary.withValues(alpha: 0.2)),
            ),
            child: Text(
              'Câu ${_currentIndex + 1} / $totalSentences',
              style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).primary,
                  ),
            ),
          ),
        ],
      ),
      body: ResponsiveContent(
          child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Linear Progress Bar
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (_currentIndex + 1) / totalSentences,
                backgroundColor: AppColors.of(context).outlineVariant,
                valueColor: AlwaysStoppedAnimation<Color>(
                    AppColors.of(context).primary),
                minHeight: 5,
              ),
            ),
            const SizedBox(height: 14),

            // 1. Thẻ Câu Mẫu của Người Bản Xứ (Native Speaker Audio Box)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.of(context).surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: AppColors.of(context).outline, width: 1.5),
                boxShadow: const [
                  AppColors.cardShadow,
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Row Header: Loa người bản xứ + Tốc độ nói
                  Wrap(
                    runSpacing: AppSpace.s8,
                    children: [
                      // Accent tag: Tap to toggle between US and UK
                      GestureDetector(
                        onTap: () async {
                          final next =
                              _selectedAccent == 'en-US' ? 'en-GB' : 'en-US';
                          setState(() => _selectedAccent = next);
                          try {
                            await _flutterTts.setLanguage(next);
                            final prefs = await SharedPreferences.getInstance();
                            await prefs.setString(
                                'studydeck_listening_accent', next);
                          } catch (_) {}
                          _playNativeAudio();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.of(context).primaryContainer,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Wrap(
                            runSpacing: AppSpace.s8,
                            children: [
                              Icon(Icons.volume_up_rounded,
                                  size: AppDimensions.iconExtraSmall,
                                  color: AppColors.of(context).primary),
                              const SizedBox(width: AppSpace.s4),
                              Text(
                                _selectedAccent == 'en-GB'
                                    ? 'GIỌNG ANH (UK)'
                                    : 'GIỌNG MỸ (US)',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium!
                                    .copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.of(context).primary,
                                    ),
                              ),
                              const SizedBox(width: 3),
                              Icon(Icons.sync_rounded,
                                  size: AppDimensions.iconExtraSmall,
                                  color: AppColors.of(context).primary),
                            ],
                          ),
                        ),
                      ),

                      // Nút ẩn/hiện dịch
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            _showTranslation = !_showTranslation;
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 3),
                          margin: const EdgeInsets.only(right: 6),
                          decoration: BoxDecoration(
                            color: AppColors.of(context).surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Icon(
                            _showTranslation
                                ? Icons.translate_rounded
                                : Icons.g_translate_rounded,
                            size: AppDimensions.iconExtraSmall,
                            color: AppColors.of(context).onSurfaceVariant,
                          ),
                        ),
                      ),

                      // Nút chọn tốc độ 0.75x hoặc 1.0x
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            _speechRate = (_speechRate == 0.44) ? 0.35 : 0.44;
                          });
                          _playNativeAudio();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.of(context).surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            _speechRate == 0.44
                                ? 'Tốc độ: 1.0x'
                                : 'Tốc độ: 0.75x (Chậm)',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.of(context).onSurfaceVariant,
                                ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.s12),

                  // Câu Tiếng Anh
                  Text(
                    sentence.englishText,
                    style: Theme.of(context).textTheme.titleLarge!.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.of(context).onSurface,
                          height: 1.45,
                        ),
                  ),
                  const SizedBox(height: 6),

                  // Phiên âm quốc tế IPA (sử dụng AppTheme.ipaStyle để tránh lỗi font ô vuông)
                  Text(
                    sentence.phonetic,
                    style: AppTheme.ipaStyle(
                      context: context,
                      fontSize: 13,
                      color: AppColors.of(context).onSurfaceVariant,
                      fontWeight: FontWeight.normal,
                    ),
                  ),

                  // Dịch nghĩa tiếng Việt (toggle)
                  if (_showTranslation) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.of(context).surfaceContainerLow,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.translate_rounded,
                              size: AppDimensions.iconExtraSmall,
                              color: AppColors.of(context).onSurfaceVariant),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              sentence.vietnameseTranslation,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium!
                                  .copyWith(
                                    color: AppColors.of(context).onSurface,
                                    fontStyle: FontStyle.italic,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpace.s12),

                  // Nút Bấm Phát Lại Giọng Bản Xứ (Click để nghe hoặc bấm lại để dừng)
                  OutlinedButton.icon(
                    onPressed:
                        _isPlayingNative ? _stopNativeAudio : _playNativeAudio,
                    icon: Icon(
                      _isPlayingNative
                          ? Icons.stop_rounded
                          : Icons.play_arrow_rounded,
                      size: AppDimensions.iconSmall,
                      color: AppColors.of(context).primary,
                    ),
                    label: Text(
                      _isPlayingNative ? 'Dừng phát' : 'Nghe lại câu mẫu',
                      style: Theme.of(context).textTheme.titleSmall!.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.of(context).primary,
                          ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: AppColors.of(context).outline),
                      backgroundColor: AppColors.of(context).primaryContainer,
                      shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(AppRadius.button)),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.s16),

            if (kIsWeb)
              const Text(
                  'Web chưa hỗ trợ ghi âm Shadowing. Hãy nghe và đọc theo câu mẫu.')
            else
              Container(
                padding:
                    const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                decoration: BoxDecoration(
                  color: AppColors.of(context).surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _isRecording
                        ? const Color(0xFFFCA5A5)
                        : AppColors.of(context).outlineVariant,
                    width: _isRecording ? 1.5 : 1.0,
                  ),
                  boxShadow: const [
                    AppColors.cardShadow,
                  ],
                ),
                child: Column(
                  children: [
                    Text(
                      _isRecording
                          ? 'Đang lắng nghe... Hãy nhại lại theo câu mẫu!'
                          : _startFailed
                              ? 'Không thể bắt đầu ghi âm. Hãy thử lại.'
                              : _clipError ??
                                  (_checking
                                      ? 'Đang kiểm tra bản ghi…'
                                      : 'Nhấn nút Micro để bắt đầu ghi âm Shadowing'),
                      style: Theme.of(context).textTheme.titleSmall!.copyWith(
                            fontWeight: FontWeight.w600,
                            color: _isRecording
                                ? const Color(0xFFDC2626)
                                : AppColors.of(context).onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: AppSpace.s16),

                    // Micro Button
                    GestureDetector(
                      onTap: () {
                        if (_isRecording) {
                          _stopRecording();
                        } else {
                          _startRecording();
                        }
                      },
                      child: Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _isRecording
                              ? const Color(0xFFDC2626)
                              : AppColors.of(context).primary,
                          boxShadow: [
                            BoxShadow(
                              color: (_isRecording
                                      ? const Color(0xFFDC2626)
                                      : AppColors.of(context).primary)
                                  .withValues(alpha: 0.35),
                              blurRadius: _isRecording ? 16 : 8,
                              spreadRadius: _isRecording ? 4 : 1,
                            ),
                          ],
                        ),
                        child: Icon(
                          _isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                          color: _isRecording ? Colors.white : AppColors.of(context).onPrimary,
                          size: 34,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.s12),

                    if (_isRecording)
                      Text(
                        '00:${_recordSeconds.toString().padLeft(2, '0')}',
                        style:
                            Theme.of(context).textTheme.titleMedium!.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFFDC2626),
                                ),
                      )
                    else
                      Text(
                        'Luyện nói theo mẫu · Không chấm điểm IELTS',
                        style: Theme.of(context).textTheme.bodySmall!.copyWith(
                              color: AppColors.of(context).onSurfaceVariant,
                            ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: AppSpace.s16),

            if (_reviewing) const Text('Đang chờ phản hồi thử…'),
            if (_reviewAttempt != null && !_busy && !_isPlayingUser)
              TextButton(
                onPressed: _requestReview,
                child: const Text('Thử nhận xét cục bộ'),
              ),
            if (_review != null) _reviewPanel(_review!),
            if (_recordedFilePath != null && !_busy)
              OutlinedButton.icon(
                onPressed: _playRecordedAudio,
                icon: Icon(
                    _isPlayingUser ? Icons.stop_rounded : Icons.play_arrow),
                label: Text(_isPlayingUser ? 'Dừng nghe' : 'Nghe lại bản ghi'),
              ),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed:
                        _busy ? null : () => _openSentence(_currentIndex),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      side: BorderSide(
                          color: AppColors.of(context).outlineVariant),
                      shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(AppRadius.button)),
                    ),
                    child: Text(
                      'Luyện lại câu này',
                      style: TextStyle(
                        fontSize: Theme.of(context).textTheme.titleSmall?.fontSize,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpace.s12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _busy ? null : _nextSentence,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.of(context).primary,
                      foregroundColor: AppColors.of(context).onPrimary,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(AppRadius.button)),
                    ),
                    child: Text(
                      _currentIndex < totalSentences - 1
                          ? 'Câu tiếp theo'
                          : 'Hoàn tất bài luyện',
                      style: TextStyle(
                        fontSize: Theme.of(context).textTheme.titleSmall?.fontSize,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s32),
          ],
        ),
      )),
    );
  }
}
