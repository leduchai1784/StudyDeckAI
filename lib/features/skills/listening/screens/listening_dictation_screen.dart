import '../../../../core/widgets/custom_loading.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../app/theme.dart';
import '../../../../app/routes/study_time_tracking.dart';
import '../../../../core/storage/user_scope.dart';
import '../../../../services/dictation_score_repository.dart';
import '../../../../services/listening_service.dart';
import '../models/dictation_model.dart';
import '../models/dictation_practice_evidence.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/learn_hub.dart';

class ListeningDictationScreen extends StatefulWidget {
  final DictationExercise? exercise;
  /// A wrong-only child is for review, not a new original score.
  final bool isWrongReview;

  /// Low-level stop dependency for a deterministic media-race widget test.
  final Future<void> Function()? stopRecordedAudio;

  const ListeningDictationScreen({
    super.key,
    this.exercise,
    this.isWrongReview = false,
    this.stopRecordedAudio,
  });

  @override
  State<ListeningDictationScreen> createState() =>
      _ListeningDictationScreenState();
}

class _ListeningDictationScreenState extends State<ListeningDictationScreen> {
  late DictationExercise _exercise;
  bool _isLoadingDetail = false;
  String? _loadError;
  final AudioPlayer _audioPlayer = AudioPlayer();
  final FlutterTts _flutterTts = FlutterTts();
  final TextEditingController _inputController = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();
  StreamSubscription? _playerStateSub;

  int _currentIndex = 0;
  bool _isPlaying = false;
  int _playbackGeneration = 0;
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
  final _lease = UserScope.instance.capture();
  final _scores = DictationScoreRepository();
  DictationPracticeScore? _originalScore;
  bool _expired = false;
  bool _savingScore = false, _scoreSaved = false, _saveFailed = false;
  bool get _current => !_expired && _lease.isCurrent;

  bool _isActivePlayback(int generation) =>
      mounted && _current && generation == _playbackGeneration;

  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_accountChanged);
    _exercise = widget.exercise ??
        const DictationExercise(
          id: '',
          title: 'Chép chính tả',
          bandLevel: 'Band 6.0 - 7.5',
          sourceTopic: '',
          durationMinutes: 5,
          sentences: [],
        );
    _initAudioPlayer();
    _initTts();

    if (_exercise.sentences.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _playCurrentSentence(isSlow: false);
        }
      });
    } else {
      _loadExerciseDetail();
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
        _exercise = detailed;
        _isLoadingDetail = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _current && _exercise.sentences.isNotEmpty) {
          _playCurrentSentence(isSlow: false);
        }
      });
    } catch (_) {
      if (!mounted) return;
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
      _inputController.clear();
    });
    unawaited(_stopAllAudio());
  }

  void _initAudioPlayer() {
    _playerStateSub = _audioPlayer.onPlayerStateChanged.listen((state) {
      if (!mounted || !_current) return;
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
      if (saved != null && (saved == 'en-GB' || saved == 'en-US')) {
        _selectedAccent = saved;
      }

      await _flutterTts.setLanguage(_selectedAccent);
      await _flutterTts.setPitch(1.0);
      await _flutterTts.setSpeechRate(0.46);

      _flutterTts.setCompletionHandler(() {
        if (mounted) setState(() => _isPlaying = false);
      });
      _flutterTts.setErrorHandler((_) {
        if (mounted) setState(() => _isPlaying = false);
      });
    } catch (_) {
      // Graceful fallback if TTS fails on specific hardware
    }
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_accountChanged);
    ++_playbackGeneration;
    _playerStateSub?.cancel();
    _audioPlayer.dispose();
    try {
      _flutterTts.stop();
    } catch (_) {}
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

  Future<void> _stopAllAudio({int? generation}) async {
    final request = generation ?? ++_playbackGeneration;
    try {
      await (widget.stopRecordedAudio ?? _audioPlayer.stop)();
    } catch (_) {}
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
    final generation = ++_playbackGeneration;
    final speed = isSlow ? 0.75 : 1.0;
    await _stopAllAudio(generation: generation);
    if (!_isActivePlayback(generation)) return;

    if (sentence.audioUrl != null && sentence.audioUrl!.trim().isNotEmpty) {
      try {
        await _audioPlayer.setPlaybackRate(speed);
        if (!_isActivePlayback(generation)) return;
        await _audioPlayer.play(UrlSource(sentence.audioUrl!.trim()));
        if (_isActivePlayback(generation)) {
          setState(() => _isPlaying = true);
        }
        return;
      } catch (_) {
        // Fall back only if this is still the requested sentence.
      }
    }

    if (_isActivePlayback(generation)) {
      await _speakTts(sentence.targetText,
          isSlow: isSlow, generation: generation);
    }
  }

  Future<void> _speakTts(String text,
      {required bool isSlow, required int generation}) async {
    if (!_isActivePlayback(generation)) return;
    try {
      await _flutterTts.stop();
      if (!_isActivePlayback(generation)) return;
      setState(() => _isPlaying = true);
      await _flutterTts.setLanguage(_selectedAccent);
      if (!_isActivePlayback(generation)) return;
      await _flutterTts.setSpeechRate(isSlow ? 0.30 : 0.46);
      if (!_isActivePlayback(generation)) return;
      await _flutterTts.speak(text);
    } catch (_) {
      if (_isActivePlayback(generation)) {
        setState(() => _isPlaying = false);
      }
    }
  }

  void _checkAnswer() {
    if (!_current || _isFinished || _isChecked) return;
    final current = _exercise.sentences[_currentIndex];
    final text = _inputController.text.trim();
    if (text.isEmpty) return;

    final accuracy = current.calculateAccuracy(text);
    _userAnswers[_currentIndex] = text;
    _feedbackAnswers[_currentIndex] = text;
    _revealedIndices.remove(_currentIndex);
    if (_evidence.checked(_currentIndex, text)) {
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
    _playCurrentSentence(isSlow: false);
    _unfocus();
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
      _playCurrentSentence(isSlow: false);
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
        await Future.wait([_audioPlayer.stop(), _flutterTts.stop()])
            .timeout(const Duration(seconds: 1));
      } catch (_) {
        // The retry can still open even when audio is unavailable.
      }
      if (!mounted || !_current) return;
      setState(() => _isPlaying = false);
      // The retry has its own session evidence; Back restores this result.
      await Navigator.push(
        context,
        MaterialPageRoute(
          settings: activeStudyRouteSettings,
          builder: (context) => ListeningDictationScreen(
              exercise: reviewEx, isWrongReview: true),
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
            onPressed: () => Navigator.pop(ctx),
            child: Text('Luyện tiếp',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium!
                    .copyWith(color: AppColors.of(context).onSurfaceVariant)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              if (!mounted || !_current || _isFinished) return;
              setState(() => _isFinished = true);
              _retainOriginalScore();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.of(context).primary,
              foregroundColor: Colors.white,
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
      if (mounted && _current) setState(() => _scoreSaved = true);
    } catch (_) {
      if (mounted && _current) setState(() => _saveFailed = true);
    } finally {
      if (mounted && _current) setState(() => _savingScore = false);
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
        ],
      );

  void _resetExercise() {
    if (!_current || _savingScore) return;
    setState(() {
      _originalScore = null;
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
    });
    _playCurrentSentence(isSlow: false);
    _unfocus();
  }

  @override
  Widget build(BuildContext context) {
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
        ? const Color(0xFF10B981)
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
    final completedCount = _evidence.checkedCount;

    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0.5,
        leading: const AppBackButton(),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _exercise.title,
              style: Theme.of(context).textTheme.titleMedium!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.of(context).onSurface),
            ),
            Text(
              'Câu ${_currentIndex + 1}/$totalSentences • ${_exercise.bandLevel}',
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
              Text(
                (currentSentence.audioUrl?.trim().isNotEmpty ?? false)
                    ? 'Tự luyện · Âm thanh từ bài học'
                    : 'Tự luyện · Giọng đọc hệ thống (TTS)',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpace.s8),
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
                      text = Colors.white;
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
                      // Play button
                      IconButton(
                        tooltip: 'Phát câu nghe',
                        onPressed: () => _playCurrentSentence(isSlow: false),
                        style: _dictationControlStyle(LearnHub.sky),
                        icon: Icon(
                          _isPlaying
                              ? Icons.volume_up_rounded
                              : Icons.play_arrow_rounded,
                          color: LearnHub.ink,
                          size: AppDimensions.iconLarge,
                        ),
                      ),
                      const SizedBox(height: AppSpace.s8),
                      Text(
                        'Chạm nút để nghe câu phát âm',
                        style: Theme.of(context).textTheme.bodySmall!.copyWith(
                              color: AppColors.of(context).onSurfaceVariant,
                            ),
                      ),
                      const SizedBox(height: AppSpace.s12),

                      // Helper Controls Row (Flexible to prevent any overflow)
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () =>
                                  _playCurrentSentence(isSlow: false),
                              icon: const Icon(
                                Icons.replay_rounded,
                                size: AppDimensions.iconExtraSmall,
                                color: LearnHub.ink,
                              ),
                              label: Text(
                                'Nghe 1.0x',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: LearnHub.ink,
                                    ),
                              ),
                              style: _dictationControlStyle(LearnHub.sky),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () =>
                                  _playCurrentSentence(isSlow: true),
                              icon: const Icon(
                                Icons.slow_motion_video_rounded,
                                size: AppDimensions.iconExtraSmall,
                                color: LearnHub.ink,
                              ),
                              label: Text(
                                'Chậm 0.75x',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: LearnHub.ink,
                                    ),
                              ),
                              style: _dictationControlStyle(LearnHub.sky),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: _DictationHintButton(
                              visible: _showHint,
                              onPressed: () =>
                                  setState(() => _showHint = !_showHint),
                            ),
                          ),
                        ],
                      ),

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
                            currentSentence.hint,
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
                          foregroundColor:
                              AppColors.of(context).onSurfaceVariant,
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
                            color: Color(0xFF0284C7),
                          ),
                          label: Text(
                            'Đáp án',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium!
                                .copyWith(color: const Color(0xFF0284C7)),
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
                            foregroundColor: AppColors.of(context).primary,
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

              if (!_isChecked)
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _inputController.text.trim().isEmpty
                          ? null
                          : _checkAnswer,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.of(context).primary,
                        foregroundColor: AppColors.of(context).onPrimary,
                        minimumSize: const Size(0, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.button),
                        ),
                        elevation: 0,
                      ),
                      child: const Text('Kiểm tra câu trả lời'),
                    ),
                  ),

                // 6. Reveal Mode Banner
              if (_isRevealed) ...[
                const SizedBox(height: AppSpace.s12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF86EFAC)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        runSpacing: AppSpace.s8,
                        children: [
                          const Icon(Icons.lightbulb_rounded,
                              size: AppDimensions.iconSmall,
                              color: Color(0xFF16A34A)),
                          const SizedBox(width: 6),
                          Text(
                            'Đáp án tham khảo:',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall!
                                .copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF15803D)),
                          ),
                          InkWell(
                            onTap: _copyAnswerToInput,
                            child: Wrap(
                              runSpacing: AppSpace.s8,
                              children: [
                                const Icon(Icons.copy_rounded,
                                    size: AppDimensions.iconExtraSmall,
                                    color: Color(0xFF16A34A)),
                                const SizedBox(width: 3),
                                Text('Điền vào ô',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium!
                                        .copyWith(
                                            color: const Color(0xFF16A34A),
                                            fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const Text('Xem hoặc điền đáp án không đổi kết quả lần kiểm tra đầu tiên.'),
                      const SizedBox(height: 6),
                      Text(
                        currentSentence.targetText,
                        style: Theme.of(context).textTheme.titleSmall!.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.of(context).onSurface),
                      ),
                      const SizedBox(height: 6),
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

              if (_isRevealed)
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: _resetCurrentSentence,
                      icon: const Icon(Icons.replay_rounded),
                      label: const Text('Làm lại'),
                    ),
                    const SizedBox(width: AppSpace.s8),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: displayedIndex < totalSentences - 1
                            ? () => _moveFrom(displayedIndex, 1)
                            : _showFinishConfirmation,
                        child: Text(displayedIndex < totalSentences - 1
                            ? 'Câu tiếp theo'
                            : 'Hoàn thành bài tập'),
                      ),
                    ),
                  ],
                ),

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
                            'Độ khớp từ: ${(_lastAccuracy * 100).toInt()}%',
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
                            child: Wrap(
                              runSpacing: AppSpace.s8,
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
                                            color:
                                                AppColors.of(context).primary,
                                            fontWeight: FontWeight.bold)),
                              ],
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
                          _inputController.text, currentSentence.targetText),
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
                const SizedBox(height: 10),
                Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: _resetCurrentSentence,
                        icon: const Icon(Icons.replay_rounded),
                        label: const Text('Làm lại'),
                      ),
                      const SizedBox(width: AppSpace.s8),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: displayedIndex < totalSentences - 1
                              ? () => _moveFrom(displayedIndex, 1)
                              : _showFinishConfirmation,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF007D53),
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 48),
                          ),
                          child: Text(
                            _currentIndex < totalSentences - 1
                                ? 'Câu tiếp theo'
                                : 'Hoàn thành bài tập',
                          ),
                        ),
                      ),
                    ],
                  ),

              ],
              const SizedBox(height: AppSpace.s32),
            ],
          ),
        ),
      )),
    );
  }

  // Visual Word-by-Word Diff Comparison with LCS
  Widget _buildWordDiffComparison(String userText, String targetText) {
    final cleanUser =
        userText.toLowerCase().replaceAll(RegExp(r'[^\w\s]'), '').trim();
    final userWords =
        cleanUser.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final targetOriginalWords =
        targetText.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();

    // Map matched target indices using LCS
    final Set<int> matchedTargetIndices = {};
    int uIdx = 0;
    for (int tIdx = 0; tIdx < targetOriginalWords.length; tIdx++) {
      final cleanTargetWord = targetOriginalWords[tIdx]
          .toLowerCase()
          .replaceAll(RegExp(r'[^\w\s]'), '');
      if (uIdx < userWords.length && userWords[uIdx] == cleanTargetWord) {
        matchedTargetIndices.add(tIdx);
        uIdx++;
      } else {
        // Look ahead 1 word in user input to handle single word insertion/deletion
        if (uIdx + 1 < userWords.length &&
            userWords[uIdx + 1] == cleanTargetWord) {
          matchedTargetIndices.add(tIdx);
          uIdx += 2;
        }
      }
    }

    return Wrap(
      spacing: 5,
      runSpacing: 5,
      children: List.generate(targetOriginalWords.length, (idx) {
        final targetOriginal = targetOriginalWords[idx];
        final isMatch = matchedTargetIndices.contains(idx);

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: isMatch ? const Color(0xFFDCFCE7) : const Color(0xFFFEE2E2),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color:
                  isMatch ? const Color(0xFF86EFAC) : const Color(0xFFFCA5A5),
            ),
          ),
          child: Text(
            targetOriginal,
            style: Theme.of(context).textTheme.labelMedium!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: isMatch
                      ? const Color(0xFF15803D)
                      : const Color(0xFFB91C1C),
                ),
          ),
        );
      }),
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
          const Text(
              'Kết quả tự luyện trên thiết bị · Không phải điểm đánh giá chính thức.'),
          const SizedBox(height: AppSpace.s8),
          const Text('Độ khớp từ tính trên lần kiểm tra đầu tiên của mỗi câu đã kiểm tra. '
              'Câu chưa kiểm tra, xem đáp án hoặc luyện lại không tăng điểm.'),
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
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: const Icon(Icons.celebration_rounded,
                      color: Color(0xFF10B981),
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
                        title: 'Độ khớp từ',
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
                            ? const Color(0xFF059669)
                            : AppColors.of(context).onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.s16),

          _scoreStatus(),
          const SizedBox(height: AppSpace.s16),

          // 2. Action Buttons Section
          if (hasErrorsToReview) ...[
            ElevatedButton.icon(
              onPressed: _practiceIncorrectSentences,
              icon: const Icon(Icons.fitness_center_rounded,
                  size: AppDimensions.iconSmall),
              label: Text(
                'Luyện lại ${total - perfectCount} câu cần ôn',
                style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEA580C),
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
                _stopAllAudio();
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                      settings: activeStudyRouteSettings,
                      builder: (_) =>
                          ListeningDictationScreen(exercise: nextExercise)),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.of(context).primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.button)),
                padding:
                    const EdgeInsets.symmetric(vertical: 13, horizontal: 16),
                elevation: 0,
              ),
              child: Text(
                'Bài tiếp theo: ${nextExercise.title}',
                style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
            ),
            const SizedBox(height: 10),
          ],

          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _savingScore ? null : _resetExercise,
                  icon: const Icon(Icons.replay_rounded,
                      size: AppDimensions.iconExtraSmall),
                  label: const Text('Làm lại từ đầu'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.of(context).onSurfaceVariant,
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
                    foregroundColor: AppColors.of(context).onSurfaceVariant,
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

            final badgeColor = acc == null
                ? AppColors.of(context).onSurfaceVariant
                : isAccurate
                    ? const Color(0xFF10B981)
                    : const Color(0xFFEF4444);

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
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          pct == null
                              ? 'Câu ${idx + 1} • Chưa kiểm tra'
                              : 'Câu ${idx + 1} • Khớp từ $pct%',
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
                          .copyWith(color: const Color(0xFFDC2626)),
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

ButtonStyle _dictationControlStyle(Color tint) => OutlinedButton.styleFrom(
      backgroundColor: tint,
      side: const BorderSide(color: LearnHub.ink, width: 1.8),
      foregroundColor: LearnHub.ink,
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.button),
      ),
    );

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
          visible ? LearnHub.gold : AppColors.of(context).surface,
        ),
        icon: Icon(
          Icons.lightbulb_rounded,
          color: visible ? LearnHub.ink : const Color(0xFFB86D05),
        ),
      ),
    );
  }
}
