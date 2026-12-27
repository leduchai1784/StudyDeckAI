import '../../../core/widgets/custom_loading.dart';
import '../../ai_tutor/services/ai_error.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'cefr_browser_recording.dart'
    if (dart.library.js_interop) 'cefr_browser_recording_web.dart';
import 'package:flutter/material.dart';
import 'package:record/record.dart';
import 'package:audioplayers/audioplayers.dart';
import '../../../core/storage/scoped_temporary_files.dart';
import '../../../app/theme.dart';
import '../../../shared/widgets/learn_hub.dart';
import '../../../models/edu_word.dart';
import 'cefr_exercise_controls.dart';
import '../../ai_tutor/services/gemini_ai_tutor_service.dart';
import '../../skills/speaking/models/speaking_shadowing_model.dart';

/// Giao diện chế độ Luyện phát âm AI (Pronunciation Mode)
/// Hỗ trợ nghe phát âm chuẩn, thu âm qua mic và chấm điểm IPA real-time bằng Gemini AI
class FlashcardPronunciationView extends StatefulWidget {
  final EduWord word;
  final ValueChanged<bool> onAnswer;
  final VoidCallback onSpeak;
  final VoidCallback? onAutoSpeak;
  final bool cefrLayout;
  final GeminiAiTutorService? evaluationService;
  @visibleForTesting
  final CefrBrowserRecording Function()? browserRecordingFactory;
  final VoidCallback? onBrowserRecordingReady;

  const FlashcardPronunciationView({
    super.key,
    required this.word,
    required this.onAnswer,
    required this.onSpeak,
    this.onAutoSpeak,
    this.cefrLayout = false,
    this.evaluationService,
    this.browserRecordingFactory,
    this.onBrowserRecordingReady,
  });

  @override
  State<FlashcardPronunciationView> createState() =>
      _FlashcardPronunciationViewState();
}

class _FlashcardPronunciationViewState extends State<FlashcardPronunciationView>
    with SingleTickerProviderStateMixin {
  late final GeminiAiTutorService _aiService =
      widget.evaluationService ?? GeminiAiTutorService();
  bool get _browser => widget.cefrLayout &&
      (kIsWeb || widget.browserRecordingFactory != null);
  CefrBrowserRecording? _attempt;
  VoidCallback? _readyForAttempt;
  String? _cefrWarning;
  bool _cefrStarting = false;
  bool _cefrStopping = false;

  static const _retryRecording =
      'Chưa thu được giọng nói. Kiểm tra micro rồi chạm để ghi lại.';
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
      if (mounted) (widget.onAutoSpeak ?? widget.onSpeak)();
    });
  }

  @override
  void didUpdateWidget(covariant FlashcardPronunciationView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.word.id != widget.word.id) {
      _resetState();
      (widget.onAutoSpeak ?? widget.onSpeak)();
    }
  }

  void _resetState() {
    _attempt?.dispose();
    _attempt = null;
    _readyForAttempt = null;
    _recordTimer?.cancel();
    _autoStopTimer?.cancel();
    _pulseController.stop();
    _pulseController.reset();
    try {
      _audioPlayer.stop();
      if (!_browser) _audioRecorder.stop();
    } catch (_) {}

    setState(() {
      _isRecording = false;
      _isAnalyzing = false;
      _isPlayingUser = false;
      _recordedFilePath = null;
      _recordSeconds = 0;
      _evaluationResult = null;
      _submitted = false;
      _cefrWarning = null;
      _cefrStarting = false;
      _cefrStopping = false;
    });
  }

  @override
  void dispose() {
    _attempt?.dispose();
    _attempt = null;
    _readyForAttempt = null;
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
    if (widget.cefrLayout) {
      if (_cefrStarting || _cefrStopping) return;
      setState(() {
        _cefrStarting = true;
        _cefrWarning = null;
      });
    }
    final wordId = widget.word.id;
    CefrBrowserRecording? startingAttempt;
    final isTest =
        !_browser && Platform.environment.containsKey('FLUTTER_TEST');
    if (isTest && widget.evaluationService == null) {
      _pulseController.repeat(reverse: true);
      setState(() {
        _isRecording = true;
        _isAnalyzing = false;
        _recordSeconds = 0;
        _recordedFilePath = null;
        _evaluationResult = null;
        _cefrStarting = false;
      });
      return;
    }

    try {
      if (!widget.cefrLayout || _isPlayingUser) {
        await _audioPlayer.stop();
      }

      String? path;
      if (_browser) {
        if (!mounted || widget.word.id != wordId) return;
        _attempt?.dispose();
        _recordedFilePath = null;
        final attempt = _attempt =
            (widget.browserRecordingFactory ?? CefrBrowserRecording.new)();
        startingAttempt = attempt;
        _readyForAttempt = widget.onBrowserRecordingReady;
        try {
          await attempt.start();
        } catch (error) {
          if (mounted && _attempt == attempt) {
            setState(() => _cefrWarning = error is UnsupportedError
                ? 'Trình duyệt chưa hỗ trợ ghi âm. Hãy mở trang bằng HTTPS trên trình duyệt hỗ trợ micro.'
                : 'Không thể mở micro. Kiểm tra thiết bị và quyền dùng micro rồi thử lại.');
          }
          return;
        }
        if (!mounted || _attempt != attempt || !_privateMedia.lease.isCurrent) {
          attempt.dispose();
          return;
        }
      } else {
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
        if (!mounted || (widget.cefrLayout && widget.word.id != wordId)) return;
        path =
            '${tempDir.path}/flashcard_pronun_${widget.word.id}_${DateTime.now().millisecondsSinceEpoch}.m4a';

        await _audioRecorder.start(
          const RecordConfig(encoder: AudioEncoder.aacLc),
          path: path,
        );
        if (!mounted ||
            !_privateMedia.lease.isCurrent ||
            (widget.cefrLayout && widget.word.id != wordId)) {
          await _audioRecorder.stop();
          return;
        }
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
        setState(() {
          _isRecording = false;
          if (widget.cefrLayout) _cefrWarning = _retryRecording;
        });
        if (!widget.cefrLayout) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(AiException.messageFor(
                  const AiException(AiErrorCode.insufficientContext)))));
        }
      }
    } finally {
      if (mounted &&
          widget.cefrLayout &&
          widget.word.id == wordId &&
          (!_browser || _attempt == startingAttempt)) {
        setState(() => _cefrStarting = false);
      }
    }
  }

  Future<void> _stopRecording() async {
    if (widget.cefrLayout) {
      if (_cefrStopping) return;
      setState(() => _cefrStopping = true);
    }
    final wordId = widget.word.id;
    final attempt = _attempt;
    final readyForAttempt = _readyForAttempt;
    bool isCurrent() =>
        mounted &&
        _attempt == attempt &&
        (!widget.cefrLayout ||
            (widget.word.id == wordId && _privateMedia.lease.isCurrent));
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
      path = _browser ? await _attempt?.stop() : await _audioRecorder.stop();
    } catch (_) {}
    if (!isCurrent()) return;
    final recordedPath = _browser
        ? (path != null && path.trim().isNotEmpty ? path : null)
        : widget.cefrLayout
            ? path
            : path ?? _recordedFilePath;
    setState(() {
      _isRecording = false;
      _isAnalyzing = true;
      _recordedFilePath = recordedPath;
      _evaluationResult = null;
    });
    try {
      if (_browser) {
        setState(() => _cefrWarning = recordedPath == null
            ? _retryRecording
            : 'Đã thu xong. Bạn có thể nghe lại hoặc chạm micro để thu mới.');
        if (recordedPath != null && isCurrent()) readyForAttempt?.call();
        return;
      }
      if (widget.cefrLayout) {
        final file = recordedPath == null ? null : File(recordedPath);
        if (file == null || !await file.exists() || await file.length() == 0) {
          if (isCurrent()) setState(() => _cefrWarning = _retryRecording);
          return;
        }
        if (!isCurrent()) return;
      } else if (recordedPath == null) {
        throw const AiException(AiErrorCode.insufficientContext);
      }
      final result = await _aiService.evaluateShadowingAudio(
          audioFilePath: recordedPath!,
          sentence: sentence,
          durationSeconds: _recordSeconds);
      if (!isCurrent()) return;
      setState(() {
        if (widget.cefrLayout && result.noSpeechDetected) {
          _cefrWarning = _retryRecording;
        } else {
          _evaluationResult = result;
        }
      });
    } catch (error) {
      if (mounted && isCurrent()) {
        if (widget.cefrLayout) {
          setState(() => _cefrWarning = AiException.messageFor(error));
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(AiException.messageFor(error))));
        }
      }
    } finally {
      if (isCurrent()) {
        setState(() {
          _isAnalyzing = false;
          _cefrStopping = false;
        });
      }
    }
  }

  Future<void> _playRecordedAudio() async {
    final attempt = _attempt;
    bool isCurrent() =>
        mounted &&
        (!_browser || (_attempt == attempt && _privateMedia.lease.isCurrent));
    if (_recordedFilePath == null || !isCurrent()) return;
    try {
      if (_isPlayingUser) {
        await _audioPlayer.stop();
        if (!isCurrent()) return;
        setState(() => _isPlayingUser = false);
      } else {
        await _audioPlayer.play(_browser
            ? UrlSource(_recordedFilePath!)
            : DeviceFileSource(_recordedFilePath!));
        if (!isCurrent()) return;
        setState(() => _isPlayingUser = true);
      }
    } catch (_) {
      if (isCurrent()) {
        setState(() {
          _isPlayingUser = false;
          if (_browser) {
            _cefrWarning = 'Không thể phát bản thu. Hãy thử ghi lại.';
          }
        });
      }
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

  Widget _cefrHeader(BuildContext context) {
    final label = Theme.of(context)
        .textTheme
        .labelMedium
        ?.copyWith(fontWeight: FontWeight.w700, color: LearnHub.ink);
    return CefrExerciseHeader(
      enabled: true,
      children: [
        DecoratedBox(
          decoration: LearnHub.surface(context,
              color: LearnHub.peach, radius: AppTheme.radiusSm, depth: 0),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Text(_browser ? 'Tự luyện' : 'Phát âm AI', style: label),
          ),
        ),
        CefrSpeakerButton(onPressed: widget.onSpeak, tooltip: 'Nghe mẫu'),
      ],
    );
  }

  String _cefrDisplayText(String text) {
    if (!widget.cefrLayout || text.isEmpty) return text;
    final first = text.characters.first;
    return first.toUpperCase() + text.substring(first.length);
  }

  @override
  Widget build(BuildContext context) {
    final word = widget.word;
    final showCefrResult = widget.cefrLayout &&
        _evaluationResult != null &&
        !_isRecording &&
        !_isAnalyzing;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd), // 12px
        border: Border.all(color: AppColors.of(context).outline, width: 1.5),
        boxShadow: const [
          AppColors.cardShadow,
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: _browser ? _buildWebPracticeContent(context, word) : Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // 1. Header: Tag Chế độ + Nút nghe mẫu
          if (widget.cefrLayout)
            _cefrHeader(context)
          else
            Wrap(
              runSpacing: AppSpace.s8,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _roseInk(context).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                  ),
                  child: Wrap(
                    runSpacing: AppSpace.s8,
                    children: [
                      Icon(Icons.mic_rounded,
                          size: AppDimensions.iconExtraSmall,
                          color: _roseInk(context)),
                      const SizedBox(width: 5),
                      Text(
                        'Luyện phát âm AI',
                        style:
                            Theme.of(context).textTheme.labelMedium!.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: _roseInk(context),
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
            _cefrDisplayText(word.title),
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
                    color: _roseInk(context),
                  ),
            ),
          ],
          const SizedBox(height: AppSpace.s4),
          Text(
            _cefrDisplayText(word.displayMeaning),
            style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                  color: AppColors.of(context).onSurfaceVariant,
                ),
          ),

          SizedBox(height: showCefrResult ? 24 : 18),

          // 3. Khu vực tương tác Micro / Đánh giá
          Expanded(
            child: Align(
              alignment:
                  showCefrResult ? Alignment.topCenter : Alignment.center,
              child: _cefrWarning == null
                  ? _buildInteractionArea()
                  : SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildInteractionArea(),
                          if (_browser && _recordedFilePath != null)
                            TextButton.icon(
                              onPressed: _playRecordedAudio,
                              style: cefrHubButtonStyle(context,
                                  tint: LearnHub.sky),
                              icon: Icon(_isPlayingUser
                                  ? Icons.stop_circle_rounded
                                  : Icons.play_circle_rounded),
                              label: Text(_isPlayingUser
                                  ? 'Dừng phát'
                                  : 'Nghe lại giọng của bạn'),
                            ),
                          const SizedBox(height: AppSpace.s8),
                          Semantics(
                            liveRegion: true,
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(AppSpace.s8),
                              decoration: LearnHub.surface(context,
                                  color: LearnHub.gold,
                                  radius: AppTheme.radiusSm,
                                  depth: 0),
                              child: Text(_cefrWarning!,
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(color: LearnHub.ink)),
                            ),
                          ),
                        ],
                      ),
                    ),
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
                    style: widget.cefrLayout
                        ? cefrHubButtonStyle(context, tint: LearnHub.sky)
                        : OutlinedButton.styleFrom(
                            foregroundColor: AppColors.of(context).onSurface,
                            side: BorderSide(
                                color: AppColors.of(context).outlineVariant),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppRadius.button),
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _submitted
                        ? null
                        : () {
                            final score = _evaluationResult!.accuracyScore;
                            _confirmResult(score >= 60.0);
                          },
                    style: widget.cefrLayout
                        ? cefrHubButtonStyle(context)
                        : ElevatedButton.styleFrom(
                            backgroundColor: AppColors.of(context).primary,
                            foregroundColor: AppColors.of(context).onPrimary,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppRadius.button),
                            ),
                            elevation: 0,
                          ),
                    child: const Text('Tiếp tục'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // On short / enlarged-text Web viewports even the word header can exceed
  // the remaining card height. Scroll the whole card, not only the mic area.
  // Navigation and the self-practice summary stay outside this scroll region.
  Widget _buildWebPracticeContent(BuildContext context, EduWord word) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _cefrHeader(context),
          const SizedBox(height: 12),
          Text(_cefrDisplayText(word.title),
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.of(context).onSurface)),
          if (word.transcription.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(word.transcription,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                    color: _roseInk(context))),
          ],
          const SizedBox(height: 4),
          Text(_cefrDisplayText(word.displayMeaning),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.of(context).onSurfaceVariant)),
          const SizedBox(height: 12),
          _buildInteractionArea(),
          if (_recordedFilePath != null)
            TextButton.icon(
              onPressed: _playRecordedAudio,
              style: cefrHubButtonStyle(context, tint: LearnHub.sky),
              icon: Icon(_isPlayingUser
                  ? Icons.stop_circle_rounded
                  : Icons.play_circle_rounded),
              label: Text(_isPlayingUser
                  ? 'Dừng phát'
                  : 'Nghe lại giọng của bạn',
                  textAlign: TextAlign.center),
            ),
          if (_cefrWarning != null) ...[
            const SizedBox(height: AppSpace.s8),
            Semantics(
              liveRegion: true,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpace.s8),
                decoration: LearnHub.surface(context, color: LearnHub.gold,
                    radius: AppTheme.radiusSm, depth: 0),
                child: Text(_cefrWarning!,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                        color: LearnHub.ink)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Color _roseInk(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFFFDA4AF)
          : const Color(0xFFBE123C);

  Widget _buildInteractionArea() {
    // A. Đang phân tích bằng AI
    if (_isAnalyzing) return const CustomLoading();

    // B. Đã có kết quả phân tích
    if (_evaluationResult != null) {
      final res = _evaluationResult!;
      final score = res.accuracyScore;
      final isGreat = score >= 80;
      final isGood = score >= 60 && score < 80;

      final dark = Theme.of(context).brightness == Brightness.dark;
      final Color scoreColor = isGreat
          ? (dark ? const Color(0xFF86EFAC) : const Color(0xFF166534))
          : isGood
              ? (dark ? const Color(0xFFFCD34D) : const Color(0xFF92400E))
              : (dark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C));

      return SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: widget.cefrLayout
              ? CrossAxisAlignment.stretch
              : CrossAxisAlignment.center,
          children: [
            // Điểm số lớn
            Align(
              alignment: Alignment.topCenter,
              child: Container(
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
            ),
            const SizedBox(height: AppSpace.s12),

            // Nhận xét AI
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.backgroundOf(context),
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                border: Border.all(
                    color: AppColors.of(context).outline, width: 1.5),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: widget.cefrLayout
                        ? MainAxisAlignment.start
                        : MainAxisAlignment.center,
                    crossAxisAlignment: widget.cefrLayout
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.center,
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
                          textAlign: widget.cefrLayout
                              ? TextAlign.start
                              : TextAlign.center,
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
                style: widget.cefrLayout
                    ? cefrHubButtonStyle(context, tint: LearnHub.sky)
                    : null,
                icon: Icon(
                  _isPlayingUser
                      ? Icons.pause_circle_rounded
                      : Icons.play_circle_rounded,
                  size: AppDimensions.iconSmall,
                  color: widget.cefrLayout
                      ? LearnHub.ink
                      : AppColors.of(context).primary,
                ),
                label: Text(
                  _isPlayingUser
                      ? 'Đang phát bản thu...'
                      : 'Nghe lại giọng của bạn',
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.w600,
                        color: widget.cefrLayout
                            ? LearnHub.ink
                            : AppColors.of(context).primary,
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
          onTap: widget.cefrLayout && (_cefrStarting || _cefrStopping)
              ? null
              : _isRecording
                  ? _stopRecording
                  : _startRecording,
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
                        : widget.cefrLayout
                            ? LearnHub.peach
                            : _roseInk(context).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(AppRadius.button),
                    border: Border.all(
                      color: widget.cefrLayout
                          ? LearnHub.ink
                          : _roseInk(context),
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
                        ? Colors.white
                        : widget.cefrLayout
                            ? LearnHub.ink
                            : _roseInk(context),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        Text(
          _browser && _isRecording
              ? 'Đang thu 00:${_recordSeconds.toString().padLeft(2, '0')} · Chạm để dừng'
              : _isRecording
                  ? 'Đang nghe... 00:0${_recordSeconds.clamp(0, 9)} (Chạm để dừng)'
                  : 'Chạm micro để phát âm từ này',
          style: Theme.of(context).textTheme.titleSmall!.copyWith(
                fontWeight: FontWeight.w600,
                color: _isRecording
                    ? _roseInk(context)
                    : AppColors.of(context).onSurface,
              ),
        ),
        const SizedBox(height: AppSpace.s4),
        Text(
          _isRecording
              ? 'Đọc rõ ràng theo phiên âm'
              : _browser
                  ? 'Chỉ nghe lại trên thiết bị này. Web chưa hỗ trợ chấm điểm AI.'
                  : widget.cefrLayout
                      ? 'Chỉ hiện điểm khi AI phân tích được bản thu.'
                      : 'Hệ thống AI sẽ phân tích và chấm điểm',
          style: Theme.of(context).textTheme.bodySmall!.copyWith(
                color: AppColors.of(context).onSurfaceVariant,
              ),
        ),
      ],
    );
  }
}
