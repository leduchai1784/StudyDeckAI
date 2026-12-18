import '../../../../core/widgets/custom_loading.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import '../../../ai_tutor/services/ai_error.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../app/theme.dart';
import '../../../../services/listening_service.dart';
import '../models/dictation_model.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../ai_tutor/services/gemini_ai_tutor_service.dart';

class ListeningDictationScreen extends StatefulWidget {
  final DictationExercise? exercise;

  const ListeningDictationScreen({
    super.key,
    this.exercise,
  });

  @override
  State<ListeningDictationScreen> createState() =>
      _ListeningDictationScreenState();
}

class _ListeningDictationScreenState extends State<ListeningDictationScreen> {
  final GeminiAiTutorService _aiService = GeminiAiTutorService();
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
  bool _showHint = false;
  bool _isChecked = false;
  bool _isRevealed = false;
  double _lastAccuracy = 0.0;
  bool _isFinished = false;

  bool _isDiagnosing = false;
  ListeningDiagnosticResult? _currentSentenceDiagnostic;

  String _selectedAccent = 'en-GB'; // 'en-GB' (UK) or 'en-US' (US)

  // Track progress and answers across sentences
  final Map<int, String> _userAnswers = {};
  final Map<int, bool> _completedMap = {};

  @override
  void initState() {
    super.initState();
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
      if (!mounted) return;
      setState(() {
        _exercise = detailed;
        _isLoadingDetail = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _exercise.sentences.isNotEmpty) {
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

  void _initAudioPlayer() {
    _playerStateSub = _audioPlayer.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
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

  Future<void> _stopAllAudio() async {
    try {
      await _audioPlayer.stop();
    } catch (_) {}
    try {
      await _flutterTts.stop();
    } catch (_) {}
    if (mounted) setState(() => _isPlaying = false);
  }

  void _playCurrentSentence({required bool isSlow}) async {
    if (_isFinished) return;
    final sentence = _exercise.sentences[_currentIndex];
    final speed = isSlow ? 0.75 : 1.0;

    await _stopAllAudio();

    if (sentence.audioUrl != null && sentence.audioUrl!.trim().isNotEmpty) {
      try {
        await _audioPlayer.setPlaybackRate(speed);
        await _audioPlayer.play(UrlSource(sentence.audioUrl!.trim()));
        if (mounted) setState(() => _isPlaying = true);
        return;
      } catch (_) {
        // Fallback to TTS if network audio playback fails
      }
    }

    _speakTts(sentence.targetText, isSlow: isSlow);
  }

  void _playSpecificSentence(DictationSentence sentence) async {
    await _stopAllAudio();
    if (sentence.audioUrl != null && sentence.audioUrl!.trim().isNotEmpty) {
      try {
        await _audioPlayer.setPlaybackRate(1.0);
        await _audioPlayer.play(UrlSource(sentence.audioUrl!.trim()));
        if (mounted) setState(() => _isPlaying = true);
        return;
      } catch (_) {
        // Fallback to TTS if network audio fails
      }
    }
    _speakTts(sentence.targetText, isSlow: false);
  }

  void _speakTts(String text, {required bool isSlow}) async {
    try {
      await _flutterTts.stop();
      if (!mounted) return;
      setState(() => _isPlaying = true);
      await _flutterTts.setLanguage(_selectedAccent);
      await _flutterTts.setSpeechRate(isSlow ? 0.30 : 0.46);
      await _flutterTts.speak(text);
    } catch (_) {
      if (mounted) setState(() => _isPlaying = false);
    }
  }

  void _checkAnswer() {
    final current = _exercise.sentences[_currentIndex];
    final text = _inputController.text.trim();
    if (text.isEmpty) return;

    final accuracy = current.calculateAccuracy(text);
    final isAccurate = current.isAccurate(text);

    _userAnswers[_currentIndex] = text;
    if (isAccurate || accuracy >= 0.7) {
      _completedMap[_currentIndex] = true;
    }

    setState(() {
      _isChecked = true;
      _isRevealed = false;
      _lastAccuracy = accuracy;
    });
    _unfocus();
  }

  void _revealAnswer() {
    final current = _exercise.sentences[_currentIndex];
    setState(() {
      _isChecked = true;
      _isRevealed = true;
      _showHint = true;
      _lastAccuracy = current.calculateAccuracy(_inputController.text);
    });
    _unfocus();
  }

  void _copyAnswerToInput() {
    final current = _exercise.sentences[_currentIndex];
    setState(() {
      _inputController.text = current.targetText;
      _userAnswers[_currentIndex] = current.targetText;
      _completedMap[_currentIndex] = true;
      _lastAccuracy = 1.0;
      _isRevealed = false;
      _isChecked = true;
    });
    _unfocus();
  }

  void _resetCurrentSentence() {
    setState(() {
      _isChecked = false;
      _isRevealed = false;
      _showHint = false;
      _lastAccuracy = 0.0;
      _inputController.clear();
      _userAnswers[_currentIndex] = '';
      _currentSentenceDiagnostic = null;
    });
    _playCurrentSentence(isSlow: false);
    _unfocus();
  }

  void _prevSentence() {
    if (_currentIndex > 0) {
      _saveCurrentAnswer();
      setState(() {
        _currentIndex--;
        _loadSentenceState();
      });
      _playCurrentSentence(isSlow: false);
      _unfocus();
    }
  }

  void _nextSentence() {
    if (_currentIndex < _exercise.sentences.length - 1) {
      _saveCurrentAnswer();
      setState(() {
        _currentIndex++;
        _loadSentenceState();
      });
      _playCurrentSentence(isSlow: false);
      _unfocus();
    } else {
      _showFinishConfirmation();
    }
  }

  void _jumpToSentence(int index) {
    if (index >= 0 &&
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
    _isChecked = _completedMap[_currentIndex] == true;
    _isRevealed = false;
    _showHint = false;
    _currentSentenceDiagnostic = null;
    if (existingAnswer.isNotEmpty) {
      _lastAccuracy =
          _exercise.sentences[_currentIndex].calculateAccuracy(existingAnswer);
    } else {
      _lastAccuracy = 0.0;
    }
  }

  Future<void> _diagnoseListeningErrors() async {
    final currentSentence = _exercise.sentences[_currentIndex];
    final userText = _inputController.text.trim();
    if (_isDiagnosing) return;

    if (_currentSentenceDiagnostic != null) {
      _showAiEarDiagnosticModal(_currentSentenceDiagnostic!);
      return;
    }

    setState(() => _isDiagnosing = true);
    try {
      final diag = await _aiService.evaluateListeningDiagnostic(
        targetText: currentSentence.targetText,
        userTranscription:
            userText.isEmpty ? '(Chưa nghe kịp/Để trống)' : userText,
        topicTitle: _exercise.title,
      );
      if (!mounted) return;
      setState(() {
        _currentSentenceDiagnostic = diag;
        _isDiagnosing = false;
      });
      _showAiEarDiagnosticModal(diag);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isDiagnosing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AiException.messageFor(e)),
          backgroundColor: const Color(0xFFEF4444),
        ),
      );
    }
  }

  void _showAiEarDiagnosticModal(ListeningDiagnosticResult diagnostic) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          height: MediaQuery.of(ctx).size.height * 0.82,
          decoration: BoxDecoration(
            color: AppColors.of(context).surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              // Modal Header
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  border: Border(
                      bottom: BorderSide(
                          color: AppColors.of(context).outlineVariant)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.of(context).primaryContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.auto_awesome_rounded,
                          color: AppColors.of(context).primary,
                          size: AppDimensions.iconSmall),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'AI Chẩn Đoán Lỗi Nghe',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium!
                                .copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.of(context).onSurface),
                          ),
                          Text(
                            'Phân tích hiện tượng thính giác & nối âm Cambridge',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall!
                                .copyWith(
                                    color:
                                        AppColors.of(context).onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded,
                          color: AppColors.of(context).onSurfaceVariant),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
              ),
              // Body
              Expanded(
                child: ListView(
                  padding: EdgeInsets.all(
                      AppSpace.pagePadding(MediaQuery.sizeOf(context).width)),
                  children: [
                    // Nguyên nhân không nghe được
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.of(context).surfaceContainerLow,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: AppColors.of(context).outline, width: 1.5),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            runSpacing: AppSpace.s8,
                            children: [
                              Icon(Icons.hearing_rounded,
                                  size: AppDimensions.iconSmall,
                                  color: AppColors.of(context).primary),
                              const SizedBox(width: 6),
                              Text(
                                'Tại sao tai bạn nghe nhầm hoặc bị lướt qua?',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall!
                                    .copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.of(context).onSurface),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpace.s8),
                          Text(
                            diagnostic.diagnosticReason,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium!
                                .copyWith(
                                    height: 1.45,
                                    color: AppColors.of(context).onSurface),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Hiện tượng ngữ âm & từ vựng bẫy tai
                    if (diagnostic.phoneticBreakdown.isNotEmpty) ...[
                      Text(
                        'Từ vựng & Hiện tượng ngữ âm cản trở tai nghe:',
                        style: Theme.of(context).textTheme.titleSmall!.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.of(context).onSurface),
                      ),
                      const SizedBox(height: AppSpace.s8),
                      ...diagnostic.phoneticBreakdown.map((item) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.of(context).surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                                color: AppColors.of(context).outline,
                                width: 1.5),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                runSpacing: AppSpace.s8,
                                children: [
                                  Text(
                                    item.word,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall!
                                        .copyWith(
                                            fontWeight: FontWeight.bold,
                                            color: AppColors.of(context)
                                                .onSurface),
                                  ),
                                  if (item.ipa.isNotEmpty) ...[
                                    const SizedBox(width: AppSpace.s8),
                                    Text(
                                      '/${item.ipa}/',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium!
                                          .copyWith(
                                              fontStyle: FontStyle.italic,
                                              color: AppColors.of(context)
                                                  .onSurfaceVariant),
                                    ),
                                  ],
                                  if (item.auditoryPhenomenon.isNotEmpty)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: AppColors.of(context)
                                            .primaryContainer,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        item.auditoryPhenomenon,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelMedium!
                                            .copyWith(
                                                fontWeight: FontWeight.bold,
                                                color: AppColors.of(context)
                                                    .primary),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                item.explanation,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium!
                                    .copyWith(
                                        color: AppColors.of(context)
                                            .onSurfaceVariant),
                              ),
                            ],
                          ),
                        );
                      }),
                      const SizedBox(height: 10),
                    ],

                    // Bí quyết luyện tai (Ear-training Tips)
                    if (diagnostic.earTrainingTips.isNotEmpty) ...[
                      Text(
                        'Bí quyết luyện tai cho lần nghe tới:',
                        style: Theme.of(context).textTheme.titleSmall!.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.of(context).onSurface),
                      ),
                      const SizedBox(height: AppSpace.s8),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFECFDF5),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFA7F3D0)),
                        ),
                        child: Column(
                          children: diagnostic.earTrainingTips.map((tip) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(Icons.check_circle_outline_rounded,
                                      size: AppDimensions.iconExtraSmall,
                                      color: Color(0xFF059669)),
                                  const SizedBox(width: AppSpace.s8),
                                  Expanded(
                                    child: Text(tip,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium!
                                            .copyWith(
                                                color:
                                                    const Color(0xFF065F46))),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // Lời động viên
                    if (diagnostic.encouragement.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFFDE68A)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.emoji_events_rounded,
                                size: AppDimensions.iconSmall,
                                color: Color(0xFFD97706)),
                            const SizedBox(width: AppSpace.s8),
                            Expanded(
                              child: Text(
                                diagnostic.encouragement,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium!
                                    .copyWith(
                                        fontStyle: FontStyle.italic,
                                        color: const Color(0xFF92400E)),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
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

  void _practiceIncorrectSentences() {
    final incorrect = <DictationSentence>[];
    for (int i = 0; i < _exercise.sentences.length; i++) {
      final s = _exercise.sentences[i];
      final ans = _userAnswers[i] ?? '';
      if (!s.isAccurate(ans)) {
        incorrect.add(s);
      }
    }
    if (incorrect.isEmpty) return;
    final reviewEx = DictationExercise(
      id: '${_exercise.id}_review',
      title: '${_exercise.title} (Luyện câu sai)',
      bandLevel: _exercise.bandLevel,
      sourceTopic: _exercise.sourceTopic,
      category: _exercise.category,
      description: 'Luyện lại ${incorrect.length} câu chưa đạt 100%',
      durationMinutes: ((incorrect.length / _exercise.sentences.length) *
              _exercise.durationMinutes)
          .ceil()
          .clamp(1, 15),
      sentences: incorrect,
    );
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => ListeningDictationScreen(exercise: reviewEx),
      ),
    );
  }

  void _showFinishConfirmation() {
    _stopAllAudio();
    final completedCount = _completedMap.length;
    final total = _exercise.sentences.length;

    showDialog(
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
              setState(() => _isFinished = true);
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
    );
  }

  void _resetExercise() {
    setState(() {
      _currentIndex = 0;
      _isChecked = false;
      _isRevealed = false;
      _showHint = false;
      _lastAccuracy = 0.0;
      _isFinished = false;
      _inputController.clear();
      _userAnswers.clear();
      _completedMap.clear();
    });
    _playCurrentSentence(isSlow: false);
    _unfocus();
  }

  @override
  Widget build(BuildContext context) {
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

    final currentSentence = _exercise.sentences[_currentIndex];
    final totalSentences = _exercise.sentences.length;
    final completedCount = _completedMap.length;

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
                    final isDone = _completedMap[idx] == true;

                    Color bg = AppColors.of(context).surfaceContainerHigh;
                    Color text = AppColors.of(context).onSurfaceVariant;
                    Border? border;

                    if (isCurrent) {
                      bg = AppColors.of(context).primary;
                      text = Colors.white;
                    } else if (isDone) {
                      bg = const Color(0xFFDCFCE7);
                      text = const Color(0xFF15803D);
                      border = Border.all(color: const Color(0xFF86EFAC));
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
                                const Padding(
                                  padding: EdgeInsets.only(right: 4),
                                  child: Icon(Icons.check,
                                      size: AppDimensions.iconExtraSmall,
                                      color: Color(0xFF16A34A)),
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
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: (_currentIndex + 1) / totalSentences,
                        minHeight: 4,
                        backgroundColor: AppColors.of(context).outlineVariant,
                        valueColor: AlwaysStoppedAnimation(
                            AppColors.of(context).primary),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Đã làm: $completedCount/$totalSentences',
                    style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        color: AppColors.of(context).onSurfaceVariant,
                        fontWeight: FontWeight.w500),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.s12),

              // 2. Audio Card with Controls (Safe responsive layout)
              Container(
                padding:
                    const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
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
                  children: [
                    // Play button
                    GestureDetector(
                      onTap: () => _playCurrentSentence(isSlow: false),
                      child: Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              AppColors.of(context).primary,
                              const Color(0xFF3B82F6)
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(29),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.of(context)
                                  .primary
                                  .withValues(alpha: 0.35),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Icon(
                          _isPlaying
                              ? Icons.volume_up_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: AppDimensions.iconExtraLarge,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.s8),
                    Text(
                      'Chạm nút để nghe câu phát âm',
                      style: Theme.of(context).textTheme.bodySmall!.copyWith(
                          color: AppColors.of(context).onSurfaceVariant),
                    ),
                    const SizedBox(height: AppSpace.s12),

                    // Helper Controls Row (Flexible to prevent any overflow)
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () =>
                                _playCurrentSentence(isSlow: false),
                            icon: Icon(Icons.replay_rounded,
                                size: AppDimensions.iconExtraSmall,
                                color: AppColors.of(context).primary),
                            label: Text('Nghe 1.0x',
                                style: Theme.of(context).textTheme.bodySmall!),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.of(context).primary,
                              side: BorderSide(
                                  color: AppColors.of(context).outline),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 4, vertical: 6),
                              shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.button)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _playCurrentSentence(isSlow: true),
                            icon: Icon(Icons.slow_motion_video_rounded,
                                size: AppDimensions.iconExtraSmall,
                                color: AppColors.of(context).primary),
                            label: Text('Chậm 0.75x',
                                style: Theme.of(context).textTheme.bodySmall!),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.of(context).primary,
                              side: BorderSide(
                                  color: AppColors.of(context).outline),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 4, vertical: 6),
                              shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.button)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () =>
                                setState(() => _showHint = !_showHint),
                            icon: Icon(
                              _showHint
                                  ? Icons.visibility_off_outlined
                                  : Icons.lightbulb_outline_rounded,
                              size: AppDimensions.iconExtraSmall,
                              color: const Color(0xFFD97706),
                            ),
                            label: Text(_showHint ? 'Ẩn gợi ý' : 'Gợi ý',
                                style: Theme.of(context).textTheme.bodySmall!),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFD97706),
                              side: const BorderSide(color: Color(0xFFFDE68A)),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 4, vertical: 6),
                              shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.button)),
                            ),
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
                            horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          currentSentence.hint,
                          style:
                              Theme.of(context).textTheme.labelMedium!.copyWith(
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
                      onPressed: _currentIndex > 0 ? _prevSentence : null,
                      icon: const Icon(AppIcons.back,
                          size: AppDimensions.navigationIcon),
                      label: const Text('Trước'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.of(context).onSurfaceVariant,
                        side: BorderSide(
                            color: AppColors.of(context).outlineVariant),
                        padding: const EdgeInsets.symmetric(
                            vertical: 8, horizontal: 4),
                        shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.button)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _revealAnswer,
                      icon: const Icon(Icons.visibility_rounded,
                          size: AppDimensions.iconExtraSmall,
                          color: Color(0xFF0284C7)),
                      label: Text('Đáp án',
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium!
                              .copyWith(color: const Color(0xFF0284C7))),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFFBAE6FD)),
                        padding: const EdgeInsets.symmetric(
                            vertical: 8, horizontal: 4),
                        shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.button)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _currentIndex < totalSentences - 1
                          ? _nextSentence
                          : _showFinishConfirmation,
                      icon: _currentIndex < totalSentences - 1
                          ? null
                          : const Icon(Icons.check_circle_outline_rounded,
                              size: AppDimensions.iconExtraSmall),
                      label: Text(_currentIndex < totalSentences - 1
                          ? 'Sau'
                          : 'Hoàn tất'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.of(context).primary,
                        side: BorderSide(color: AppColors.of(context).outline),
                        padding: const EdgeInsets.symmetric(
                            vertical: 8, horizontal: 4),
                        shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.button)),
                      ),
                    ),
                  ),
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
              Container(
                decoration: BoxDecoration(
                  color: AppColors.of(context).surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: _isChecked
                        ? (_lastAccuracy >= 0.70
                            ? const Color(0xFF10B981)
                            : const Color(0xFFF59E0B))
                        : AppColors.of(context).outlineVariant,
                    width: 1.5,
                  ),
                ),
                child: TextField(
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
                    border: InputBorder.none,
                    suffixIcon: _inputController.text.isNotEmpty
                        ? IconButton(
                            icon: Icon(Icons.clear_rounded,
                                size: AppDimensions.iconSmall,
                                color: AppColors.of(context).onSurfaceVariant),
                            onPressed: () {
                              _inputController.clear();
                              setState(() {
                                _isChecked = false;
                                _isRevealed = false;
                              });
                            },
                          )
                        : null,
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // 5. Action Button: Kiểm tra / Làm lại
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: ElevatedButton(
                      onPressed: _inputController.text.trim().isEmpty
                          ? null
                          : _checkAnswer,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.of(context).primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.button)),
                        elevation: 0,
                      ),
                      child: Text('Kiểm tra câu trả lời',
                          style:
                              Theme.of(context).textTheme.titleSmall!.copyWith(
                                    fontWeight: FontWeight.bold,
                                  )),
                    ),
                  ),
                  if (_isChecked || _isRevealed) ...[
                    const SizedBox(width: AppSpace.s8),
                    Expanded(
                      flex: 2,
                      child: OutlinedButton.icon(
                        onPressed: _resetCurrentSentence,
                        icon: const Icon(Icons.replay_rounded,
                            size: AppDimensions.iconExtraSmall),
                        label: Text('Làm lại',
                            style: Theme.of(context).textTheme.bodyMedium!),
                        style: OutlinedButton.styleFrom(
                          foregroundColor:
                              AppColors.of(context).onSurfaceVariant,
                          side: BorderSide(
                              color: AppColors.of(context).outlineVariant),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppRadius.button)),
                        ),
                      ),
                    ),
                  ],
                ],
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
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed:
                            _isDiagnosing ? null : _diagnoseListeningErrors,
                        icon: _isDiagnosing
                            ? SizedBox(
                                width: 14,
                                height: 14,
                                child: CustomLoading(
                                    strokeWidth: 2,
                                    color: AppColors.of(context).primary),
                              )
                            : Icon(Icons.auto_awesome_rounded,
                                size: AppDimensions.iconExtraSmall,
                                color: AppColors.of(context).primary),
                        label: Text(
                          _isDiagnosing
                              ? ''
                              : 'AI giải thích vì sao câu này khó nghe',
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium!
                              .copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.of(context).primary),
                        ),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(double.infinity, 38),
                          side:
                              BorderSide(color: AppColors.of(context).outline),
                          backgroundColor: AppColors.of(context).surface,
                          shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppRadius.button)),
                        ),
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
                    color: _lastAccuracy >= 0.70
                        ? const Color(0xFFECFDF5)
                        : const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _lastAccuracy >= 0.70
                          ? const Color(0xFFA7F3D0)
                          : const Color(0xFFFDE68A),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        runSpacing: AppSpace.s8,
                        children: [
                          Icon(
                            _lastAccuracy >= 0.70
                                ? Icons.check_circle_rounded
                                : Icons.info_rounded,
                            size: AppDimensions.iconSmall,
                            color: _lastAccuracy >= 0.70
                                ? const Color(0xFF059669)
                                : const Color(0xFFD97706),
                          ),
                          const SizedBox(width: AppSpace.s8),
                          Text(
                            'Độ chính xác: ${(_lastAccuracy * 100).toInt()}%',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall!
                                .copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: _lastAccuracy >= 0.70
                                      ? const Color(0xFF065F46)
                                      : const Color(0xFF92400E),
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
                OutlinedButton.icon(
                  onPressed: _isDiagnosing ? null : _diagnoseListeningErrors,
                  icon: _isDiagnosing
                      ? SizedBox(
                          width: 14,
                          height: 14,
                          child: CustomLoading(
                              strokeWidth: 2,
                              color: AppColors.of(context).primary),
                        )
                      : Icon(Icons.auto_awesome_rounded,
                          size: AppDimensions.iconExtraSmall,
                          color: AppColors.of(context).primary),
                  label: Text(
                    _isDiagnosing
                        ? ''
                        : (_currentSentenceDiagnostic != null
                            ? 'Xem lại phân tích lỗi nghe (AI)'
                            : 'AI Chẩn đoán lỗi nghe 🤖'),
                    style: Theme.of(context).textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).primary),
                  ),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 42),
                    side: BorderSide(color: AppColors.of(context).outline),
                    backgroundColor: AppColors.of(context).primaryContainer,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.button)),
                  ),
                ),
                const SizedBox(height: 10),
                ElevatedButton(
                  onPressed: _nextSentence,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 44),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.button)),
                    elevation: 0,
                  ),
                  child: Text(
                    _currentIndex < totalSentences - 1
                        ? 'Câu tiếp theo'
                        : 'Hoàn thành bài tập',
                    style: Theme.of(context).textTheme.titleSmall!.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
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
    final done = _completedMap.length;

    // Calculate accuracy and counts
    int perfectCount = 0;
    double totalAccuracy = 0.0;

    for (int i = 0; i < total; i++) {
      final s = _exercise.sentences[i];
      final ans = _userAnswers[i] ?? '';
      final acc = s.calculateAccuracy(ans);
      totalAccuracy += acc;

      if (s.isAccurate(ans)) {
        perfectCount++;
      }
    }

    final avgAccuracy = total > 0 ? (totalAccuracy / total * 100).toInt() : 0;
    final nextExercise = _getNextExercise();
    final hasErrorsToReview = (total - perfectCount) > 0;

    String feedbackBadge = 'Cần luyện tập thêm';
    Color feedbackColor = const Color(0xFFD97706);
    if (avgAccuracy >= 85) {
      feedbackBadge = 'Xuất sắc! Phản xạ rất tốt 🔥';
      feedbackColor = const Color(0xFF059669);
    } else if (avgAccuracy >= 65) {
      feedbackBadge = 'Khá tốt! Cần chú ý âm nối 👏';
      feedbackColor = AppColors.of(context).primary;
    }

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
                  'Hoàn Thành Bài Tập!',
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
                        title: 'Độ chính xác',
                        value: '$avgAccuracy%',
                        color: avgAccuracy >= 75
                            ? const Color(0xFF059669)
                            : const Color(0xFFD97706),
                      ),
                    ),
                    const SizedBox(width: AppSpace.s8),
                    Expanded(
                      child: _buildResultStatBox(
                        title: 'Đã hoàn thành',
                        value: '$done/$total',
                        color: AppColors.of(context).primary,
                      ),
                    ),
                    const SizedBox(width: AppSpace.s8),
                    Expanded(
                      child: _buildResultStatBox(
                        title: 'Đúng 100%',
                        value: '$perfectCount câu',
                        color: const Color(0xFF059669),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.s16),

          // 2. Action Buttons Section
          if (hasErrorsToReview) ...[
            ElevatedButton.icon(
              onPressed: _practiceIncorrectSentences,
              icon: const Icon(Icons.fitness_center_rounded,
                  size: AppDimensions.iconSmall),
              label: Text(
                'Luyện lại ${total - perfectCount} câu chưa đạt 100% 🎯',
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
                  onPressed: _resetExercise,
                  icon: const Icon(Icons.replay_rounded,
                      size: AppDimensions.iconExtraSmall),
                  label: const Text('Làm lại từ đầu'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.of(context).onSurfaceVariant,
                    side:
                        BorderSide(color: AppColors.of(context).outlineVariant),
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
                    side:
                        BorderSide(color: AppColors.of(context).outlineVariant),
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
            final ans = _userAnswers[idx] ?? '';
            final isAccurate = s.isAccurate(ans);
            final acc = s.calculateAccuracy(ans);
            final pct = (acc * 100).toInt();

            Color badgeColor = const Color(0xFF10B981);
            if (!isAccurate) {
              badgeColor = acc >= 0.5
                  ? const Color(0xFFF59E0B)
                  : const Color(0xFFEF4444);
            }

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
                          'Câu ${idx + 1} • $pct%',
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
                  if (ans.isNotEmpty && !isAccurate) ...[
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
