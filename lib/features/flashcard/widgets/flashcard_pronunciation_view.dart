import '../../ai_tutor/services/ai_error.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:record/record.dart';
import 'package:audioplayers/audioplayers.dart';
import '../../../core/storage/scoped_temporary_files.dart';
import '../../../app/theme.dart';
import '../../../models/edu_word.dart';
import '../../ai_tutor/services/gemini_ai_tutor_service.dart';
import '../../skills/speaking/models/speaking_shadowing_model.dart';

/// Giao diện chế độ Luyện phát âm AI (Pronunciation Mode)
/// Hỗ trợ nghe phát âm chuẩn, thu âm qua mic và chấm điểm IPA real-time bằng Gemini AI
class FlashcardPronunciationView extends StatefulWidget {
  final EduWord word;
  final ValueChanged<bool> onAnswer;
  final VoidCallback onSpeak;

  const FlashcardPronunciationView({
    super.key,
    required this.word,
    required this.onAnswer,
    required this.onSpeak,
  });

  @override
  State<FlashcardPronunciationView> createState() =>
      _FlashcardPronunciationViewState();
}

class _FlashcardPronunciationViewState extends State<FlashcardPronunciationView>
    with SingleTickerProviderStateMixin {
  final GeminiAiTutorService _aiService = GeminiAiTutorService();
  final ScopedTemporaryFiles _privateMedia = ScopedTemporaryFiles();
  final AudioRecorder _audioRecorder = AudioRecorder();
  final AudioPlayer _audioPlayer = AudioPlayer();

  bool _isRecording = false;
  bool _isAnalyzing = false;
  bool _isPlayingUser = false;
  String? _recordedFilePath;
  int _recordSeconds = 0;
  Timer? _recordTimer;
  Timer? _autoStopTimer;

  ShadowingEvaluationResult? _evaluationResult;
  bool _submitted = false;

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.18).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _audioPlayer.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
      if (state == PlayerState.completed || state == PlayerState.stopped) {
        setState(() => _isPlayingUser = false);
      } else if (state == PlayerState.playing) {
        setState(() => _isPlayingUser = true);
      }
    });

    // Phát âm mẫu ban đầu cho người học nghe
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onSpeak();
    });
  }

  @override
  void didUpdateWidget(covariant FlashcardPronunciationView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.word.id != widget.word.id) {
      _resetState();
      widget.onSpeak();
    }
  }

  void _resetState() {
    _recordTimer?.cancel();
    _autoStopTimer?.cancel();
    _pulseController.stop();
    _pulseController.reset();
    try {
      _audioPlayer.stop();
      _audioRecorder.stop();
    } catch (_) {}

    setState(() {
      _isRecording = false;
      _isAnalyzing = false;
      _isPlayingUser = false;
      _recordedFilePath = null;
      _recordSeconds = 0;
      _evaluationResult = null;
      _submitted = false;
    });
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _autoStopTimer?.cancel();
    _pulseController.dispose();
    try {
      _audioPlayer.stop();
      _audioPlayer.dispose();
      _audioRecorder.dispose();
    } catch (_) {}
    super.dispose();
  }

  Future<void> _startRecording() async {
    final isTest = Platform.environment.containsKey('FLUTTER_TEST');
    if (isTest) {
      _pulseController.repeat(reverse: true);
      setState(() {
        _isRecording = true;
        _isAnalyzing = false;
        _recordSeconds = 0;
        _recordedFilePath = null;
        _evaluationResult = null;
      });
      return;
    }

    try {
      await _audioPlayer.stop();

      bool hasPermission = false;
      try {
        hasPermission = await _audioRecorder.hasPermission();
      } catch (_) {
        hasPermission = false;
      }

      if (!hasPermission) {
        if (!mounted) return;
        _showPermissionDialog();
        return;
      }

      final tempDir = await _privateMedia.directory();
      if (!mounted) return;
      final path =
          '${tempDir.path}/flashcard_pronun_${widget.word.id}_${DateTime.now().millisecondsSinceEpoch}.m4a';

      await _audioRecorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: path,
      );
      if (!mounted || !_privateMedia.lease.isCurrent) {
        await _audioRecorder.stop();
        return;
      }

      _pulseController.repeat(reverse: true);

      setState(() {
        _isRecording = true;
        _isAnalyzing = false;
        _recordSeconds = 0;
        _recordedFilePath = path;
        _evaluationResult = null;
      });

      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _recordSeconds++);
      });

      // Tự động dừng sau 12 giây
      _autoStopTimer?.cancel();
      _autoStopTimer = Timer(const Duration(seconds: 12), () {
        if (mounted && _isRecording) {
          _stopRecording();
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() => _isRecording = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(AiException.messageFor(
                const AiException(AiErrorCode.insufficientContext)))));
      }
    }
  }

  Future<void> _stopRecording() async {
    _recordTimer?.cancel();
    _autoStopTimer?.cancel();
    _pulseController.stop();
    _pulseController.reset();

    final sentence = ShadowingSentence(
      id: widget.word.id.toString(),
      englishText: widget.word.title,
      vietnameseTranslation: widget.word.viword,
      phonetic: widget.word.transcription,
      stressWords: [widget.word.title],
    );

    String? path;
    try {
      path = await _audioRecorder.stop();
    } catch (_) {}
    final recordedPath = path ?? _recordedFilePath;
    setState(() {
      _isRecording = false;
      _isAnalyzing = true;
      _recordedFilePath = recordedPath;
      _evaluationResult = null;
    });
    try {
      if (recordedPath == null) {
        throw const AiException(AiErrorCode.insufficientContext);
      }
      final result = await _aiService.evaluateShadowingAudio(
          audioFilePath: recordedPath,
          sentence: sentence,
          durationSeconds: _recordSeconds);
      if (mounted) setState(() => _evaluationResult = result);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AiException.messageFor(error))));
      }
    } finally {
      if (mounted) setState(() => _isAnalyzing = false);
    }
  }

  Future<void> _playRecordedAudio() async {
    if (_recordedFilePath == null) return;
    try {
      if (_isPlayingUser) {
        await _audioPlayer.stop();
        setState(() => _isPlayingUser = false);
      } else {
        await _audioPlayer.play(DeviceFileSource(_recordedFilePath!));
        setState(() => _isPlayingUser = true);
      }
    } catch (_) {
      if (mounted) setState(() => _isPlayingUser = false);
    }
  }

  void _showPermissionDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.hero)),
        title: Wrap(
          runSpacing: AppSpace.s8,
          children: [
            const Icon(Icons.mic_off_rounded,
                color: Color(0xFFEF4444), size: AppDimensions.iconMedium),
            const SizedBox(width: AppSpace.s8),
            Text('Cần Quyền Microphone',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium!
                    .copyWith(fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          'Vui lòng cấp quyền Microphone để StudyDeck AI thu và chấm điểm phát âm của bạn.',
          style: Theme.of(context).textTheme.bodyMedium!.copyWith(height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Đóng'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              _startRecording();
            },
            child: const Text('Thử lại'),
          ),
        ],
      ),
    );
  }

  void _confirmResult(bool passed) {
    if (_submitted) return;
    setState(() => _submitted = true);
    widget.onAnswer(passed);
  }

  @override
  Widget build(BuildContext context) {
    final word = widget.word;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd), // 12px
        border: Border.all(color: AppColors.of(context).outlineVariant),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // 1. Header: Tag Chế độ + Nút nghe mẫu
          Wrap(
            runSpacing: AppSpace.s8,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFE11D48).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                ),
                child: Wrap(
                  runSpacing: AppSpace.s8,
                  children: [
                    const Icon(Icons.mic_rounded,
                        size: AppDimensions.iconExtraSmall,
                        color: Color(0xFFE11D48)),
                    const SizedBox(width: 5),
                    Text(
                      'Luyện phát âm AI',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFFE11D48),
                          ),
                    ),
                  ],
                ),
              ),
              InkWell(
                onTap: widget.onSpeak,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color:
                        AppColors.of(context).primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(AppRadius.card),
                  ),
                  child: Wrap(
                    runSpacing: AppSpace.s8,
                    children: [
                      Icon(Icons.volume_up_rounded,
                          size: AppDimensions.iconExtraSmall,
                          color: AppColors.of(context).primary),
                      const SizedBox(width: AppSpace.s4),
                      Text(
                        'Nghe mẫu',
                        style:
                            Theme.of(context).textTheme.labelMedium!.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.of(context).primary,
                                ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: AppSpace.s16),

          // 2. Từ vựng & Phiên âm IPA
          Text(
            word.title,
            style: Theme.of(context).textTheme.headlineLarge!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.of(context).onSurface,
                  letterSpacing: -0.5,
                ),
          ),
          if (word.transcription.isNotEmpty) ...[
            const SizedBox(height: AppSpace.s4),
            Text(
              word.transcription,
              style: Theme.of(context).textTheme.titleMedium!.copyWith(
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFFE11D48),
                  ),
            ),
          ],
          const SizedBox(height: AppSpace.s4),
          Text(
            word.displayMeaning,
            style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                  color: AppColors.of(context).onSurfaceVariant,
                ),
          ),

          const SizedBox(height: 18),

          // 3. Khu vực tương tác Micro / Đánh giá
          Expanded(
            child: Center(
              child: _buildInteractionArea(),
            ),
          ),

          const SizedBox(height: AppSpace.s12),

          // 4. Các nút thao tác kết quả (khi đã có đánh giá)
          if (_evaluationResult != null && !_isRecording && !_isAnalyzing) ...[
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      setState(() {
                        _evaluationResult = null;
                        _recordedFilePath = null;
                        _submitted = false;
                      });
                    },
                    icon: const Icon(Icons.refresh_rounded,
                        size: AppDimensions.iconSmall),
                    label: const Text('Nói lại'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.of(context).onSurface,
                      side: BorderSide(
                          color: AppColors.of(context).outlineVariant),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.button),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _submitted
                        ? null
                        : () {
                            final score = _evaluationResult!.accuracyScore;
                            _confirmResult(score >= 60.0);
                          },
                    icon: const Icon(Icons.arrow_forward_rounded,
                        size: AppDimensions.iconSmall),
                    label: const Text('Tiếp tục'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.of(context).primary,
                      foregroundColor: AppColors.of(context).surface,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.button),
                      ),
                      elevation: 0,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInteractionArea() {
    // A. Đang phân tích bằng AI
    if (_isAnalyzing) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(
            strokeWidth: 3,
            color: Color(0xFFE11D48),
          ),
          const SizedBox(height: 14),
          Text(
            'AI đang phân tích ngữ âm & IPA...',
            style: Theme.of(context).textTheme.titleSmall!.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppColors.of(context).onSurface,
                ),
          ),
          const SizedBox(height: AppSpace.s4),
          Text(
            'Vui lòng chờ trong giây lát',
            style: Theme.of(context)
                .textTheme
                .bodySmall!
                .copyWith(color: AppColors.of(context).onSurfaceVariant),
          ),
        ],
      );
    }

    // B. Đã có kết quả phân tích
    if (_evaluationResult != null) {
      final res = _evaluationResult!;
      final score = res.accuracyScore;
      final isGreat = score >= 80;
      final isGood = score >= 60 && score < 80;

      final Color scoreColor = isGreat
          ? const Color(0xFF10B981)
          : (isGood ? const Color(0xFFF59E0B) : const Color(0xFFEF4444));

      return SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Điểm số lớn
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: scoreColor.withValues(alpha: 0.1),
                shape: BoxShape.circle,
                border: Border.all(color: scoreColor, width: 2.5),
              ),
              alignment: Alignment.center,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '${score.round()}%',
                    style: Theme.of(context).textTheme.titleLarge!.copyWith(
                          fontWeight: FontWeight.bold,
                          color: scoreColor,
                        ),
                  ),
                  Text(
                    isGreat ? 'Tốt' : (isGood ? 'Khá' : 'Thử lại'),
                    style: Theme.of(context).textTheme.labelMedium!.copyWith(
                          fontWeight: FontWeight.w600,
                          color: scoreColor,
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.s12),

            // Nhận xét AI
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.backgroundOf(context),
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                border: Border.all(color: AppColors.of(context).outlineVariant),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isGreat
                            ? Icons.check_circle_rounded
                            : Icons.info_outline_rounded,
                        size: AppDimensions.iconExtraSmall,
                        color: scoreColor,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          res.aiFeedback,
                          textAlign: TextAlign.center,
                          style:
                              Theme.of(context).textTheme.titleSmall!.copyWith(
                                    fontWeight: FontWeight.w500,
                                    color: AppColors.of(context).onSurface,
                                  ),
                        ),
                      ),
                    ],
                  ),
                  if (res.wordFeedbacks.isNotEmpty &&
                      res.wordFeedbacks.first.tip != null &&
                      res.wordFeedbacks.first.tip!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      '💡 Mẹo: ${res.wordFeedbacks.first.tip}',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall!.copyWith(
                            color: AppColors.of(context).onSurfaceVariant,
                          ),
                    ),
                  ],
                ],
              ),
            ),

            if (_recordedFilePath != null) ...[
              const SizedBox(height: AppSpace.s8),
              TextButton.icon(
                onPressed: _playRecordedAudio,
                icon: Icon(
                  _isPlayingUser
                      ? Icons.pause_circle_rounded
                      : Icons.play_circle_rounded,
                  size: AppDimensions.iconSmall,
                  color: AppColors.of(context).primary,
                ),
                label: Text(
                  _isPlayingUser
                      ? 'Đang phát bản thu...'
                      : 'Nghe lại giọng của bạn',
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.of(context).primary,
                      ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    // C. Trạng thái Sẵn sàng / Đang ghi âm
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: _isRecording ? _stopRecording : _startRecording,
          child: AnimatedBuilder(
            animation: _pulseAnimation,
            builder: (context, child) {
              return Transform.scale(
                scale: _isRecording ? _pulseAnimation.value : 1.0,
                child: Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    color: _isRecording
                        ? const Color(0xFFE11D48)
                        : const Color(0xFFE11D48).withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFE11D48),
                      width: _isRecording ? 3 : 2,
                    ),
                    boxShadow: _isRecording
                        ? [
                            BoxShadow(
                              color: const Color(0xFFE11D48)
                                  .withValues(alpha: 0.35),
                              blurRadius: 18,
                              spreadRadius: 4,
                            ),
                          ]
                        : null,
                  ),
                  child: Icon(
                    _isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                    size: 36,
                    color: _isRecording
                        ? AppColors.of(context).surface
                        : const Color(0xFFE11D48),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        Text(
          _isRecording
              ? 'Đang nghe... 00:0${_recordSeconds.clamp(0, 9)} (Chạm để dừng)'
              : 'Chạm micro để phát âm từ này',
          style: Theme.of(context).textTheme.titleSmall!.copyWith(
                fontWeight: FontWeight.w600,
                color: _isRecording
                    ? const Color(0xFFE11D48)
                    : AppColors.of(context).onSurface,
              ),
        ),
        const SizedBox(height: AppSpace.s4),
        Text(
          _isRecording
              ? 'Đọc rõ ràng theo phiên âm'
              : 'Hệ thống AI sẽ phân tích và chấm điểm',
          style: Theme.of(context).textTheme.bodySmall!.copyWith(
                color: AppColors.of(context).onSurfaceVariant,
              ),
        ),
      ],
    );
  }
}
