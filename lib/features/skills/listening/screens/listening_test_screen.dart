import '../../../../app/routes/study_time_tracking.dart';
import '../../../../core/widgets/custom_loading.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../app/theme.dart';
import '../../../../shared/widgets/learn_hub.dart';
import '../../../../services/listening_service.dart';
import '../models/listening_test_model.dart';
import 'listening_result_screen.dart';

class ListeningTestScreen extends StatefulWidget {
  final ListeningTest test;
  final int? targetPartNumber;
  final bool isRealTest;

  const ListeningTestScreen({
    super.key,
    required this.test,
    this.targetPartNumber,
    this.isRealTest = false,
  });

  @override
  State<ListeningTestScreen> createState() => _ListeningTestScreenState();
}

class _ListeningTestScreenState extends State<ListeningTestScreen> {
  // Until authenticated begin/submit/review exists, this is public reference
  // practice only; do not manufacture a client Band/result from stripped keys.
  bool get _assessmentAvailable => false;
  // Audio Engines: Real Audio Player + TTS Fallback
  final AudioPlayer _audioPlayer = AudioPlayer();
  final FlutterTts _flutterTts = FlutterTts();
  StreamSubscription? _posSub;
  StreamSubscription? _durSub;
  StreamSubscription? _playerStateSub;

  bool _isPlaying = false;
  bool _isUsingAudioPlayer = false;
  double _playbackSpeed = 1.0;
  int _currentSeconds = 0;
  int _totalDurationSeconds = 180; // Estimated 3 mins per part or real duration
  Timer? _playbackTimer;

  // Real test timer (30 mins countdown)
  int _realTestRemainingSeconds = 1800; // 30 minutes
  Timer? _examTimer;

  // Answers & UI State
  final DateTime _startTime = DateTime.now();
  final Map<int, String> _userAnswers = {};
  final ScrollController _scrollController = ScrollController();
  final Map<int, GlobalKey> _questionKeys = {};

  // Current active test & section
  late ListeningTest _test;
  bool _isLoadingDetail = false;
  String? _loadError;
  int _currentSectionIndex = 0;
  String _selectedAccent = 'en-GB'; // 'en-GB' (UK) or 'en-US' (US)

  @override
  void initState() {
    super.initState();
    _test = widget.test;
    _initTts();
    _initAudioPlayer();
    if (_test.sections.isNotEmpty) {
      _applyLoadedTest();
    } else {
      _loadTestDetail();
    }
  }

  void _applyLoadedTest() {
    _currentSectionIndex = 0;
    if (widget.targetPartNumber != null) {
      final foundIdx = _test.sections
          .indexWhere((s) => s.partNumber == widget.targetPartNumber);
      if (foundIdx != -1) {
        _currentSectionIndex = foundIdx;
      }
    }
    _questionKeys.clear();
    _initQuestionKeys();
    if (widget.isRealTest && _examTimer == null) {
      _startExamTimer();
    }
  }

  Future<void> _loadTestDetail({bool forceRefresh = false}) async {
    setState(() {
      _isLoadingDetail = true;
      _loadError = null;
    });
    try {
      final detailed = await ListeningService.effective
          .fetchTestDetail(_test, forceRefresh: forceRefresh);
      if (!mounted) return;
      setState(() {
        _test = detailed;
        _isLoadingDetail = false;
        _applyLoadedTest();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadError = 'Không thể tải nội dung đề nghe từ máy chủ.';
        _isLoadingDetail = false;
      });
    }
  }

  void _startExamTimer() {
    if (!_assessmentAvailable) return;
    _examTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() {
        if (_realTestRemainingSeconds > 0) {
          _realTestRemainingSeconds--;
        } else {
          _examTimer?.cancel();
          _autoSubmitOnTimeUp();
        }
      });
    });
  }

  void _initAudioPlayer() {
    _posSub = _audioPlayer.onPositionChanged.listen((pos) {
      if (!mounted) return;
      setState(() {
        _currentSeconds = pos.inSeconds;
      });
    });

    _durSub = _audioPlayer.onDurationChanged.listen((dur) {
      if (!mounted) return;
      if (dur.inSeconds > 0) {
        setState(() {
          _totalDurationSeconds = dur.inSeconds;
        });
      }
    });

    _playerStateSub = _audioPlayer.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
      if (state == PlayerState.completed) {
        setState(() {
          _isPlaying = false;
          _currentSeconds = _totalDurationSeconds;
        });
      } else if (state == PlayerState.playing) {
        if (!_isPlaying) setState(() => _isPlaying = true);
      } else if (state == PlayerState.paused || state == PlayerState.stopped) {
        if (_isPlaying) setState(() => _isPlaying = false);
      }
    });
  }

  Future<void> _stopAllAudio() async {
    try {
      await _audioPlayer.stop();
    } catch (_) {}
    try {
      await _flutterTts.stop();
    } catch (_) {}
    _playbackTimer?.cancel();
  }

  void _autoSubmitOnTimeUp() {
    if (!_assessmentAvailable) return;
    _stopAllAudio();
    _examTimer?.cancel();
    final timeSpent = DateTime.now().difference(_startTime).inSeconds;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        settings: activeStudyRouteSettings,
        builder: (context) => ListeningResultScreen(
          test: _test,
          userAnswers: _userAnswers,
          timeSpentSeconds: timeSpent,
        ),
      ),
    );
  }

  void _initQuestionKeys() {
    for (final sec in _test.sections) {
      for (final q in sec.questions) {
        _questionKeys[q.questionNumber] = GlobalKey();
      }
    }
  }

  Future<void> _initTts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('studydeck_listening_accent');
      if (saved != null && (saved == 'en-GB' || saved == 'en-US')) {
        _selectedAccent = saved;
      }
    } catch (_) {}

    await _flutterTts.setLanguage(_selectedAccent);
    await _flutterTts.setPitch(1.0);
    await _flutterTts.setSpeechRate(0.48 * _playbackSpeed);

    _flutterTts.setCompletionHandler(() {
      if (mounted) {
        setState(() {
          _isPlaying = false;
          _playbackTimer?.cancel();
        });
      }
    });
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _durSub?.cancel();
    _playerStateSub?.cancel();
    _audioPlayer.dispose();
    _flutterTts.stop();
    _playbackTimer?.cancel();
    _examTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _togglePlayPause() async {
    final currentSec = _test.sections[_currentSectionIndex];
    final audioUrl = currentSec.resolvedAudioUrl;

    if (_isPlaying) {
      if (_isUsingAudioPlayer) {
        await _audioPlayer.pause();
      } else {
        await _flutterTts.stop();
        _playbackTimer?.cancel();
      }
      setState(() => _isPlaying = false);
      return;
    }

    // Try playing real audio if audioUrl is present
    if (audioUrl != null && audioUrl.isNotEmpty) {
      try {
        _isUsingAudioPlayer = true;
        await _flutterTts.stop();
        _playbackTimer?.cancel();

        await _audioPlayer.setPlaybackRate(_playbackSpeed);

        if (_audioPlayer.state == PlayerState.paused) {
          await _audioPlayer.resume();
        } else {
          // Replay from the start unless the learner moved the playhead.
          final replay = _audioPlayer.state == PlayerState.completed &&
              _currentSeconds >= _totalDurationSeconds;
          final startSeconds = replay ? 0 : _currentSeconds;
          await _audioPlayer.play(UrlSource(audioUrl));
          if (startSeconds > 0) {
            await _audioPlayer.seek(Duration(seconds: startSeconds));
          }
        }
        setState(() => _isPlaying = true);
        return;
      } catch (_) {
        _isUsingAudioPlayer = false;
      }
    }

    // Fallback to TTS
    _isUsingAudioPlayer = false;
    await _playFallbackTts(currentSec);
  }

  Future<void> _playFallbackTts(ListeningSection sec) async {
    if (sec.cleanTranscript.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Phần này chưa có audio khả dụng. Không có bản đọc thay thế.')));
      return;
    }
    try {
      await _audioPlayer.stop();
    } catch (_) {}
    await _flutterTts.setLanguage(_selectedAccent);
    await _flutterTts.setSpeechRate(0.48 * _playbackSpeed);

    final transcriptText = sec.cleanTranscript;
    final textToSpeak = transcriptText.length > 3500
        ? transcriptText.substring(0, 3500)
        : transcriptText;

    await _flutterTts.speak(textToSpeak);
    setState(() => _isPlaying = true);

    _playbackTimer?.cancel();
    _playbackTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() {
        if (_currentSeconds < _totalDurationSeconds) {
          _currentSeconds++;
        } else {
          _playbackTimer?.cancel();
          _isPlaying = false;
        }
      });
    });
  }

  void _seekTo(int seconds) async {
    final maxSec = _totalDurationSeconds > 0 ? _totalDurationSeconds : 180;
    final clamped = seconds.clamp(0, maxSec);
    setState(() {
      _currentSeconds = clamped;
    });
    if (_isUsingAudioPlayer) {
      try {
        await _audioPlayer.seek(Duration(seconds: clamped));
      } catch (_) {}
    }
  }

  void _seekBy(int seconds) {
    _seekTo(_currentSeconds + seconds);
  }

  void _setSpeed(double speed) async {
    setState(() => _playbackSpeed = speed);
    if (_isUsingAudioPlayer) {
      try {
        await _audioPlayer.setPlaybackRate(speed);
      } catch (_) {}
    }
    await _flutterTts.setSpeechRate(0.48 * speed);
  }

  void _scrollToQuestion(int qNum) {
    final key = _questionKeys[qNum];
    if (key != null && key.currentContext != null) {
      Scrollable.ensureVisible(
        key.currentContext!,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
    }
  }

  String _formatTime(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  void _confirmSubmit() {
    if (!_assessmentAvailable) return;
    final totalQ = _test.totalQuestions;
    final answeredQ = _userAnswers.length;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        title: Wrap(
          runSpacing: AppSpace.s8,
          children: [
            Icon(Icons.assignment_turned_in_rounded,
                color: AppColors.of(context).primary,
                size: AppDimensions.iconMedium),
            const SizedBox(width: AppSpace.s8),
            Text('Nộp bài thi',
                style: Theme.of(context).textTheme.titleLarge!.copyWith(
                      fontWeight: FontWeight.bold,
                    )),
          ],
        ),
        content: Text(
          answeredQ < totalQ
              ? 'Bạn đã trả lời $answeredQ/$totalQ câu hỏi. Bạn có chắc chắn muốn nộp bài ngay để xem điểm và lời giải không?'
              : 'Bạn đã hoàn thành đủ $totalQ câu hỏi. Nộp bài ngay để xem kết quả quy đổi Band Score?',
          style: Theme.of(context).textTheme.bodyMedium!.copyWith(height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Tiếp tục làm bài',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium!
                    .copyWith(color: AppColors.of(context).onSurfaceVariant)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              _stopAllAudio();
              final timeSpent = DateTime.now().difference(_startTime).inSeconds;
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  settings: activeStudyRouteSettings,
                  builder: (context) => ListeningResultScreen(
                    test: _test,
                    userAnswers: _userAnswers,
                    timeSpentSeconds: timeSpent,
                  ),
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF293344),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button)),
            ),
            child: const Text('Nộp bài & Xem điểm'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingDetail || _loadError != null || _test.sections.isEmpty) {
      return Scaffold(
        backgroundColor: AppColors.backgroundOf(context),
        appBar: AppBar(
          backgroundColor: AppColors.of(context).surface,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          leading: IconButton(
            tooltip: 'Đóng',
            icon: Icon(Icons.close_rounded,
                size: AppDimensions.navigationIcon,
                color: AppColors.of(context).onSurface),
            onPressed: () => Navigator.pop(context),
          ),
          title: Text(
            _test.title,
            style: Theme.of(context).textTheme.titleMedium!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.of(context).onSurface,
                ),
          ),
        ),
        body: ResponsiveContent(
          child: Center(
            child: _isLoadingDetail
                ? const CustomLoading()
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_loadError ?? 'Chưa có nội dung bài nghe.'),
                      const SizedBox(height: AppSpace.s8),
                      TextButton(
                        onPressed: () => _loadTestDetail(forceRefresh: true),
                        child: const Text('Thử lại'),
                      ),
                    ],
                  ),
          ),
        ),
      );
    }

    final currentSec = _test.sections[_currentSectionIndex];
    final totalQ = _test.totalQuestions;
    final answeredQ = _userAnswers.length;

    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'Đóng',
          constraints: const BoxConstraints.tightFor(
            width: AppDimensions.touchTarget,
            height: AppDimensions.touchTarget,
          ),
          icon: Icon(Icons.close_rounded,
              size: AppDimensions.navigationIcon,
              color: AppColors.of(context).onSurface),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _test.title,
              style: Theme.of(context).textTheme.titleMedium!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.of(context).onSurface),
            ),
            Text(
              _test.subtitle,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall!
                  .copyWith(color: AppColors.of(context).onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          if (widget.isRealTest && _assessmentAvailable)
            Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.of(context).errorContainer,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.of(context).error),
              ),
              child: Wrap(
                runSpacing: AppSpace.s8,
                children: [
                  Icon(Icons.timer_outlined,
                      size: AppDimensions.iconExtraSmall,
                      color: AppColors.of(context).onErrorContainer),
                  const SizedBox(width: 3),
                  Text(
                    _formatTime(_realTestRemainingSeconds),
                    style: Theme.of(context).textTheme.labelMedium!.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppColors.of(context).onErrorContainer,
                        ),
                  ),
                ],
              ),
            ),
          if (_assessmentAvailable)
            Padding(
            padding: const EdgeInsets.only(right: 14.0),
            child: TextButton.icon(
              onPressed: _confirmSubmit,
              icon: Icon(Icons.check_circle_outline_rounded,
                  size: AppDimensions.iconExtraSmall,
                  color: AppColors.of(context).onPrimaryContainer),
              label: Text(
                'Nộp bài',
                style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      color: AppColors.of(context).onPrimaryContainer,
                      fontWeight: FontWeight.bold,
                    ),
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
          child: Column(
        children: [
          // 1. Sticky Audio Player Bar
          _buildAudioPlayerBar(),

          // 2. Section Selector Tabs (Part 1, Part 2...)
          if (_test.sections.length > 1) _buildSectionTabs(),

          // 3. Questions Interactive Content
          Expanded(
            child: ListView(
              controller: _scrollController,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
              children: [
                // Instructions Box
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.of(context).surfaceContainerLow,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                        color: AppColors.of(context).outline, width: 1.5),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.info_outline_rounded,
                          size: AppDimensions.iconSmall,
                          color: Color(0xFF3B82F6)),
                      const SizedBox(width: AppSpace.s8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              currentSec.sectionTitle,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall!
                                  .copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.of(context).onSurface,
                                  ),
                            ),
                            const SizedBox(height: AppSpace.s4),
                            Text(
                              currentSec.sectionInstruction,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall!
                                  .copyWith(
                                    color:
                                        AppColors.of(context).onSurfaceVariant,
                                    fontStyle: FontStyle.italic,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpace.s16),

                // List of Questions
                ...currentSec.questions.map((q) => _buildQuestionItem(q)),
              ],
            ),
          ),
        ],
      )),

      // 4. Bottom Floating Question Navigator
      bottomNavigationBar: _buildBottomNavigator(answeredQ, totalQ),
    );
  }

  Widget _buildAudioPlayerBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        border: Border(
          bottom: BorderSide(color: AppColors.of(context).outlineVariant),
        ),
        boxShadow: const [AppColors.cardShadow],
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    // Replay -5s
                    IconButton(
                      icon: Icon(
                        Icons.replay_5_rounded,
                        size: AppDimensions.iconMedium,
                        color: AppColors.of(context).onSurfaceVariant,
                      ),
                      tooltip: 'Lùi 5s',
                      onPressed: () => _seekBy(-5),
                    ),

                    // Play / Pause
                    GestureDetector(
                      onTap: _togglePlayPause,
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: LearnHub.ink,
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.of(context)
                                  .primary
                                  .withValues(alpha: 0.3),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Icon(
                          _isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: AppDimensions.iconLarge,
                        ),
                      ),
                    ),

                    // Forward +5s
                    IconButton(
                      icon: Icon(
                        Icons.forward_5_rounded,
                        size: AppDimensions.iconMedium,
                        color: AppColors.of(context).onSurfaceVariant,
                      ),
                      tooltip: 'Tiến 5s',
                      onPressed: () => _seekBy(5),
                    ),

                    Text(
                      '${_formatTime(_currentSeconds)} / '
                      '${_formatTime(_totalDurationSeconds)}',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ],
                ),
              ),

              // Speed Selector
              PopupMenuButton<double>(
                tooltip: 'Tốc độ phát',
                initialValue: _playbackSpeed,
                onSelected: _setSpeed,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.of(context).surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: AppColors.of(context).outline,
                      width: 1.5,
                    ),
                  ),
                  child: Wrap(
                    runSpacing: AppSpace.s8,
                    children: [
                      Text(
                        '${_playbackSpeed}x',
                        style:
                            Theme.of(context).textTheme.labelMedium!.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.of(context).onSurface,
                                ),
                      ),
                      Icon(Icons.arrow_drop_down_rounded,
                          size: AppDimensions.iconExtraSmall,
                        color: AppColors.of(context).onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
                itemBuilder: (context) => [
                  const PopupMenuItem(value: 0.75, child: Text('0.75x (Chậm)')),
                  const PopupMenuItem(value: 1.0, child: Text('1.0x (Chuẩn)')),
                  const PopupMenuItem(
                    value: 1.25,
                    child: Text('1.25x (Nhanh)'),
                  ),
                  const PopupMenuItem(
                    value: 1.5,
                    child: Text('1.5x (Rất nhanh)'),
                  ),
                ],
              ),
            ],
          ),

          // Seekbar Slider
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              activeTrackColor: AppColors.of(context).primary,
              inactiveTrackColor: AppColors.of(context).outlineVariant,
              thumbColor: AppColors.of(context).primary,
            ),
            child: Slider(
              value: _currentSeconds.toDouble().clamp(
                  0,
                  (_totalDurationSeconds > 0 ? _totalDurationSeconds : 180)
                        .toDouble(),
                  ),
              max: (_totalDurationSeconds > 0 ? _totalDurationSeconds : 180)
                  .toDouble(),
              onChanged: (val) {
                _seekTo(val.toInt());
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTabs() {
    return Container(
      constraints: const BoxConstraints(minHeight: 42),
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Wrap(
        runSpacing: AppSpace.s8,
        children: _test.sections.asMap().entries.map((entry) {
          final idx = entry.key;
          final sec = entry.value;
          final isSelected = idx == _currentSectionIndex;

          return GestureDetector(
            onTap: () async {
              if (_currentSectionIndex == idx) return;
              await _stopAllAudio();
              setState(() {
                _currentSectionIndex = idx;
                _currentSeconds = 0;
                _totalDurationSeconds = 180;
                _isPlaying = false;
                _isUsingAudioPlayer = false;
              });
            },
            child: Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: isSelected
                    ? AppColors.of(context).primaryContainer
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: isSelected
                      ? AppColors.of(context).primary
                      : AppColors.of(context).outlineVariant,
                ),
              ),
              child: Text(
                'Part ${sec.partNumber}',
                style: Theme.of(context).textTheme.bodySmall!.copyWith(
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.w500,
                      color: isSelected
                          ? AppColors.of(context).primary
                          : AppColors.of(context).onSurfaceVariant,
                    ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildQuestionItem(ListeningQuestion q) {
    final isAnswered = _userAnswers.containsKey(q.questionNumber) &&
        _userAnswers[q.questionNumber]!.trim().isNotEmpty;

    return Container(
      key: _questionKeys[q.questionNumber],
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isAnswered
              ? AppColors.of(context).outline
              : AppColors.of(context).outlineVariant,
          width: isAnswered ? 1.5 : 1.0,
        ),
        boxShadow: const [
          AppColors.cardShadow,
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Question Header
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isAnswered
                      ? AppColors.of(context).primary
                      : AppColors.of(context).surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${q.questionNumber}',
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: isAnswered
                            ? Colors.white
                            : AppColors.of(context).onSurfaceVariant,
                      ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  q.questionText,
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.of(context).onSurface,
                        height: 1.35,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s12),

          // Interactive Answer Inputs
          if (q.options != null && q.options!.isNotEmpty)
            Column(
              children: q.options!.map((opt) {
                final optLetter = opt.substring(0, 1); // e.g. "A", "B", "C"
                final isSelected = _userAnswers[q.questionNumber] == optLetter;

                return GestureDetector(
                  onTap: () {
                    setState(() {
                      _userAnswers[q.questionNumber] = optLetter;
                    });
                  },
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.of(context).primaryContainer
                          : AppColors.of(context).surfaceContainerLow,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: isSelected
                            ? AppColors.of(context).primary
                            : AppColors.of(context).outlineVariant,
                        width: isSelected ? 1.5 : 1.0,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isSelected
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_off_rounded,
                          size: AppDimensions.iconSmall,
                          color: isSelected
                              ? AppColors.of(context).primary
                              : AppColors.of(context).onSurfaceVariant,
                        ),
                        const SizedBox(width: AppSpace.s8),
                        Expanded(
                          child: Text(
                            opt,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium!
                                .copyWith(
                                  color: isSelected
                                      ? AppColors.of(context).primary
                                      : AppColors.of(context).onSurface,
                                  fontWeight: isSelected
                                      ? FontWeight.w600
                                      : FontWeight.normal,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            )
          else
            TextField(
              decoration: InputDecoration(
                hintText: 'Nhập câu trả lời...',
                hintStyle: Theme.of(context)
                    .textTheme
                    .bodyMedium!
                    .copyWith(color: AppColors.of(context).onSurfaceVariant),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                filled: true,
                fillColor: AppColors.of(context).surfaceContainerLow,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.input),
                  borderSide:
                      BorderSide(color: AppColors.of(context).outlineVariant),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.input),
                  borderSide: BorderSide(
                      color: AppColors.of(context).primary, width: 1.5),
                ),
              ),
              style: Theme.of(context)
                  .textTheme
                  .titleSmall!
                  .copyWith(fontWeight: FontWeight.bold),
              onChanged: (val) {
                setState(() {
                  if (val.trim().isEmpty) {
                    _userAnswers.remove(q.questionNumber);
                  } else {
                    _userAnswers[q.questionNumber] = val;
                  }
                });
              },
            ),
        ],
      ),
    );
  }

  Widget _buildBottomNavigator(int answered, int total) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        border: Border(
          top: BorderSide(color: AppColors.of(context).outlineVariant),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpace.s12,
          runSpacing: AppSpace.s8,
          children: [
            // Open Grid Sheet Button
            OutlinedButton.icon(
              onPressed: _showQuestionNavigatorSheet,
              icon: Icon(Icons.grid_view_rounded,
                  size: AppDimensions.iconSmall,
                color: AppColors.of(context).primary,
              ),
              label: Text(
                'Đã làm: $answered/$total',
                style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.of(context).primary,
                    ),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: AppColors.of(context).outline),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
            ),
            if (_assessmentAvailable)
              ElevatedButton(
                onPressed: _confirmSubmit,
                child: const Text('Nộp bài thi'),
              )
            else
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.of(context).surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(AppRadius.button),
                  border: Border.all(
                    color: AppColors.of(context).outlineVariant,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: AppDimensions.iconExtraSmall,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Chỉ xem',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _showQuestionNavigatorSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(AppRadius.hero)),
      ),
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                runSpacing: AppSpace.s8,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Text(
                    'Bảng điều hướng câu hỏi',
                    style: Theme.of(context).textTheme.titleMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).onSurface),
                  ),
                  IconButton(
                    icon:
                        const Icon(Icons.close, size: AppDimensions.iconSmall),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.s12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children:
                    _test.sections.expand((sec) => sec.questions).map((q) {
                  final hasAns = _userAnswers.containsKey(q.questionNumber) &&
                      _userAnswers[q.questionNumber]!.trim().isNotEmpty;
                  return GestureDetector(
                    onTap: () {
                      Navigator.pop(ctx);
                      _scrollToQuestion(q.questionNumber);
                    },
                    child: Container(
                      width: 42,
                      constraints: const BoxConstraints(minHeight: 42),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: hasAns
                            ? AppColors.of(context).primary
                            : AppColors.of(context).surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: hasAns
                              ? AppColors.of(context).primary
                              : AppColors.of(context).outlineVariant,
                        ),
                      ),
                      child: Text(
                        '${q.questionNumber}',
                        style: Theme.of(context).textTheme.titleSmall!.copyWith(
                              fontWeight: FontWeight.bold,
                              color: hasAns
                                  ? Colors.white
                                  : AppColors.of(context).onSurfaceVariant,
                            ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: AppSpace.s16),
            ],
          ),
        );
      },
    );
  }
}
