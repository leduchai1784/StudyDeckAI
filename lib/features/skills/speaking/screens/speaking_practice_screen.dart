import '../../../../shared/widgets/learning_ui.dart';
import '../../../../shared/widgets/learn_hub.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import '../../../ai_tutor/services/ai_error.dart';
import '../../../ai_tutor/services/ai_evaluation_parser.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:record/record.dart';
import '../../../../core/storage/scoped_temporary_files.dart';
import 'package:file_picker/file_picker.dart';
import '../../../../app/theme.dart';
import '../models/speaking_model.dart';
import '../../../ai_tutor/services/gemini_ai_tutor_service.dart';
import '../../../../shared/widgets/app_back_button.dart';

class SpeakingPracticeScreen extends StatefulWidget {
  final SpeakingTopic topic;
  final int initialQuestionIndex;

  const SpeakingPracticeScreen({
    super.key,
    required this.topic,
    this.initialQuestionIndex = 0,
  });

  @override
  State<SpeakingPracticeScreen> createState() => _SpeakingPracticeScreenState();
}

class _SpeakingPracticeScreenState extends State<SpeakingPracticeScreen> {
  final GeminiAiTutorService _aiService = GeminiAiTutorService();
  late int _currentIndex;
  bool _showInlineHint = false;
  final FlutterTts _flutterTts = FlutterTts();
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _inputController = TextEditingController();
  final ScopedTemporaryFiles _privateMedia = ScopedTemporaryFiles();
  final AudioRecorder _audioRecorder = AudioRecorder();
  final AudioPlayer _audioPlayer = AudioPlayer();

  bool _isSpeaking = false;
  bool _isRecording = false;
  bool _recordingTransition = false;
  String? _recordingError;
  bool get _audioBusy =>
      _isRecording ||
      _recordingTransition ||
      _isTranscribingAudio ||
      _isPickingAudio;

  int _recordSeconds = 0;
  Timer? _recordTimer;

  String? _userAudioPath;
  String? _userAudioFileName;
  bool _isPlayingUserAudio = false;
  Duration _audioDuration = Duration.zero;
  Duration _audioPosition = Duration.zero;
  bool _isTranscribingAudio = false;
  bool _isPickingAudio = false;
  bool _submitted = false;
  bool get _hasAnswer =>
      _userAudioPath != null || _inputController.text.trim().isNotEmpty;
  bool get _canSubmit => !_submitted && !_audioBusy && _hasAnswer;

  bool _isEvaluating = false;
  SpeakingEvaluationResult? _evaluationResult;
  bool _showUpgradedAnswer = false;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialQuestionIndex;
    _initTts();
    _initAudioPlayer();

    // Auto-read question with Examiner voice after first frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _playExaminerQuestion();
      }
    });
  }

  void _initAudioPlayer() {
    _audioPlayer.onPlayerStateChanged.listen((state) {
      if (mounted) {
        setState(() {
          _isPlayingUserAudio = state == PlayerState.playing;
        });
      }
    });
    _audioPlayer.onDurationChanged.listen((dur) {
      if (mounted) setState(() => _audioDuration = dur);
    });
    _audioPlayer.onPositionChanged.listen((pos) {
      if (mounted) setState(() => _audioPosition = pos);
    });
  }

  Future<void> _initTts() async {
    try {
      await _flutterTts.setLanguage("en-GB");
      await _flutterTts.setSpeechRate(0.46);
      await _flutterTts.setPitch(1.0);

      _flutterTts.setCompletionHandler(() {
        if (mounted) setState(() => _isSpeaking = false);
      });
      _flutterTts.setErrorHandler((_) {
        if (mounted) setState(() => _isSpeaking = false);
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    try {
      _flutterTts.stop();
    } catch (_) {}
    _recordTimer?.cancel();
    _audioPlayer.dispose();
    _audioRecorder.dispose();
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _playExaminerQuestion() async {
    if (_audioBusy) return;
    try {
      await _flutterTts.stop();
      if (!mounted) return;
      setState(() => _isSpeaking = true);
      final q = widget.topic.questions[_currentIndex];
      await _flutterTts.speak(q.questionText);
    } catch (_) {
      if (mounted) setState(() => _isSpeaking = false);
    }
  }

  Future<void> _toggleRecording() async {
    if (_submitted ||
        _recordingTransition ||
        _isEvaluating ||
        _isTranscribingAudio ||
        _isPickingAudio) {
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
        if (!mounted || !_privateMedia.lease.isCurrent) return;
        final file = path == null || path.isEmpty ? null : File(path);
        final hasAudio =
            file != null && file.existsSync() && file.lengthSync() > 0;
        setState(() {
          _isRecording = false;
          if (hasAudio) {
            _userAudioPath = path;
            _userAudioFileName = 'Bản ghi âm trực tiếp (${_recordSeconds}s)';
          } else {
            _recordingError = 'Chưa thu được âm thanh. Hãy thử ghi lại.';
          }
        });
        if (!hasAudio) return;
        try {
          await _audioPlayer.setSource(DeviceFileSource(path!));
        } catch (_) {}
      } else {
        final hasPermission = await _audioRecorder.hasPermission();
        if (!mounted || !_privateMedia.lease.isCurrent) return;
        if (!hasPermission) {
          setState(() => _recordingError =
              'Chưa có quyền micro. Hãy cấp quyền rồi thử lại, hoặc tải tệp ghi âm.');
          return;
        }
        if (_audioPlayer.state == PlayerState.playing) {
          await _audioPlayer.stop();
        }
        if (_isSpeaking) {
          await _flutterTts.stop();
          if (!mounted || !_privateMedia.lease.isCurrent) return;
          setState(() => _isSpeaking = false);
        }
        final tempDir = await _privateMedia.directory();
        if (!mounted || !_privateMedia.lease.isCurrent) return;
        final filePath =
            '${tempDir.path}/speaking_${DateTime.now().millisecondsSinceEpoch}.m4a';
        await _audioRecorder.start(
          const RecordConfig(encoder: AudioEncoder.aacLc),
          path: filePath,
        );
        if (!mounted || !_privateMedia.lease.isCurrent) {
          await _audioRecorder.stop();
          return;
        }
        setState(() {
          _isRecording = true;
          _recordSeconds = 0;
          _userAudioPath = null;
          _userAudioFileName = null;
          _audioPosition = Duration.zero;
          _audioDuration = Duration.zero;
          _inputController.clear();
        });
        _recordTimer?.cancel();
        _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted) setState(() => _recordSeconds++);
        });
      }
    } catch (_) {
      _recordTimer?.cancel();
      if (!mounted || !_privateMedia.lease.isCurrent) return;
      setState(() {
        _isRecording = false;
        _recordingError = stopping
            ? 'Không lưu được bản ghi âm. Hãy ghi lại.'
            : 'Không thể bắt đầu ghi âm. Vui lòng thử lại.';
      });
    } finally {
      if (mounted) setState(() => _recordingTransition = false);
    }
  }

  Future<void> _transcribeAndFillInput(File audioFile) async {
    setState(() => _isTranscribingAudio = true);
    try {
      final transcribed = await _aiService.transcribeAudio(audioFile);
      if (mounted && _privateMedia.lease.isCurrent && transcribed != null) {
        _inputController.text = transcribed;
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AiException.messageFor(error))));
      }
    } finally {
      if (mounted) setState(() => _isTranscribingAudio = false);
    }
  }

  Future<void> _pickAudioFile() async {
    if (_submitted || _audioBusy) return;
    setState(() => _isPickingAudio = true);
    try {
      if (_isPlayingUserAudio) await _audioPlayer.stop();
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['mp3', 'm4a', 'wav', 'aac'],
      );

      if (picked != null && picked.path != null) {
        if (!mounted) return;
        final imported = await _privateMedia.importFile(File(picked.path!));
        if (!mounted) return;
        final pickedPath = imported.path;
        final fileName = picked.name;

        setState(() {
          _userAudioPath = pickedPath;
          _userAudioFileName = fileName;
          _recordSeconds = 0;
          _audioPosition = Duration.zero;
          _audioDuration = Duration.zero;
          _inputController.clear();
        });

        await _audioPlayer.setSource(DeviceFileSource(pickedPath));

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.check_circle_rounded,
                      color: Colors.white, size: AppDimensions.iconSmall),
                  const SizedBox(width: AppSpace.s8),
                  Expanded(child: Text('Đã tải lên tệp âm thanh: $fileName')),
                ],
              ),
              backgroundColor: const Color(0xFF10B981),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không thể chọn tệp âm thanh. Vui lòng thử lại!'),
            backgroundColor: Color(0xFFEF4444),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isPickingAudio = false);
    }
  }

  Future<void> _togglePlayUserAudio() async {
    if (_userAudioPath == null) return;
    if (_isPlayingUserAudio) {
      await _audioPlayer.pause();
    } else {
      await _flutterTts.stop();
      await _audioPlayer.play(DeviceFileSource(_userAudioPath!));
    }
  }

  void _removeUserAudio() {
    _audioPlayer.stop();
    setState(() {
      _userAudioPath = null;
      _userAudioFileName = null;
      _isPlayingUserAudio = false;
      _audioPosition = Duration.zero;
      _audioDuration = Duration.zero;
      _inputController.clear();
    });
  }

  void _submitCurrentAnswer() {
    if (!_canSubmit) return;
    FocusScope.of(context).unfocus();
    setState(() => _submitted = true);
  }

  Future<void> _evaluateAnswerWithAI() async {
    if (!_submitted || !_hasAnswer || _audioBusy || _isEvaluating) return;
    setState(() => _isEvaluating = true);
    try {
      if (_inputController.text.trim().isEmpty && _userAudioPath != null) {
        await _transcribeAndFillInput(File(_userAudioPath!));
      }
      if (!mounted || !_privateMedia.lease.isCurrent) return;
      final text = _inputController.text.trim();
      if (text.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Chưa nhận diện được lời nói. Hãy thử lại hoặc nhập câu trả lời.'),
        ));
        return;
      }

      final currentQ = widget.topic.questions[_currentIndex];
      final output = await _aiService.evaluateSpeaking(
          question: currentQ.questionText,
          text: text,
          audioFilePath: _userAudioPath);
      final result = AiEvaluationParser.speaking(output,
          text: text, vocabulary: currentQ.usefulVocab);
      if (mounted) setState(() => _evaluationResult = result);
    } catch (error) {
      if (mounted) {
        setState(() => _evaluationResult = null);
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AiException.messageFor(error))));
      }
    } finally {
      if (mounted) setState(() => _isEvaluating = false);
    }
  }

  void _goToQuestion(int newIndex) {
    if (newIndex < 0 || newIndex >= widget.topic.questions.length) return;
    if (!_submitted ||
        newIndex != _currentIndex + 1 ||
        _audioBusy ||
        _isEvaluating) {
      return;
    }

    _recordTimer?.cancel();
    _audioPlayer.stop();
    _flutterTts.stop();

    setState(() {
      _currentIndex = newIndex;
      _showInlineHint = false;
      _submitted = false;
      _recordingError = null;
      _isRecording = false;
      _recordSeconds = 0;
      _userAudioPath = null;
      _userAudioFileName = null;
      _isPlayingUserAudio = false;
      _audioPosition = Duration.zero;
      _audioDuration = Duration.zero;
      _inputController.clear();
      _evaluationResult = null;
      _showUpgradedAnswer = false;
    });

    if (_scrollController.hasClients) _scrollController.jumpTo(0);
    _playExaminerQuestion();
  }

  void _nextQuestion() {
    if (!_submitted || _audioBusy || _isEvaluating) return;
    if (_currentIndex < widget.topic.questions.length - 1) {
      _goToQuestion(_currentIndex + 1);
    } else {
      Navigator.pop(context);
    }
  }

  void _retryCurrentQuestion() {
    if (_audioBusy || _isEvaluating) return;
    if (_isPlayingUserAudio) unawaited(_audioPlayer.stop());
    unawaited(_flutterTts.stop());
    setState(() {
      _submitted = false;
      _evaluationResult = null;
      _showUpgradedAnswer = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final currentQ = widget.topic.questions[_currentIndex];
    final totalQ = widget.topic.questions.length;
    final nextButton = FilledButton(
      onPressed: _audioBusy || _isEvaluating ? null : _nextQuestion,
      child: Text(_currentIndex < totalQ - 1
          ? 'Câu tiếp theo'
          : 'Hoàn thành bài luyện nói'),
    );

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
              widget.topic.title,
              style: Theme.of(context).textTheme.titleMedium!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.of(context).onSurface),
            ),
            Text(
              'Câu ${_currentIndex + 1}/$totalQ • ${currentQ.part.label}',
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

            // 2. Recording & Answering Controls
            _buildRecordingSection(),
            const SizedBox(height: 14),

            if (!_submitted)
              FilledButton(
                onPressed: _canSubmit ? _submitCurrentAnswer : null,
                child: const Text('Nộp câu trả lời'),
              )
            else ...[
              Semantics(
                liveRegion: true,
                child: Text('Đã nộp câu trả lời',
                    style: Theme.of(context).textTheme.titleSmall),
              ),
              if (currentQ.sampleAnswerBand8.trim().isNotEmpty) ...[
                const SizedBox(height: AppSpace.s8),
                Text('Câu trả lời tham khảo',
                    style: Theme.of(context).textTheme.titleSmall),
                Text(currentQ.sampleAnswerBand8.trim()),
              ] else if (currentQ.part != SpeakingPart.part1)
                const Text('Câu này chưa có câu trả lời tham khảo.'),
              const SizedBox(height: AppSpace.s12),
              if (currentQ.part == SpeakingPart.part1) ...[
                nextButton,
                const SizedBox(height: AppSpace.s8),
              ],
              if (_evaluationResult == null)
                OutlinedButton.icon(
                  onPressed: _audioBusy || _isEvaluating
                      ? null
                      : _evaluateAnswerWithAI,
                  icon: const Icon(Icons.psychology_rounded),
                  label: Text(_isTranscribingAudio
                      ? 'Đang nhận diện lời nói…'
                      : _isEvaluating
                          ? 'Đang phân tích…'
                          : 'Nhận phản hồi AI'),
                )
              else
                _buildEvaluationReport(_evaluationResult!),
              const SizedBox(height: AppSpace.s8),
              if (currentQ.part != SpeakingPart.part1) nextButton,
              TextButton(
                onPressed:
                    _audioBusy || _isEvaluating ? null : _retryCurrentQuestion,
                child: const Text('Sửa câu trả lời'),
              ),
            ],
            const SizedBox(height: AppSpace.s40),
          ],
        ),
      )),
    );
  }

  Widget _buildQuestionNavigationBar(int totalQ) {
    final sessionTotal = totalQ - widget.initialQuestionIndex;
    final submittedCount =
        _currentIndex - widget.initialQuestionIndex + (_submitted ? 1 : 0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: LinearProgressIndicator(
          minHeight: 6,
          value: submittedCount / sessionTotal,
          semanticsLabel:
              'Tiến độ luyện nói: $submittedCount/$sessionTotal câu đã nộp',
          backgroundColor: AppColors.of(context).surfaceContainerHighest,
          color: AppColors.of(context).primary,
        ),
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
                    q.part == SpeakingPart.part1
                        ? 'Giọng đọc: Anh-Anh'
                        : 'IELTS Examiner (UK)',
                    style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).primary)),
              ),
              if (q.part == SpeakingPart.part1)
                IconButton.outlined(
                  onPressed: q.ideaHints.isEmpty && q.usefulVocab.isEmpty
                      ? null
                      : () => setState(() => _showInlineHint = !_showInlineHint),
                  tooltip: _showInlineHint ? 'Ẩn gợi ý' : 'Gợi ý',
                  isSelected: _showInlineHint,
                  icon: const Icon(Icons.lightbulb_outline_rounded, size: 20),
                  selectedIcon: const Icon(Icons.lightbulb_rounded, size: 20),
                )
              else
                TextButton.icon(
                  onPressed: () => _showHintsModal(q),
                  icon: const Icon(Icons.lightbulb_outline_rounded, size: 18),
                  label: const Text('Gợi ý'),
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
          TextButton.icon(
            onPressed: _audioBusy ? null : _playExaminerQuestion,
            icon: Icon(
                _isSpeaking
                    ? Icons.volume_up_rounded
                    : Icons.volume_up_outlined,
                size: 18),
            label: Text(_isSpeaking ? 'Đang đọc…' : 'Nghe câu hỏi'),
          ),
          if (q.part == SpeakingPart.part1 && _showInlineHint)
            _buildInlineHint(q),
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
                    const Text('Gợi ý dàn ý A.R.E.A',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    ...q.ideaHints.map((hint) => Text(hint)),
                    ...q.usefulVocab.map((item) =>
                        Text('${item.word}: ${item.meaning}')),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Hints Bottom Sheet Modal
  void _showHintsModal(SpeakingQuestion q) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
        decoration: BoxDecoration(
          color: AppColors.of(context).surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: AppColors.of(context).outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Wrap(
                runSpacing: AppSpace.s8,
                children: [
                  const Icon(Icons.lightbulb_rounded,
                      size: AppDimensions.iconSmall, color: Color(0xFFD97706)),
                  const SizedBox(width: 6),
                  Text(
                    'Gợi ý dàn ý A.R.E.A',
                    style: Theme.of(context).textTheme.titleMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).onSurface),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ...q.ideaHints.map((h) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('• ',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall!
                                .copyWith(
                                    color: const Color(0xFFD97706),
                                    fontWeight: FontWeight.bold)),
                        Expanded(
                          child: Text(h,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium!
                                  .copyWith(
                                      color: AppColors.of(context).onSurface,
                                      height: 1.35)),
                        ),
                      ],
                    ),
                  )),
              if (q.usefulVocab.isNotEmpty) ...[
                const SizedBox(height: AppSpace.s12),
                Text(
                  'Từ vựng gợi ý:',
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.of(context).onSurface),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: q.usefulVocab
                      .map((v) => Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3.5),
                            decoration: BoxDecoration(
                              color: AppColors.of(context).primaryContainer,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${v.word}: ${v.meaning}',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium!
                                  .copyWith(
                                      color: AppColors.of(context).primary,
                                      fontWeight: FontWeight.w500),
                            ),
                          ))
                      .toList(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // Recording & Input Section
  Widget _buildRecordingSection() {
    final minutes = (_recordSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (_recordSeconds % 60).toString().padLeft(2, '0');

    final colors = AppColors.of(context);
    final audioActionStyle = OutlinedButton.styleFrom(
      minimumSize: const Size(0, 44),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      foregroundColor: colors.onSurface,
      side: BorderSide(color: colors.outline),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.button),
      ),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.of(context).outline, width: 1.5),
        boxShadow: const [
          AppColors.cardShadow,
        ],
      ),
      child: Column(
        children: [
          Wrap(
            spacing: 8,
            runSpacing: AppSpace.s8,
            alignment: WrapAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: _submitted ||
                        _recordingTransition ||
                        _isEvaluating ||
                        _isTranscribingAudio ||
                        _isPickingAudio
                    ? null
                    : _toggleRecording,
                style: audioActionStyle.copyWith(
                  backgroundColor: WidgetStateProperty.resolveWith(
                    (states) => states.contains(WidgetState.disabled)
                        ? colors.surfaceContainerHighest
                        : (_isRecording ? LearnHub.peach : LearnHub.mint),
                  ),
                  foregroundColor: WidgetStateProperty.resolveWith(
                    (states) => states.contains(WidgetState.disabled)
                        ? colors.onSurfaceVariant
                        : LearnHub.ink,
                  ),
                ),
                icon: Icon(
                  _isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                  size: AppDimensions.iconSmall,
                ),
                label: Text(_isRecording ? 'Dừng ghi âm' : 'Ghi âm'),
              ),
              OutlinedButton.icon(
                onPressed: _submitted || _audioBusy ? null : _pickAudioFile,
                icon: const Icon(Icons.file_upload_outlined,
                    size: AppDimensions.iconSmall),
                label: const Text('Tải tệp âm thanh'),
                style: audioActionStyle,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Semantics(
            liveRegion: true,
            child: Text(
              _recordingTransition
                  ? (_isRecording ? 'Đang lưu bản ghi…' : 'Đang mở micro…')
                  : _recordingError ??
                      (_isRecording
                          ? 'Đang ghi âm · $minutes:$seconds'
                          : (_userAudioPath != null
                              ? 'Đã có bản ghi âm · Có thể nghe lại'
                              : 'Ghi âm câu trả lời hoặc tải tệp có sẵn.')),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    fontWeight: FontWeight.w600,
                    color: _isRecording || _recordingError != null
                        ? AppColors.of(context).error
                        : AppColors.of(context).onSurfaceVariant,
                  ),
            ),
          ),

          // User Audio Player Widget (Hiển thị nghe lại bản ghi âm của người đọc)
          _buildUserAudioPlayer(),

          const SizedBox(height: AppSpace.s8),
          TextField(
            controller: _inputController,
            onChanged: (answer) => setState(() {
              if (answer.trim().isNotEmpty) _recordingError = null;
            }),
            readOnly: _submitted || _audioBusy,
            minLines: 2,
            maxLines: 4,
            decoration: InputDecoration(
              labelText: 'Câu trả lời (tùy chọn nhập)',
              alignLabelWithHint: true,
              hintText: 'Nhập câu trả lời tiếng Anh',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.button),
              ),
            ),
          ),
        ],
      ),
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
              IconButton(
                icon: const Icon(Icons.close_rounded,
                    size: AppDimensions.iconExtraSmall,
                    color: Color(0xFFEF4444)),
                tooltip: 'Xóa bản ghi âm',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: _submitted || _audioBusy ? null : _removeUserAudio,
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s4),
          Row(
            children: [
              InkWell(
                onTap: _isEvaluating ? null : _togglePlayUserAudio,
                borderRadius: BorderRadius.circular(20),
                child: Container(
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
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    thumbShape:
                        const RoundSliderThumbShape(enabledThumbRadius: 5),
                    trackHeight: 3,
                    activeTrackColor: const Color(0xFF16A34A),
                    inactiveTrackColor: AppColors.of(context).outlineVariant,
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
                    onChanged: (val) {
                      _audioPlayer.seek(Duration(milliseconds: val.toInt()));
                    },
                  ),
                ),
              ),
              Text(
                '$posMin:$posSec / $durMin:$durSec',
                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.of(context).onSurfaceVariant),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // AI Evaluation Report
  Widget _buildEvaluationReport(SpeakingEvaluationResult result) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF86EFAC)),
        boxShadow: const [
          AppColors.cardShadow,
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Overall Band
          Wrap(
            runSpacing: AppSpace.s8,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Wrap(
                  runSpacing: AppSpace.s8,
                  children: [
                    const Icon(Icons.verified_rounded,
                        size: AppDimensions.iconExtraSmall,
                        color: Color(0xFF059669)),
                    const SizedBox(width: AppSpace.s4),
                    Text(
                      'Band ${result.overallBand.toStringAsFixed(1)}',
                      style: Theme.of(context).textTheme.titleMedium!.copyWith(
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF065F46)),
                    ),
                  ],
                ),
              ),
              Text(
                'Ước tính AI • Tham khảo',
                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    color: AppColors.of(context).onSurfaceVariant,
                    fontWeight: FontWeight.w500),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s12),

          // 4 Criteria Breakdown (2x2 Grid)
          LearningGrid(
            compact: true,
            children: result.criteria.map((c) {
              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.of(context).surfaceContainerLow,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                      color: AppColors.of(context).outline, width: 1.5),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.of(context).primary,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        c.score.toStringAsFixed(1),
                        style: Theme.of(context)
                            .textTheme
                            .labelMedium!
                            .copyWith(
                                fontWeight: FontWeight.bold,
                                color: Colors.white),
                      ),
                    ),
                    const SizedBox(width: AppSpace.s8),
                    Expanded(
                      child: Text(
                        c.criterionVi,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context)
                            .textTheme
                            .labelMedium!
                            .copyWith(
                                fontWeight: FontWeight.w600,
                                color: AppColors.of(context).onSurface),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: AppSpace.s12),

          // AI Feedback summary
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.of(context).surfaceContainerLow,
              borderRadius: BorderRadius.circular(8),
              border:
                  Border.all(color: AppColors.of(context).outline, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  runSpacing: AppSpace.s8,
                  children: [
                    Icon(Icons.rate_review_outlined,
                        size: AppDimensions.iconExtraSmall,
                        color: AppColors.of(context).primary),
                    const SizedBox(width: 6),
                    Text(
                      'Nhận xét chi tiết từ Giám khảo AI:',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppColors.of(context).primary),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  result.generalFeedback,
                  style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                      color: AppColors.of(context).onSurface, height: 1.45),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Upgraded version expandable accordion
          if (result.upgradedAnswer.isNotEmpty) ...[
            InkWell(
              onTap: () =>
                  setState(() => _showUpgradedAnswer = !_showUpgradedAnswer),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFBBF7D0)),
                ),
                child: Wrap(
                  runSpacing: AppSpace.s8,
                  children: [
                    const Icon(Icons.auto_awesome_rounded,
                        size: AppDimensions.iconExtraSmall,
                        color: Color(0xFF16A34A)),
                    const SizedBox(width: 6),
                    Text(
                      'Câu trả lời mẫu nâng cấp Band 8.0+',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF166534)),
                    ),
                    Icon(
                      _showUpgradedAnswer
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: AppDimensions.iconSmall,
                      color: const Color(0xFF166534),
                    ),
                  ],
                ),
              ),
            ),
            if (_showUpgradedAnswer) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  result.upgradedAnswer,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium!
                      .copyWith(color: const Color(0xFF15803D), height: 1.4),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
