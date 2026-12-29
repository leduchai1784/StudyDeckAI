import '../../../../core/widgets/custom_loading.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../core/storage/scoped_temporary_files.dart';
import '../../../../core/storage/user_scope.dart';
import '../../../ai_tutor/services/ai_error.dart';
import '../../../ai_tutor/services/ai_gateway.dart';
import '../../../ai_tutor/services/writing_rubric_adapter.dart';
import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../app/routes/study_time_tracking.dart';
import '../../../../app/theme.dart';
import '../models/writing_model.dart';
import '../data/writing_original_completion.dart';
import '../data/writing_task2_completion.dart';
import '../widgets/writing_original_chart.dart';
import '../widgets/writing_original_local_review.dart';
import '../../../ai_tutor/services/gemini_ai_tutor_service.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/learn_hub.dart';

class WritingPracticeScreen extends StatefulWidget {
  final WritingPrompt prompt;
  final String initialDraft;
  final ValueChanged<String>? onDraftChanged;
  // Retain the original route owner's lease across asynchronous route mount.
  final UserLease? launchLease;
  // Explicit fixture boundaries; production uses the dedicated gated pilot.
  final WritingRubricAdapter? rubricAdapter;
  final Future<bool> Function()? rubricAccessCheck;

  const WritingPracticeScreen({
    super.key,
    required this.prompt,
    this.initialDraft = '',
    this.onDraftChanged,
    this.launchLease,
    this.rubricAdapter,
    this.rubricAccessCheck,
  });

  @override
  State<WritingPracticeScreen> createState() => _WritingPracticeScreenState();
}

class _WritingPracticeScreenState extends State<WritingPracticeScreen> {
  late final UserLease _lease = widget.launchLease ?? UserScope.instance.capture();
  final ScopedTemporaryFiles _privateMedia = ScopedTemporaryFiles();
  final GeminiAiTutorService _aiService = GeminiAiTutorService();
  final TextEditingController _textController = TextEditingController();
  final _reportKey = GlobalKey();
  final _editorFocus = FocusNode();
  late final WritingRubricAdapter _rubric =
      widget.rubricAdapter ?? WritingRubricAdapter.pilot();
  bool _rubricGranted = false;
  bool get _rubricAvailable => _rubricGranted && _rubric.isAvailable &&
      _lease.isCurrent;
  // OCR and image assessment remain unavailable; Task 2 is text only.
  bool get _ocrAvailable => false;
  bool _confirmingRubric = false;
  String? _rubricError;
  int get _rubricMinimum => widget.prompt.minWords > 250
      ? widget.prompt.minWords : 250;
  bool get _isPreview => widget.prompt.isPreviewOnly;
  bool get _isTask2 => widget.prompt.taskType == WritingTaskType.task2 &&
      (widget.prompt.imageUrl?.trim().isEmpty ?? true);
  int _wordCount = 0;
  int _elapsedSeconds = 0;
  Timer? _timer;
  bool _isTimerRunning = true;

  // Editor settings
  double _fontSize = 14.5;
  String _fontFamily = 'Inter'; // 'Inter', 'Serif', 'Mono'

  // AI Evaluation state
  bool _isEvaluating = false;
  bool _reviewingLocally = false;
  bool _leavingPractice = false;
  bool _originalCompletionConfirmed = false;
  late final _task2Completion = WritingTask2CompletionRepository(lease: _lease);
  String? _task2Fingerprint;
  bool _task2StatusKnown = false;
  bool _task2CompletionConfirmed = false;
  bool _editingConfirmedTask2 = false;
  bool _editedTask2Draft = false;
  bool get _showTask2Completion =>
      _task2CompletionConfirmed && !_editingConfirmedTask2;
  int _task2LoadRequest = 0;
  bool _task2Loading = false;
  bool _task2RefreshRequired = false;
  int get _task2PracticeWords =>
      countCloudTask2PracticeWords(_textController.text);
  int get _displayedWordCount => _isTask2 ? _task2PracticeWords : _wordCount;
  bool get _canConfirmCloudTask2 => _task2Fingerprint != null &&
      _task2StatusKnown && !_task2CompletionConfirmed &&
      _lease.isCurrent && _lease.owner != null &&
      _task2PracticeWords >= widget.prompt.minWords;
  late final bool _isCurrentOriginal =
      isCurrentOriginalWritingPrompt(widget.prompt);
  bool get _canConfirmOriginal => _isCurrentOriginal && _lease.isCurrent &&
      _lease.owner != null && !_originalCompletionConfirmed &&
      _wordCount >= widget.prompt.minWords;
  WritingRubricFeedback? _evaluationResult;

  // External Attachment state (Image OCR, Word, PDF)
  File? _attachedFile;
  String? _attachedFileName;
  String? _attachedFileType; // 'image', 'word', 'pdf', 'txt'
  int? _attachedFileSize;
  bool _isExtractingText = false;

  @override
  void initState() {
    super.initState();
    _lease.scope.addListener(_accountChanged);
    // A route requested by the previous owner is stale before its first
    // frame. Do not hydrate private draft data or start a study stopwatch.
    if (_lease.isCurrent) {
      _textController.text = widget.initialDraft;
      _wordCount = _countWords(widget.initialDraft);
      // Missing-chart Task 1 is only a read-only preview.
      if (!_isPreview) _startTimer();
    }
    unawaited(_checkRubricAccess());
    unawaited(_loadOriginalCompletion());
    unawaited(_loadTask2Completion());
  }

  Future<void> _checkRubricAccess() async {
    if (!_isTask2 || !_rubric.isAvailable || !_lease.isCurrent) return;
    try {
      final allowed = await (widget.rubricAccessCheck ?? () =>
          AiGateway.mayUseWritingRubric(promptId: widget.prompt.id,
              promptText: widget.prompt.promptText))();
      if (mounted && _lease.isCurrent) setState(() => _rubricGranted = allowed);
    } catch (_) {
      // No pilot access is the safe fallback.
    }
  }

  Future<void> _loadTask2Completion() async {
    if (!_isTask2 || !_lease.isCurrent || _task2Loading) return;
    _task2Loading = true;
    final request = ++_task2LoadRequest;
    String? fingerprint;
    try {
      fingerprint = await _task2Completion.verifiedFingerprint(widget.prompt,
          refresh: _task2RefreshRequired);
      final receipts = fingerprint == null || _lease.owner == null
          ? const <WritingTask2CompletionReceipt>[]
          : await _task2Completion.read();
      if (!mounted || !_lease.isCurrent || request != _task2LoadRequest) return;
      setState(() {
        _task2Fingerprint = fingerprint;
        _task2RefreshRequired = fingerprint == null;
        _task2StatusKnown = fingerprint != null;
        _task2CompletionConfirmed = receipts.any((receipt) =>
            receipt.promptId == widget.prompt.id &&
            receipt.contentFingerprint == fingerprint);
        if (_task2CompletionConfirmed) {
          // A slow receipt read must not interrupt an already active editor.
          _editingConfirmedTask2 = _editingConfirmedTask2 || _editedTask2Draft ||
              _editorFocus.hasFocus || _isExtractingText || _attachedFile != null ||
              _reviewingLocally || _isEvaluating || _confirmingRubric;
          if (!_editingConfirmedTask2) _pauseCompletedTask2();
        } else {
          _editingConfirmedTask2 = false;
        }
      });
    } catch (_) {
      if (!mounted || !_lease.isCurrent || request != _task2LoadRequest) return;
      setState(() {
        _task2Fingerprint = fingerprint;
        _task2RefreshRequired = fingerprint == null;
        _task2StatusKnown = false;
        _task2CompletionConfirmed = false;
      });
    } finally {
      _task2Loading = false;
    }
  }

  Future<void> _confirmCloudTask2Completion(String essay) async {
    if (!_canConfirmCloudTask2 || _textController.text.trim() != essay) return;
    try {
      await _task2Completion.confirm(widget.prompt, essay: essay);
      if (!mounted || !_lease.isCurrent) return;
      _task2LoadRequest++;
      _editorFocus.unfocus();
      setState(() {
        _task2CompletionConfirmed = true;
        _editingConfirmedTask2 = false;
        _pauseCompletedTask2();
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Đã lưu xác nhận hoàn thành trên thiết bị này. '
              'Không chấm điểm.')));
    } on WritingTask2SourceUnavailable {
      if (!mounted || !_lease.isCurrent) return;
      _task2LoadRequest++;
      setState(() {
        _task2Fingerprint = null;
        _task2StatusKnown = false;
        _task2CompletionConfirmed = false;
        _task2RefreshRequired = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Chưa xác minh được học liệu hiện tại. '
              'Bản nháp vẫn còn; mở Nộp bài để thử lại.')));
    } catch (_) {
      if (!mounted || !_lease.isCurrent) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Chưa lưu được xác nhận hoàn thành. '
              'Bản nháp vẫn còn; mở Nộp bài để thử lại.')));
    }
  }

  Future<void> _loadOriginalCompletion() async {
    if (!_isCurrentOriginal || !_lease.isCurrent || _lease.owner == null) return;
    try {
      final receipts = await WritingOriginalCompletionRepository(lease: _lease).read();
      final fingerprint = currentOriginalWritingPromptFingerprints[widget.prompt.id];
      final confirmed = receipts.any((receipt) =>
          receipt.promptId == widget.prompt.id &&
          receipt.contentFingerprint == fingerprint);
      if (mounted && _lease.isCurrent && confirmed) {
        setState(() => _originalCompletionConfirmed = true);
      }
    } catch (_) {
      // No local confirmation can be claimed when the store is unavailable.
    }
  }

  Future<void> _confirmOriginalCompletion() async {
    if (!_canConfirmOriginal) return;
    try {
      await WritingOriginalCompletionRepository(lease: _lease)
          .confirm(widget.prompt, achievedWords: _wordCount);
      if (mounted && _lease.isCurrent) {
        setState(() => _originalCompletionConfirmed = true);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Đã lưu xác nhận hoàn thành trên thiết bị này. '
              'Không chấm điểm.'),
        ));
      }
    } catch (_) {
      if (mounted && _lease.isCurrent) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Chưa lưu được xác nhận hoàn thành. '
              'Bản nháp vẫn còn; mở Nộp bài để thử lại.'),
        ));
      }
    }
  }

  @override
  void dispose() {
    _lease.scope.removeListener(_accountChanged);
    _timer?.cancel();
    _editorFocus.dispose();
    _textController.dispose();
    super.dispose();
  }

  void _accountChanged() {
    if (!mounted || _lease.isCurrent) return;
    _timer?.cancel();
    _editorFocus.unfocus();
    _textController.clear();
    setState(() {
      _wordCount = 0;
      _originalCompletionConfirmed = false;
      _task2LoadRequest++;
      _task2Fingerprint = null;
      _task2StatusKnown = false;
      _task2CompletionConfirmed = false;
      _editingConfirmedTask2 = false;
      _editedTask2Draft = false;
      _task2RefreshRequired = false;
      _evaluationResult = null;
      _rubricError = null;
      _rubricGranted = false;
      _attachedFile = null;
      _attachedFileName = null;
      _attachedFileType = null;
      _attachedFileSize = null;
    });
  }

  void _pauseCompletedTask2() {
    _timer?.cancel();
    _timer = null;
    _isTimerRunning = false;
  }

  void _editConfirmedTask2() {
    if (!_lease.isCurrent || !_showTask2Completion) return;
    setState(() {
      _editingConfirmedTask2 = true;
      _isTimerRunning = true;
      _elapsedSeconds = 0;
    });
    _startTimer();
  }

  void _finishEditingConfirmedTask2() {
    if (!_lease.isCurrent || !_task2CompletionConfirmed ||
        !_editingConfirmedTask2 || _reviewingLocally ||
        _isEvaluating || _confirmingRubric || _isExtractingText) {
      return;
    }
    _editorFocus.unfocus();
    setState(() {
      _editingConfirmedTask2 = false;
      _pauseCompletedTask2();
    });
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_isTimerRunning) {
        setState(() {
          _elapsedSeconds++;
        });
      }
    });
  }

  int _countWords(String text) => _isCurrentOriginal
      ? countOriginalWritingPracticeWords(text)
      : text.trim().isEmpty ? 0 : text.trim().split(RegExp(r'\s+')).length;

  void _onTextChanged(String text) {
    if (!_lease.isCurrent || _showTask2Completion) return;
    widget.onDraftChanged?.call(text);
    setState(() {
      if (_isTask2) _editedTask2Draft = true;
      _wordCount = _countWords(text);
      _evaluationResult = null;
      _rubricError = null;
    });
  }

  void _showBrainstormModal() {
    final brainstorm = widget.prompt.aiBrainstorm;
    if (brainstorm == null) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(AppRadius.hero)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.75,
          minChildSize: 0.4,
          maxChildSize: 0.95,
          expand: false,
          builder: (_, scrollController) {
            return Column(
              children: [
                // Handle
                Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 8),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.of(context).outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                // Header
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.lightbulb_rounded,
                            color: Color(0xFFD97706),
                            size: AppDimensions.iconSmall),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Dàn ý tham khảo (soạn sẵn)',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium!
                                  .copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.of(context).onSurface),
                            ),
                            Text(
                              'Chiến lược phát triển luận điểm chuẩn IELTS',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall!
                                  .copyWith(
                                      color: AppColors.of(context)
                                          .onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded,
                            size: AppDimensions.iconSmall),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                // Brainstorm Content
                Expanded(
                  child: ListView(
                    controller: scrollController,
                    padding: EdgeInsets.all(
                        AppSpace.pagePadding(MediaQuery.sizeOf(context).width)),
                    children: [
                      // Strategy box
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
                            Text(
                              '💡 CHIẾN LƯỢC LÀM BÀI:',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium!
                                  .copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: const Color(0xFF166534)),
                            ),
                            const SizedBox(height: AppSpace.s4),
                            Text(
                              brainstorm.strategy,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium!
                                  .copyWith(
                                      color: const Color(0xFF14532D),
                                      height: 1.4),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Sections
                      ...brainstorm.sections.map((sec) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.of(context).surfaceContainerLow,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                                color: AppColors.of(context).outline,
                                width: 1.5),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                sec.title,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium!
                                    .copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.of(context).primary),
                              ),
                              const SizedBox(height: AppSpace.s8),
                              ...sec.points.map((pt) {
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('• ',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall!
                                              .copyWith(
                                                  color: AppColors.of(context)
                                                      .primary,
                                                  fontWeight: FontWeight.bold)),
                                      Expanded(
                                        child: Text(
                                          pt,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium!
                                              .copyWith(
                                                  color: AppColors.of(context)
                                                      .onSurface,
                                                  height: 1.35),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );

      if (picked != null) {
        if (!mounted) return;
        final file = await _privateMedia.importFile(File(picked.path));
        final size = await file.length();
        if (!mounted || !_privateMedia.lease.isCurrent) return;
        setState(() {
          _attachedFile = file;
          _attachedFileName = picked.name;
          _attachedFileType = 'image';
          _attachedFileSize = size;
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.photo_library_rounded,
                      color: Colors.white, size: AppDimensions.iconSmall),
                  const SizedBox(width: AppSpace.s8),
                  Expanded(
                    child: Text(
                        'Đã tải ảnh: ${picked.name}. Bấm "Trích xuất chữ (OCR)" để chuyển thành văn bản!'),
                  ),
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
            content:
                Text('Không thể chọn ảnh. Vui lòng kiểm tra quyền truy cập.'),
            backgroundColor: Color(0xFFEF4444),
          ),
        );
      }
    }
  }

  Future<void> _pickDocument() async {
    if (!_lease.isCurrent || _showTask2Completion || _reviewingLocally || _isEvaluating) return;
    if (_isTask2) _editedTask2Draft = true;
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'docx', 'doc', 'txt'],
      );

      if (picked != null && picked.path != null) {
        final path = picked.path!;
        if (!mounted || !_lease.isCurrent || _showTask2Completion) return;
        final file = await _privateMedia.importFile(File(path));
        final name = picked.name;
        final size = await file.length();
        if (!mounted || !_privateMedia.lease.isCurrent || _showTask2Completion) return;
        final ext = name.split('.').last.toLowerCase();

        String fileType = 'word';
        if (ext == 'pdf') {
          fileType = 'pdf';
        } else if (ext == 'txt') {
          fileType = 'txt';
        }

        setState(() {
          _attachedFile = file;
          _attachedFileName = name;
          _attachedFileType = fileType;
          _attachedFileSize = size;
        });

        if (fileType == 'txt') {
          try {
            final content = await file.readAsString();
            if (!mounted || !_privateMedia.lease.isCurrent || _showTask2Completion) return;
            if (content.trim().isNotEmpty) {
              _textController.text = [_textController.text, content.trim()]
                  .where((part) => part.isNotEmpty)
                  .join('\n\n');
              _onTextChanged(_textController.text);
            }
          } catch (_) {}
        }

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.description_rounded,
                      color: Colors.white, size: AppDimensions.iconSmall),
                  const SizedBox(width: AppSpace.s8),
                  Expanded(
                    child: Text('Đã tải tài liệu: $name ($fileType)'),
                  ),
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
            content: Text('Không thể chọn tài liệu. Vui lòng thử lại!'),
            backgroundColor: Color(0xFFEF4444),
          ),
        );
      }
    }
  }

  void _removeAttachment() {
    setState(() {
      _attachedFile = null;
      _attachedFileName = null;
      _attachedFileType = null;
      _attachedFileSize = null;
    });
  }

  Future<void> _extractTextFromAttachment() async {
    if (_attachedFile == null) return;

    if (_attachedFileType == 'image') {
      setState(() => _isExtractingText = true);
      try {
        final extracted = await _aiService.extractTextFromImage(_attachedFile!);
        if (mounted) {
          if (extracted != null && extracted.trim().isNotEmpty) {
            if (_textController.text.trim().isNotEmpty) {
              _textController.text =
                  '${_textController.text}\n\n${extracted.trim()}';
            } else {
              _textController.text = extracted.trim();
            }
            _onTextChanged(_textController.text);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Row(
                  children: [
                    Icon(Icons.auto_awesome_rounded,
                        color: Colors.white, size: AppDimensions.iconSmall),
                    SizedBox(width: AppSpace.s8),
                    Expanded(
                        child: Text(
                            'AI OCR đã trích xuất bài viết thành công! Hãy kiểm tra và chỉnh sửa bên dưới.')),
                  ],
                ),
                backgroundColor: Color(0xFF10B981),
                behavior: SnackBarBehavior.floating,
              ),
            );
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                    'Không thể nhận diện chữ viết trong ảnh. Vui lòng thử ảnh rõ nét hơn hoặc gõ trực tiếp.'),
                backgroundColor: Color(0xFFEF4444),
              ),
            );
          }
        }
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(AiException.messageFor(error)),
              backgroundColor: const Color(0xFFEF4444),
            ),
          );
        }
      } finally {
        if (mounted) setState(() => _isExtractingText = false);
      }
    } else if (_attachedFileType == 'txt') {
      try {
        final content = await _attachedFile!.readAsString();
        if (!mounted || !_privateMedia.lease.isCurrent || _showTask2Completion) return;
        if (content.trim().isNotEmpty) {
          _textController.text = [_textController.text, content.trim()]
              .where((part) => part.isNotEmpty)
              .join('\n\n');
          _onTextChanged(_textController.text);
        }
      } catch (_) {}
    } else {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Wrap(
            runSpacing: AppSpace.s8,
            children: [
              Icon(
                _attachedFileType == 'pdf'
                    ? Icons.picture_as_pdf_rounded
                    : Icons.article_rounded,
                color: _attachedFileType == 'pdf'
                    ? const Color(0xFFEF4444)
                    : AppColors.of(context).primary,
                size: AppDimensions.iconMedium,
              ),
              const SizedBox(width: AppSpace.s8),
              Text('Tài liệu đã đính kèm',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium!
                      .copyWith(fontWeight: FontWeight.bold)),
            ],
          ),
          content: Text(
            'Tệp ${_attachedFileName ?? "tài liệu"} đã được đính kèm vào bài nộp.\n\n'
            'Hãy sao chép nội dung bài viết vào ô nhập bên dưới.',
            style: Theme.of(context)
                .textTheme
                .bodyMedium!
                .copyWith(color: AppColors.of(context).onSurface, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('Đã hiểu',
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.of(context).primary)),
            ),
          ],
        ),
      );
    }
  }

  bool get _canEvaluateRubric => _rubricAvailable && _canSubmit &&
      !_confirmingRubric && _task2PracticeWords >= _rubricMinimum &&
      _textController.text.trim().length <= 16000;

  Future<void> _evaluateEssayWithAI() async {
    if (!_canEvaluateRubric) return;
    _editorFocus.unfocus();
    final text = _textController.text.trim();
    // Consent covers only this exact draft, not attachments or future essays.
    setState(() => _confirmingRubric = true);
    bool confirmed = false;
    // Consent is a one-shot decision. A stale callback from the closing
    // dialog must never close the underlying editor or change the decision.
    var responded = false;
    void respond(BuildContext dialogContext, bool result) {
      if (responded ||
          !dialogContext.mounted ||
          ModalRoute.of(dialogContext)?.isCurrent != true ||
          (result && !_lease.isCurrent)) {
        return;
      }
      responded = true;
      Navigator.of(dialogContext).pop(result);
    }
    try {
      confirmed = (await showDialog<bool>(
        context: context,
        builder: (ctx) => ListenableBuilder(
          listenable: _lease.scope,
          builder: (_, __) => AlertDialog(
            title: const Text('Gửi bài viết để AI nhận xét?'),
            content: Text(_lease.isCurrent
                ? 'Gửi nội dung đề và bài viết đang nhập tới dịch vụ Gemini để ước tính theo 4 tiêu chí. Không gửi tệp đính kèm. Kết quả chỉ để luyện tập, không phải điểm IELTS chính thức.'
                : 'Phiên viết đã kết thúc vì tài khoản thay đổi.'),
            actions: [
              TextButton(onPressed: () => respond(ctx, false),
                  child: const Text('Hủy')),
              if (_lease.isCurrent)
                FilledButton(onPressed: () => respond(ctx, true),
                    child: const Text('Đồng ý và chấm bài')),
            ],
          ),
        ),
      )) == true;
    } finally {
      if (mounted) setState(() => _confirmingRubric = false);
    }
    if (!mounted || !confirmed || !_canEvaluateRubric ||
        text != _textController.text.trim()) {
      return;
    }

    final running = _isTimerRunning;
    setState(() {
      _isEvaluating = true;
      _isTimerRunning = false;
      _evaluationResult = null;
      _rubricError = null;
    });
    try {
      final result = await _rubric.evaluate(prompt: widget.prompt, essay: text);
      if (!mounted || !_lease.isCurrent ||
          text != _textController.text.trim()) {
        return;
      }
      setState(() => _evaluationResult = result);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_lease.isCurrent) return;
        final report = _reportKey.currentContext;
        if (report != null) Scrollable.ensureVisible(report);
      });
    } catch (error) {
      if (mounted && _lease.isCurrent && text == _textController.text.trim()) {
        setState(() => _rubricError = AiException.messageFor(error));
      }
    } finally {
      if (mounted && _lease.isCurrent) {
        setState(() {
          _isEvaluating = false;
          _isTimerRunning = running;
        });
      }
    }
  }

  bool get _canSubmit =>
      !_isPreview && !_showTask2Completion && _lease.isCurrent && !_isEvaluating && !_confirmingRubric &&
      !_isExtractingText && !_reviewingLocally && _wordCount > 0;

  Future<void> _submitEssay() async {
    if (!_canSubmit) return;
    _editorFocus.unfocus();
    final running = _isTimerRunning;
    setState(() {
      _reviewingLocally = true;
      _isTimerRunning = false;
    });
    try {
      // Local review does not wait for asynchronous catalogue verification.
      // Reopen to retry unknown evidence; the completion write itself always
      // verifies the canonical prompt again before saving.
      if (_isTask2 && !_task2StatusKnown) unawaited(_loadTask2Completion());
      if (!mounted || !_lease.isCurrent) return;
      final submittedEssay = _textController.text.trim();
      final reviewedWords = _isTask2 ? _task2PracticeWords : _wordCount;
      // The dialog may still have two queued actions from one rendered frame.
      // Resolve this dialog once; a stale action must not pop the editor.
      var responded = false;
      void respond(BuildContext dialogContext, bool? result) {
        if (responded ||
            !dialogContext.mounted ||
            ModalRoute.of(dialogContext)?.isCurrent != true) {
          return;
        }
        responded = true;
        Navigator.of(dialogContext).pop(result);
      }

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => ListenableBuilder(
          listenable: _lease.scope,
          builder: (_, __) {
            final current = _lease.isCurrent;
            return AlertDialog(
              title: Text(current ? 'Xem lại bài viết' : 'Phiên viết đã kết thúc'),
              scrollable: true,
              content: current
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('$reviewedWords từ · Mục tiêu ${widget.prompt.minWords} từ'),
                        const SizedBox(height: 4),
                        Text(reviewedWords >= widget.prompt.minWords
                            ? 'Đạt mục tiêu số từ'
                            : 'Còn ${widget.prompt.minWords - reviewedWords} từ để đạt mục tiêu'),
                        const SizedBox(height: 12),
                        Text(_evaluationResult == null
                            ? 'Chưa có chấm điểm hay nhận xét AI.'
                            : 'Đã có nhận xét AI cho bản nháp này. Kết quả chỉ để luyện tập, chưa lưu điểm.'),
                        if (widget.prompt.originalChart case final chart?) ...[
                          const SizedBox(height: 12),
                          if (_isCurrentOriginal)
                            WritingOriginalLocalReview(
                              visual: chart,
                              essay: _textController.text.trim(),
                            )
                          else
                            Text(chart.reviewHint),
                        ],
                        if (_isCurrentOriginal) ...[
                          const SizedBox(height: 12),
                          Text(_originalCompletionConfirmed
                              ? 'Đề này đã có xác nhận hoàn thành trên thiết bị này. Bản nháp hiện tại không được chấm điểm.'
                              : _lease.owner == null
                                  ? 'Đăng nhập để lưu xác nhận hoàn thành.'
                                  : _wordCount < widget.prompt.minWords
                                      ? 'Đạt mục tiêu số từ để xác nhận hoàn thành.'
                                      : 'Xác nhận sẽ lưu tiến độ trên thiết bị này, không lưu bài viết hoặc điểm.'),
                        ],
                        if (_task2Fingerprint != null) ...[
                          const SizedBox(height: 12),
                          Text(!_task2StatusKnown
                              ? 'Chưa đọc được tiến độ trên thiết bị. Mở Nộp bài để thử lại.'
                              : _task2CompletionConfirmed
                                  ? 'Đề này đã có xác nhận hoàn thành trên thiết bị này. Bản nháp hiện tại không được chấm điểm.'
                                  : _lease.owner == null
                                      ? 'Đăng nhập để lưu xác nhận hoàn thành.'
                                      : reviewedWords < widget.prompt.minWords
                                          ? 'Đạt mục tiêu số từ để xác nhận hoàn thành.'
                                          : 'Xác nhận sẽ lưu tiến độ trên thiết bị này, không lưu bài viết hoặc điểm.'),
                        ],
                        const Divider(height: 24),
                        SelectableText(_textController.text.trim()),
                      ],
                    )
                  : const Text('Tài khoản đã thay đổi.'),
              actions: [
                TextButton(
                  onPressed: () => respond(ctx, null),
                  child: Text(current ? 'Sửa bài' : 'Đóng'),
                ),
                if (current && (_canConfirmOriginal || _canConfirmCloudTask2))
                  FilledButton(
                    onPressed: () => respond(ctx, true),
                    child: const Text('Xác nhận hoàn thành'),
                  ),
              ],
            );
          },
        ),
      );
      if (confirmed == true && mounted && _lease.isCurrent) {
        if (_isCurrentOriginal) {
          await _confirmOriginalCompletion();
        } else {
          await _confirmCloudTask2Completion(submittedEssay);
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _reviewingLocally = false;
          _isTimerRunning = !_showTask2Completion && running;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = _isPreview;
    // A missing-chart Task 1 has no editor or submission. The route may also
    // be occupied by a local review/confirmation or a read-only AI wait.
    // The exercise's own stopwatch is deliberately independent of this phase.
    return StudyTimeRoutePhase(
      active: _lease.isCurrent && !preview && !_showTask2Completion && !_isEvaluating &&
          !_reviewingLocally && !_confirmingRubric,
      child: _buildPracticePage(context, preview: preview),
    );
  }

  Future<void> _requestLeavePractice() async {
    if (_leavingPractice || !_lease.isCurrent || !mounted ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _leavingPractice = true;
    var responded = false;
    void respond(BuildContext dialogContext, bool result) {
      if (responded || !dialogContext.mounted ||
          ModalRoute.of(dialogContext)?.isCurrent != true ||
          (result && !_lease.isCurrent)) {
        return;
      }
      responded = true;
      Navigator.of(dialogContext).pop(result);
    }

    try {
      final discard = await showDialog<bool>(
        context: context,
        builder: (ctx) => ListenableBuilder(
          listenable: _lease.scope,
          builder: (_, __) => AlertDialog(
            title: Text(_lease.isCurrent ? 'Rời bài viết?' : 'Phiên viết đã kết thúc'),
            content: Text(!_lease.isCurrent
                ? 'Tài khoản đã thay đổi.'
                : widget.onDraftChanged == null
                    ? 'Bản nháp chỉ có trên màn hình này và sẽ mất khi bạn rời đi.'
                    : 'Bản nháp văn bản được giữ đến khi bạn rời danh sách đề. Tệp đính kèm sẽ không được giữ.'),
            actions: [
              TextButton(
                onPressed: () => respond(ctx, false),
                child: Text(_lease.isCurrent ? 'Viết tiếp' : 'Đóng'),
              ),
              if (_lease.isCurrent)
                TextButton(
                  onPressed: () => respond(ctx, true),
                  child: const Text('Rời bài'),
                ),
            ],
          ),
        ),
      );
      if (discard == true && mounted && _lease.isCurrent &&
          ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    } finally {
      _leavingPractice = false;
    }
  }

  Widget _buildPracticePage(BuildContext context, {required bool preview}) {
    if (!_lease.isCurrent) {
      return Scaffold(
        appBar: AppBar(title: const Text('Luyện viết IELTS')),
        body: const Center(child: Text('Phiên viết đã kết thúc vì tài khoản thay đổi.')),
      );
    }
    final minutes = (_elapsedSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (_elapsedSeconds % 60).toString().padLeft(2, '0');
    final minWords = widget.prompt.minWords;
    final isWordCountMet = _displayedWordCount >= minWords;

    return PopScope(
        canPop: _wordCount == 0 && _attachedFile == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(_requestLeavePractice());
        },
        child: Scaffold(
          backgroundColor: AppColors.backgroundOf(context),
          appBar: AppBar(
            backgroundColor: AppColors.of(context).surface,
            elevation: 0.5,
            leading: const AppBackButton(),
            title: Text(
                widget.prompt.taskType == WritingTaskType.task1
                    ? (preview ? 'Task 1 · Xem trước' : 'Task 1')
                    : 'Task 2 · Bài luận',
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
            actions: [
              if (!preview && !_showTask2Completion)
                IconButton(
                  tooltip: _isTimerRunning
                      ? 'Tạm dừng đồng hồ'
                      : 'Tiếp tục đồng hồ',
                  onPressed: () =>
                      setState(() => _isTimerRunning = !_isTimerRunning),
                  icon: Icon(_isTimerRunning
                      ? Icons.pause_circle_outline_rounded
                      : Icons.play_circle_outline_rounded),
                ),
              if (!preview && !_showTask2Completion)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Text('$minutes:$seconds',
                        key: const ValueKey('writing-elapsed-time'),
                        style: Theme.of(context).textTheme.labelMedium),
                  ),
                ),
            ],
          ),
          bottomNavigationBar: preview
              ? null
              : Padding(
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
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                          child: SizedBox(
                            width: double.infinity,
                            child: _showTask2Completion
                                ? _buildTask2CompletionActions()
                                : _buildSubmitButton(),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
          body: ResponsiveContent(
              child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_task2CompletionConfirmed) ...[
                  _buildTask2Confirmation(),
                  const SizedBox(height: AppSpace.s12),
                ],
                // 1. Prompt Card
                _buildPromptCard(),
                const SizedBox(height: AppSpace.s12),
                if (_showTask2Completion && _textController.text.trim().isNotEmpty)
                  _buildConfirmedDraft(),

                if (!preview && !_showTask2Completion) ...[
                  if (!_rubricAvailable)
                    Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(_task2CompletionConfirmed
                            ? 'Chấm chữa bằng AI hiện chưa khả dụng. Bài viết chỉ dùng để tự xem lại.'
                            : 'Chấm chữa bằng AI hiện chưa khả dụng. Nộp bài chỉ để tự xem lại.')),
                  if (_rubricAvailable)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text('Thử chấm Writing Task 2 theo 4 tiêu chí. Cần tối thiểu $_rubricMinimum từ; kết quả chỉ là ước tính luyện tập.'),
                    ),
                  ExpansionTile(
                      dense: true,
                      tilePadding: EdgeInsets.zero,
                      leading: const Icon(Icons.attach_file),
                      title: const Text('Đính kèm tài liệu'),
                      children: [_buildAttachmentToolbar()]),
                  if (_attachedFile != null) ...[
                    const SizedBox(height: 10),
                    _buildAttachmentPreviewCard(),
                  ],
                  const SizedBox(height: AppSpace.s12),

                  // 3. Editor Toolbar (Word count, Font Family, Font Size)
                  _buildEditorToolbar(isWordCountMet, minWords),
                  const SizedBox(height: AppSpace.s8),

                  // 4. Essay Text Area
                  _buildEditorTextArea(),
                  const SizedBox(height: 14),

                  if (_rubricAvailable) ...[
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _canEvaluateRubric ? _evaluateEssayWithAI : null,
                      icon: _isEvaluating
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CustomLoading(strokeWidth: 2,
                                  color: AppColors.of(context).primary))
                          : const Icon(Icons.auto_awesome_outlined),
                      label: Text(_isEvaluating ? 'Đang chấm AI…' :
                          (_rubricError != null
                              ? 'Thử chấm AI lại' : 'Chấm bài bằng AI')),
                    ),
                    if (_rubricError != null)
                      Text('Chưa có điểm AI: $_rubricError. Bản nháp vẫn còn.',
                          style: TextStyle(color: AppColors.of(context).error)),
                  ],
                  // 5. AI Evaluation Report Result Card
                  if (_evaluationResult != null) ...[
                    const SizedBox(height: AppSpace.s16),
                    Wrap(key: _reportKey, spacing: 8, children: [
                      OutlinedButton(
                          onPressed: () {
                            setState(() => _evaluationResult = null);
                            _editorFocus.requestFocus();
                          },
                          child: const Text('Sửa bài')),
                      TextButton(
                          onPressed: () => Navigator.maybePop(context),
                          child: const Text('Chọn đề khác')),
                    ]),
                    _buildEvaluationReport(_evaluationResult!),
                  ],
                ],
              ],
            ),
          )),
        ));
  }

  Widget _buildTask2Confirmation() {
    final colors = AppColors.of(context);
    final draft = _textController.text.trim();
    return Container(
      key: const ValueKey('writing-task2-confirmed'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.button),
        border: Border.all(color: colors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.check_circle_outline, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(child: Text('Đã xác nhận hoàn thành',
                  style: Theme.of(context).textTheme.titleMedium)),
            ],
          ),
          const SizedBox(height: 8),
          const Text('Xác nhận tự luyện trên thiết bị này, không phải điểm IELTS. '
              'Xác nhận không lưu bài viết hay điểm.'),
          if (_editingConfirmedTask2) ...[
            const SizedBox(height: 8),
            const Text('Đang sửa bản nháp. Xác nhận trước đó không thay đổi.'),
            TextButton(
              onPressed: _reviewingLocally || _isEvaluating ||
                  _confirmingRubric || _isExtractingText
                  ? null : _finishEditingConfirmedTask2,
              child: const Text('Dừng chỉnh sửa'),
            ),
          ] else ...[
            const SizedBox(height: 12),
            if (draft.isNotEmpty) ...[
              Text('Bản nháp hiện tại · $_task2PracticeWords từ',
                  style: Theme.of(context).textTheme.titleSmall),
            ] else
              const Text('Không có bản nháp trong phiên này.'),
          ],
        ],
      ),
    );
  }

  Widget _buildConfirmedDraft() => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.of(context).surface,
      borderRadius: BorderRadius.circular(AppRadius.button),
      border: Border.all(color: AppColors.of(context).outline),
    ),
    child: SelectableText(_textController.text.trim()),
  );

  Widget _buildTask2CompletionActions() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      FilledButton(
        onPressed: () => Navigator.maybePop(context),
        child: const Text('Về danh sách đề'),
      ),
      TextButton(
        onPressed: _editConfirmedTask2,
        child: const Text('Sửa bản nháp'),
      ),
    ],
  );

  Widget _buildSubmitButton() {
    final colors = AppColors.of(context);
    return ElevatedButton.icon(
      key: const ValueKey('writing-submit-essay'),
      onPressed: _canSubmit ? _submitEssay : null,
      icon: const Icon(Icons.send_rounded, size: AppDimensions.iconSmall),
      label: Text(_task2CompletionConfirmed ? 'Xem lại bài viết' : 'Nộp bài'),
      style: ElevatedButton.styleFrom(
        backgroundColor: LearnHub.green,
        foregroundColor: LearnHub.ink,
        disabledBackgroundColor: colors.surfaceContainerHighest,
        disabledForegroundColor: colors.onSurfaceVariant,
        minimumSize: const Size(0, 48),
        elevation: 0,
      ),
    );
  }

  Widget _buildPromptCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.of(context).outline, width: 1.5),
        boxShadow: const [
          AppColors.cardShadow,
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpace.s8,
            runSpacing: AppSpace.s8,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(
                  color: AppColors.of(context).primaryContainer,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  widget.prompt.categoryLabel,
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.of(context).primary),
                ),
              ),
              if (!_isPreview && !_showTask2Completion && widget.prompt.aiBrainstorm != null)
                InkWell(
                  onTap: _showBrainstormModal,
                  child: Wrap(
                    runSpacing: AppSpace.s8,
                    children: [
                      const Icon(Icons.lightbulb_rounded,
                          size: AppDimensions.iconExtraSmall,
                          color: Color(0xFFD97706)),
                      const SizedBox(width: AppSpace.s4),
                      Text(
                        'Xem dàn ý tham khảo',
                        style: Theme.of(context)
                            .textTheme
                            .labelMedium!
                            .copyWith(
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFFD97706)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(widget.prompt.title,
              style: Theme.of(context).textTheme.titleMedium),
          Text(
              'Tối thiểu ${widget.prompt.minWords} từ • ${widget.prompt.timeMinutes} phút'),
          const SizedBox(height: 12),
          Text(
            widget.prompt.promptText,
            style: Theme.of(context).textTheme.bodyLarge!.copyWith(
                  color: AppColors.of(context).onSurface,
                  height: 1.4,
                ),
          ),
          if (widget.prompt.originalChart case final chart?) ...[
            const SizedBox(height: 16),
            WritingOriginalChart(
                key: const ValueKey('writing-original-visual'), chart: chart),
          ],
          if (_isPreview)
            const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                    'Nguồn đề chưa có hình biểu đồ/bản đồ đã xác minh. Đề này chỉ có thể xem trước.')),
        ],
      ),
    );
  }

  Widget _buildAttachmentToolbar() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
            'TXT tự nhập vào bài viết. Với Word và PDF, hãy sao chép nội dung vào ô viết.',
            style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: AppSpace.s8),
        if (_ocrAvailable) ...[
// 1. Chụp ảnh camera
          OutlinedButton.icon(
            onPressed: () => _pickImage(ImageSource.camera),
            icon: const Icon(Icons.camera_alt_outlined,
                size: AppDimensions.iconExtraSmall),
            label: Text('Chụp ảnh',
                style: Theme.of(context)
                    .textTheme
                    .labelMedium!
                    .copyWith(fontWeight: FontWeight.w600)),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.of(context).onSurface,
              side: BorderSide(color: AppColors.of(context).outlineVariant),
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button)),
            ),
          ),
          const SizedBox(height: 6),
          // 2. Chọn ảnh thư viện
          OutlinedButton.icon(
            onPressed: () => _pickImage(ImageSource.gallery),
            icon: const Icon(Icons.photo_library_outlined,
                size: AppDimensions.iconExtraSmall),
            label: Text('Chọn ảnh',
                style: Theme.of(context)
                    .textTheme
                    .labelMedium!
                    .copyWith(fontWeight: FontWeight.w600)),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.of(context).onSurface,
              side: BorderSide(color: AppColors.of(context).outlineVariant),
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button)),
            ),
          ),
          const SizedBox(height: 6),
        ],
// 3. Chọn file Word / PDF
        ElevatedButton.icon(
          onPressed: _pickDocument,
          icon: const Icon(Icons.upload_file_rounded,
              size: AppDimensions.iconExtraSmall, color: Colors.white),
          label: Text('Word / PDF / TXT',
              style: Theme.of(context)
                  .textTheme
                  .labelMedium!
                  .copyWith(fontWeight: FontWeight.w600)),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.of(context).primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.button)),
            elevation: 0,
          ),
        ),
      ],
    );
  }

  Widget _buildAttachmentPreviewCard() {
    if (_attachedFile == null) return const SizedBox.shrink();

    IconData typeIcon = Icons.article_rounded;
    Color typeColor = AppColors.of(context).primary;
    String typeLabel = 'Word';

    if (_attachedFileType == 'image') {
      typeIcon = Icons.image_rounded;
      typeColor = const Color(0xFF10B981);
      typeLabel = 'Ảnh bài làm';
    } else if (_attachedFileType == 'pdf') {
      typeIcon = Icons.picture_as_pdf_rounded;
      typeColor = const Color(0xFFEF4444);
      typeLabel = 'PDF';
    } else if (_attachedFileType == 'txt') {
      typeIcon = Icons.description_rounded;
      typeColor = AppColors.of(context).onSurfaceVariant;
      typeLabel = 'TXT';
    }

    final fileSizeStr =
        _attachedFileSize != null ? _formatFileSize(_attachedFileSize!) : '';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.of(context).surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.of(context).outline, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Thumbnail or icon
              if (_attachedFileType == 'image')
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Image.file(
                    _attachedFile!,
                    width: 42,
                    height: 42,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      width: 42,
                      height: 42,
                      color: AppColors.of(context).outlineVariant,
                      child: Icon(typeIcon,
                          color: typeColor, size: AppDimensions.iconMedium),
                    ),
                  ),
                )
              else
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: typeColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(typeIcon,
                      color: typeColor, size: AppDimensions.iconMedium),
                ),
              const SizedBox(width: 10),
              // File info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _attachedFileName ?? 'Tệp đính kèm',
                      style: Theme.of(context).textTheme.titleSmall!.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppColors.of(context).onSurface,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      runSpacing: AppSpace.s8,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: typeColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            typeLabel,
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: typeColor,
                                ),
                          ),
                        ),
                        if (fileSizeStr.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Text(
                            fileSizeStr,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall!
                                .copyWith(
                                    color:
                                        AppColors.of(context).onSurfaceVariant),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              // Remove button
              IconButton(
                icon: Icon(Icons.close_rounded,
                    size: AppDimensions.iconSmall,
                    color: AppColors.of(context).onSurfaceVariant),
                onPressed: _removeAttachment,
                tooltip: 'Xóa tệp đính kèm',
              ),
            ],
          ),
          // OCR Extraction button for image
          if (_attachedFileType == 'image') ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed:
                    _isExtractingText ? null : _extractTextFromAttachment,
                icon: _isExtractingText
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child:
                            CustomLoading(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.auto_awesome_rounded,
                        size: AppDimensions.iconExtraSmall,
                        color: Colors.white),
                label: Text(
                  _isExtractingText
                      ? ''
                      : 'Trích xuất nội dung từ ảnh (AI OCR)',
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall!
                      .copyWith(fontWeight: FontWeight.w600),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.button)),
                  elevation: 0,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEditorToolbar(bool isWordCountMet, int minWords) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.of(context).outline, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: AppSpace.s4,
            runSpacing: AppSpace.s4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
          // Word count indicator
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: isWordCountMet
                  ? AppTheme.successContainer
                  : AppTheme.tintAmberBg,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '$_displayedWordCount / $minWords từ',
              style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: isWordCountMet
                        ? AppTheme.tintGreenText
                        : AppTheme.tintAmberText,
                  ),
            ),
          ),

          // Font family switch
          GestureDetector(
            onTap: () {
              setState(() {
                if (_fontFamily == 'Inter') {
                  _fontFamily = 'Serif';
                } else if (_fontFamily == 'Serif') {
                  _fontFamily = 'Mono';
                } else {
                  _fontFamily = 'Inter';
                }
              });
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.of(context).surfaceContainerHigh,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                _fontFamily,
                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurfaceVariant),
              ),
            ),
          ),
          const SizedBox(width: AppSpace.s8),
          // Font size buttons
          IconButton(
            icon: const Icon(Icons.remove_rounded,
                size: AppDimensions.iconExtraSmall),
            constraints: const BoxConstraints(),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            onPressed: () {
              if (_fontSize > 12) setState(() => _fontSize -= 1);
            },
          ),
          Text('${_fontSize.toInt()}px',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall!
                  .copyWith(color: AppColors.of(context).onSurfaceVariant)),
          IconButton(
            icon: const Icon(Icons.add_rounded,
                size: AppDimensions.iconExtraSmall),
            constraints: const BoxConstraints(),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            onPressed: () {
              if (_fontSize < 20) setState(() => _fontSize += 1);
            },
          ),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            key: const ValueKey('writing-word-progress'),
            value: minWords > 0
                ? (_displayedWordCount / minWords).clamp(0.0, 1.0).toDouble()
                : 0,
            minHeight: 6,
            semanticsLabel: 'Số từ so với mục tiêu: $_displayedWordCount / $minWords từ',
            color: AppColors.of(context).primary,
            backgroundColor: AppColors.of(context).surfaceContainerHighest,
          ),
        ],
      ),
    );
  }

  Widget _buildEditorTextArea() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          decoration: BoxDecoration(
            color: AppColors.of(context).surface,
            borderRadius: BorderRadius.circular(12),
            border:
                Border.all(color: AppColors.of(context).outline, width: 1.5),
          ),
          child: TextField(
            controller: _textController,
            onChanged: _onTextChanged,
            focusNode: _editorFocus,
            readOnly: _isEvaluating || _reviewingLocally,
            minLines: 6,
            maxLines: 15,
            style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                  fontSize: _fontSize,
                  fontFamily: _fontFamily == 'Mono'
                      ? 'monospace'
                      : _fontFamily == 'Serif'
                          ? 'serif'
                          : null,
                  height: 1.5,
                  color: AppColors.of(context).onSurface,
                ),
            decoration: InputDecoration(
              hintText:
                  'Nhập bài viết của bạn tại đây (tối thiểu ${widget.prompt.minWords} từ)...',
              hintStyle: Theme.of(context)
                  .textTheme
                  .bodyMedium!
                  .copyWith(color: AppColors.of(context).onSurfaceVariant),
              contentPadding: const EdgeInsets.all(16),
              border: InputBorder.none,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEvaluationReport(WritingRubricFeedback result) {
    final colors = AppColors.of(context);
    final type = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outline, width: 1.5),
        boxShadow: const [AppColors.cardShadow],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Kết quả AI • $_task2PracticeWords từ', style: type.titleMedium),
          const SizedBox(height: 8),
          Text('Ước tính ${result.practiceEstimate.toStringAsFixed(1)}/9',
              style: type.headlineSmall),
          const SizedBox(height: 6),
          const Text(WritingRubricFeedback.notice),
          const SizedBox(height: 12),
          Text(result.generalFeedback),
          const SizedBox(height: 16),
          Text('Chi tiết 4 tiêu chí', style: type.titleSmall),
          for (final criterion in result.criteria)
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colors.outline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${criterion.label} · ${criterion.score.toStringAsFixed(1)}/9',
                      style: type.titleSmall),
                  const SizedBox(height: 6),
                  Text('Trích bài viết: “${criterion.evidence}”'),
                  const SizedBox(height: 6),
                  Text(criterion.feedback),
                ],
              ),
            ),
          if (result.corrections.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Gợi ý sửa câu', style: type.titleSmall),
            for (final correction in result.corrections)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Câu gốc: ${correction.originalSentence}'),
                    Text('Gợi ý: ${correction.correctedSentence}'),
                    Text(correction.explanation),
                    const Divider(),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 8),
          const Text('Chỉ hiển thị trong phiên viết này; chưa lưu điểm vào tiến độ.'),
        ],
      ),
    );
  }
}
