import '../../../../shared/widgets/learn_hub.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:record/record.dart';
import '../../../../core/storage/scoped_temporary_files.dart';
import 'package:file_picker/file_picker.dart';
import '../../../../app/theme.dart';
import '../models/speaking_model.dart';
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
      _isRecording || _recordingTransition || _isPickingAudio;

  int _recordSeconds = 0;
  Timer? _recordTimer;
  Timer? _prepTimer;
  int _prepRemaining = 60;
  final _confirmed = <int, bool>{}; // true for audio, false for text only

  String _clock(int seconds) =>
      '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';

  void _prepare() {
    _prepTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {
        _prepRemaining = (60 - timer.tick).clamp(0, 60);
        if (_prepRemaining == 0) timer.cancel();
      });
    });
    setState(() {});
  }

  Widget _timing(SpeakingQuestion question) {
    final preparing = _prepTimer?.isActive ?? false;
    return Wrap(
      spacing: 12,
      alignment: WrapAlignment.spaceEvenly,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (question.part == SpeakingPart.part2)
          TextButton.icon(
            onPressed: _submitted ||
                    _audioBusy ||
                    preparing ||
                    _userAudioPath != null ||
                    _prepRemaining == 0
                ? null
                : _prepare,
            icon: const Icon(Icons.timer_outlined, size: 18),
            label: Text(_prepRemaining == 0
                ? 'Đã chuẩn bị'
                : 'Chuẩn bị · ${_clock(_prepRemaining)}'),
          ),
        Text(
            'Nói · ${_clock(_recordSeconds)} / ${_clock(question.audioDurationSeconds)}',
            style: Theme.of(context).textTheme.labelLarge),
      ],
    );
  }

  String? _userAudioPath;
  String? _userAudioFileName;
  bool _isPlayingUserAudio = false;
  Duration _audioDuration = Duration.zero;
  Duration _audioPosition = Duration.zero;
  bool _isPickingAudio = false;
  bool _submitted = false;
  bool get _hasAnswer =>
      _userAudioPath != null || _inputController.text.trim().isNotEmpty;
  bool get _canSubmit => !_submitted && !_audioBusy && _hasAnswer;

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

  Future<void> _stopExaminer() async {
    try {
      await _flutterTts.stop();
    } catch (_) {
      // Speech synthesis may not be installed on this device.
    }
  }

  @override
  void dispose() {
    unawaited(_stopExaminer());
    _prepTimer?.cancel();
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
      if (_isPlayingUserAudio) await _audioPlayer.stop();
      await _flutterTts.stop();
      if (!mounted || _audioBusy) return;
      setState(() => _isSpeaking = true);
      final q = widget.topic.questions[_currentIndex];
      await _flutterTts.speak(q.questionText);
    } catch (_) {
      if (mounted) setState(() => _isSpeaking = false);
    }
  }

  Future<void> _toggleRecording() async {
    if (_submitted || _recordingTransition || _isPickingAudio) {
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
        } catch (_) {
          if (mounted) {
            setState(() => _recordingError =
                'Đã có bản ghi âm nhưng chưa phát được. Hãy thử nghe lại.');
          }
        }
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
          _prepTimer?.cancel();
          _prepRemaining = 0;
          _isRecording = true;
          _recordSeconds = 0;
          _userAudioPath = null;
          _userAudioFileName = null;
          _audioPosition = Duration.zero;
          _audioDuration = Duration.zero;
          _inputController.clear();
        });
        _recordTimer?.cancel();
        _recordTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
          if (mounted) setState(() => _recordSeconds = timer.tick);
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
        if (imported.lengthSync() == 0) {
          setState(() => _recordingError = 'Tệp trống. Hãy chọn tệp khác.');
          return;
        }
        final pickedPath = imported.path;
        final fileName = picked.name;
        await _audioPlayer.setSource(DeviceFileSource(pickedPath));
        if (!mounted || !_privateMedia.lease.isCurrent) return;

        setState(() {
          _recordingError = null;
          _prepTimer?.cancel();
          _userAudioPath = pickedPath;
          _userAudioFileName = fileName;
          _recordSeconds = 0;
          _audioPosition = Duration.zero;
          _audioDuration = Duration.zero;
          _inputController.clear();
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.check_circle_rounded,
                      color: Colors.white, size: AppDimensions.iconSmall),
                  const SizedBox(width: AppSpace.s8),
                  Expanded(child: Text('Đã chọn tệp âm thanh: $fileName')),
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
    final path = _userAudioPath;
    if (path == null || _audioBusy) return;
    try {
      if (_isPlayingUserAudio) {
        await _audioPlayer.pause();
      } else {
        await _flutterTts.stop();
        if (!mounted || _userAudioPath != path || _audioBusy) return;
        setState(() {
          _isSpeaking = false;
          _recordingError = null;
        });
        await _audioPlayer.play(DeviceFileSource(path));
      }
    } catch (_) {
      if (mounted && _userAudioPath == path) {
        setState(
            () => _recordingError = 'Không phát được âm thanh. Hãy thử lại.');
      }
    }
  }

  void _removeUserAudio() {
    _audioPlayer.stop();
    setState(() {
      _recordSeconds = 0;
      _prepRemaining = 60;
      _recordingError = null;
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
    _prepTimer?.cancel();
    setState(() {
      _submitted = true;
      _confirmed[_currentIndex] = _userAudioPath != null;
    });
  }

  void _goToQuestion(int newIndex) {
    if (newIndex < 0 || newIndex >= widget.topic.questions.length) return;
    if (!_submitted || newIndex != _currentIndex + 1 || _audioBusy) {
      return;
    }

    _prepTimer?.cancel();
    _recordTimer?.cancel();
    _audioPlayer.stop();

    setState(() {
      _isSpeaking = false;
      _prepRemaining = 60;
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
    });

    if (_scrollController.hasClients) _scrollController.jumpTo(0);
    _playExaminerQuestion();
  }

  void _nextQuestion() {
    if (!_submitted || _audioBusy) return;
    if (_currentIndex < widget.topic.questions.length - 1) {
      _goToQuestion(_currentIndex + 1);
    } else {
      unawaited(_audioPlayer.stop());
      unawaited(_stopExaminer());
      setState(() => _isSpeaking = false);
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (summaryContext) => Scaffold(
          appBar: AppBar(title: const Text('Tổng kết phiên nói')),
          body: SafeArea(
              child: ListView(padding: const EdgeInsets.all(16), children: [
            Text(
                'Đã xác nhận ${_confirmed.length}/${widget.topic.questions.length - widget.initialQuestionIndex} câu',
                style: Theme.of(summaryContext).textTheme.titleLarge),
            const Text('Chỉ trong phiên này. Câu trả lời không được đồng bộ.'),
            for (final entry in _confirmed.entries)
              ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                      entry.value ? Icons.mic_rounded : Icons.edit_outlined),
                  title: Text(widget.topic.questions[entry.key].questionText),
                  subtitle: Text(
                      'Câu ${entry.key + 1} · ${entry.value ? "Có âm thanh" : "Văn bản"}')),
            FilledButton(
                onPressed: () {
                  final nav = Navigator.of(summaryContext);
                  nav.pop();
                  nav.pop();
                },
                child: const Text('Về danh sách chủ đề')),
            TextButton(
                onPressed: () => Navigator.pop(summaryContext),
                child: const Text('Xem lại câu cuối')),
          ])),
        ),
      ));
    }
  }

  void _retryCurrentQuestion() {
    if (_audioBusy) return;
    if (_isPlayingUserAudio) unawaited(_audioPlayer.stop());
    unawaited(_stopExaminer());
    setState(() {
      _isSpeaking = false;
      _confirmed.remove(_currentIndex);
      _prepRemaining = 60;
      _submitted = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final currentQ = widget.topic.questions[_currentIndex];
    final totalQ = widget.topic.questions.length;
    final nextButton = FilledButton(
      onPressed: _audioBusy ? null : _nextQuestion,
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
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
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
            _timing(currentQ),
            const SizedBox(height: 8),
            _buildRecordingSection(),
            const SizedBox(height: 14),

            if (!_submitted)
              FilledButton(
                onPressed: _canSubmit ? _submitCurrentAnswer : null,
                child: const Text('Xác nhận trong phiên'),
              )
            else ...[
              Semantics(
                liveRegion: true,
                child: Text('Đã xác nhận trong phiên · Không đồng bộ',
                    style: Theme.of(context).textTheme.titleSmall),
              ),
              if (currentQ.sampleAnswerBand8.trim().isNotEmpty) ...[
                const SizedBox(height: AppSpace.s8),
                Text('Câu trả lời tham khảo',
                    style: Theme.of(context).textTheme.titleSmall),
                Text(currentQ.sampleAnswerBand8.trim()),
              ],
              const SizedBox(height: AppSpace.s12),
              nextButton,
              TextButton(
                onPressed: _audioBusy ? null : _retryCurrentQuestion,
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
              'Tiến độ luyện nói: $submittedCount/$sessionTotal câu đã xác nhận',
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
                    q.part == SpeakingPart.part2
                        ? 'Đề bài · Cue Card'
                        : 'Giọng đọc: Anh-Anh',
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
          TextButton.icon(
            onPressed: _audioBusy ? null : _playExaminerQuestion,
            icon: Icon(
                _isSpeaking
                    ? Icons.volume_up_rounded
                    : Icons.volume_up_outlined,
                size: 18),
            label: Text(_isSpeaking ? 'Đang đọc…' : 'Nghe câu hỏi'),
          ),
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
    if (_userAudioPath != null) return 'Đã có bản ghi âm · Có thể nghe lại';
    return 'Ghi âm câu trả lời hoặc tải tệp có sẵn.';
  }

  Widget _buildRecordingSection() {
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
                onPressed: kIsWeb ||
                        _submitted ||
                        _recordingTransition ||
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
                onPressed:
                    kIsWeb || _submitted || _audioBusy ? null : _pickAudioFile,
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
              _audioStatus,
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
                onTap: _audioBusy ? null : _togglePlayUserAudio,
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
}
