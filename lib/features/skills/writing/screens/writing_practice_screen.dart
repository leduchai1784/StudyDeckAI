import '../../../../core/widgets/custom_loading.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../core/storage/scoped_temporary_files.dart';
import '../../../../core/storage/user_scope.dart';
import '../../../ai_tutor/services/ai_error.dart';
import '../../../ai_tutor/services/ai_evaluation_parser.dart';
import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../app/theme.dart';
import '../models/writing_model.dart';
import '../../../ai_tutor/services/gemini_ai_tutor_service.dart';
import '../../../../shared/widgets/app_back_button.dart';

class WritingPracticeScreen extends StatefulWidget {
  final WritingPrompt prompt;
  final String initialDraft;
  final ValueChanged<String>? onDraftChanged;

  const WritingPracticeScreen({
    super.key,
    required this.prompt,
    this.initialDraft = '',
    this.onDraftChanged,
  });

  @override
  State<WritingPracticeScreen> createState() => _WritingPracticeScreenState();
}

class _WritingPracticeScreenState extends State<WritingPracticeScreen> {
  final _lease = UserScope.instance.capture();
  final ScopedTemporaryFiles _privateMedia = ScopedTemporaryFiles();
  final GeminiAiTutorService _aiService = GeminiAiTutorService();
  final TextEditingController _textController = TextEditingController();
  final _reportKey = GlobalKey();
  final _editorFocus = FocusNode();
  // The current gateway supports chat only. Keep in sync with WritingHubScreen.
  bool get _aiAvailable => false;
  static const _aiMinimum = 50;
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
  WritingEvaluationResult? _evaluationResult;

  // External Attachment state (Image OCR, Word, PDF)
  File? _attachedFile;
  String? _attachedFileName;
  String? _attachedFileType; // 'image', 'word', 'pdf', 'txt'
  int? _attachedFileSize;
  bool _isExtractingText = false;

  @override
  void initState() {
    super.initState();
    _textController.text = widget.initialDraft;
    _wordCount = _countWords(widget.initialDraft);
    _lease.scope.addListener(_accountChanged);
    _startTimer();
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
    setState(() => _wordCount = 0);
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

  static int _countWords(String text) =>
      text.trim().isEmpty ? 0 : text.trim().split(RegExp(r'\s+')).length;

  void _onTextChanged(String text) {
    if (!_lease.isCurrent) return;
    widget.onDraftChanged?.call(text);
    setState(() {
      _wordCount = _countWords(text);
      _evaluationResult = null;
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
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'docx', 'doc', 'txt'],
      );

      if (picked != null && picked.path != null) {
        final path = picked.path!;
        if (!mounted) return;
        final file = await _privateMedia.importFile(File(path));
        final name = picked.name;
        final size = await file.length();
        if (!mounted || !_privateMedia.lease.isCurrent) return;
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
            if (!mounted || !_privateMedia.lease.isCurrent) return;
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
        if (!mounted || !_privateMedia.lease.isCurrent) return;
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

  Future<void> _evaluateEssayWithAI() async {
    FocusScope.of(context).unfocus();
    // If text is too short but an image was attached and not yet OCR'd, auto OCR first
    if (_wordCount < _aiMinimum &&
        _attachedFile != null &&
        _attachedFileType == 'image') {
      await _extractTextFromAttachment();
    }

    if (!mounted) return;

    final text = _textController.text.trim();
    if (_wordCount < _aiMinimum) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Bài viết cần đạt tối thiểu 50 từ để Giám khảo AI chấm điểm!'),
          backgroundColor: Color(0xFFEF4444),
        ),
      );
      return;
    }

    setState(() {
      _isEvaluating = true;
    });

    try {
      final output = await _aiService.evaluateWriting(
          prompt: widget.prompt.promptText, text: text);
      if (!mounted || text != _textController.text.trim()) return;
      final result = AiEvaluationParser.writing(output,
          text: text,
          wordCount: _wordCount,
          task1: widget.prompt.taskType == WritingTaskType.task1);
      setState(() => _evaluationResult = result);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final report = _reportKey.currentContext;
        if (report != null) Scrollable.ensureVisible(report);
      });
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

  bool get _canSubmit {
    if (!_lease.isCurrent || _isEvaluating || _isExtractingText ||
        _reviewingLocally) {
      return false;
    }
    if (!_aiAvailable) return _wordCount > 0;
    return _wordCount >= _aiMinimum || _attachedFileType == 'image';
  }

  Future<void> _submitEssay() async {
    if (!_canSubmit) return;
    if (_aiAvailable) {
      await _evaluateEssayWithAI();
      return;
    }
    _editorFocus.unfocus();
    final running = _isTimerRunning;
    setState(() {
      _reviewingLocally = true;
      _isTimerRunning = false;
    });
    try {
      await showDialog<void>(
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
                        Text('$_wordCount từ · Mục tiêu ${widget.prompt.minWords} từ'),
                        const SizedBox(height: 12),
                        const Text('Chưa có chấm điểm hay nhận xét AI.'),
                        const Divider(height: 24),
                        SelectableText(_textController.text.trim()),
                      ],
                    )
                  : const Text('Tài khoản đã thay đổi.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(current ? 'Sửa bài' : 'Đóng'),
                ),
              ],
            );
          },
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _reviewingLocally = false;
          _isTimerRunning = running;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_lease.isCurrent) {
      return Scaffold(
        appBar: AppBar(title: const Text('Luyện viết IELTS')),
        body: const Center(child: Text('Phiên viết đã kết thúc vì tài khoản thay đổi.')),
      );
    }
    final minutes = (_elapsedSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (_elapsedSeconds % 60).toString().padLeft(2, '0');
    final minWords = widget.prompt.minWords;
    final isWordCountMet = _wordCount >= minWords;

    final preview = widget.prompt.taskType == WritingTaskType.task1 &&
        widget.prompt.imageUrl == null;
    return PopScope(
        canPop: _wordCount == 0 && _attachedFile == null,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          final discard = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Rời bài viết?'),
              content: Text(widget.onDraftChanged == null
                  ? 'Bản nháp chỉ có trên màn hình này và sẽ mất khi bạn rời đi.'
                  : 'Bản nháp văn bản được giữ đến khi bạn rời danh sách đề. Tệp đính kèm sẽ không được giữ.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Viết tiếp')),
                TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Rời bài')),
              ],
            ),
          );
          if (discard == true && context.mounted) Navigator.pop(context);
        },
        child: Scaffold(
          backgroundColor: AppColors.backgroundOf(context),
          appBar: AppBar(
            backgroundColor: AppColors.of(context).surface,
            elevation: 0.5,
            leading: const AppBackButton(),
            title: Text(
                widget.prompt.taskType == WritingTaskType.task1
                    ? 'Task 1'
                    : 'Task 2',
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
            actions: [
              // Timer badge (Tap to pause/resume)
              GestureDetector(
                onTap: () => setState(() => _isTimerRunning = !_isTimerRunning),
                child: Container(
                  margin:
                      const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: _isTimerRunning
                        ? AppColors.of(context).surfaceContainerHigh
                        : const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Wrap(
                    runSpacing: AppSpace.s8,
                    children: [
                      Icon(
                        _isTimerRunning
                            ? Icons.timer_outlined
                            : Icons.pause_circle_outline_rounded,
                        size: AppDimensions.iconExtraSmall,
                        color: _isTimerRunning
                            ? AppColors.of(context).onSurfaceVariant
                            : const Color(0xFFDC2626),
                      ),
                      const SizedBox(width: AppSpace.s4),
                      Text(
                        '$minutes:$seconds',
                        style:
                            Theme.of(context).textTheme.labelMedium!.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: _isTimerRunning
                                      ? AppColors.of(context).onSurface
                                      : const Color(0xFFDC2626),
                                ),
                      ),
                    ],
                  ),
                ),
              ),
              // Brainstorm icon button
              if (widget.prompt.aiBrainstorm != null)
                IconButton(
                  icon: const Icon(Icons.lightbulb_outline_rounded,
                      color: Color(0xFFD97706)),
                  tooltip: 'Dàn ý tham khảo',
                  onPressed: _showBrainstormModal,
                ),
            ],
          ),
          body: ResponsiveContent(
              child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Prompt Card
                _buildPromptCard(),
                const SizedBox(height: AppSpace.s12),

                if (!preview) ...[
                  if (!_aiAvailable)
                    const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: Text(
                            'Chấm chữa bằng AI hiện chưa khả dụng. Nộp bài để tự xem lại.')),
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

                  if (_evaluationResult == null)
                    ElevatedButton.icon(
                      onPressed: _canSubmit ? _submitEssay : null,
                      icon: _isEvaluating
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CustomLoading(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.send_rounded,
                              size: AppDimensions.iconSmall,
                              color: Colors.white),
                      label: Text(
                        _isEvaluating ? 'Đang phân tích…' : 'Nộp bài',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium!
                            .copyWith(fontWeight: FontWeight.bold),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.of(context).primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            vertical: 13, horizontal: 12),
                        shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.button)),
                        elevation: 0,
                      ),
                    ),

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
              if (widget.prompt.aiBrainstorm != null)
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
              style: Theme.of(context).textTheme.titleLarge),
          Text(
              'Tối thiểu ${widget.prompt.minWords} từ • ${widget.prompt.timeMinutes} phút'),
          const SizedBox(height: 12),
          Text(
            widget.prompt.promptText,
            style: Theme.of(context).textTheme.titleMedium!.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.of(context).onSurface,
                  height: 1.4,
                ),
          ),
          if (widget.prompt.taskType == WritingTaskType.task1 &&
              widget.prompt.imageUrl == null)
            const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                    'Nguồn đề chưa có hình biểu đồ/bản đồ. Đề này chỉ có thể xem trước.')),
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
        if (_aiAvailable) ...[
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
      child: Wrap(
        runSpacing: AppSpace.s8,
        children: [
          // Word count indicator
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: isWordCountMet
                  ? const Color(0xFFDCFCE7)
                  : const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '$_wordCount / $minWords từ',
              style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: isWordCountMet
                        ? const Color(0xFF15803D)
                        : const Color(0xFFB45309),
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
            readOnly: _isEvaluating,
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

  Widget _buildEvaluationReport(WritingEvaluationResult result) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF86EFAC), width: 1.5),
        boxShadow: const [
          AppColors.cardShadow,
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Overall Band Header
          Wrap(
            runSpacing: AppSpace.s8,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFA7F3D0)),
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
          const SizedBox(height: 14),

          Text(result.generalFeedback),
          const SizedBox(height: 14),
          // 4 Criteria Scores
          Text(
            'Chi tiết 4 tiêu chí chấm thi IELTS Writing:',
            style: Theme.of(context).textTheme.titleSmall!.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.of(context).onSurface),
          ),
          const SizedBox(height: AppSpace.s8),
          ...result.criteria.map((c) {
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.of(context).surfaceContainerLow,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                    color: AppColors.of(context).outline, width: 1.5),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.of(context).primary,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      c.score.toStringAsFixed(1),
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                          fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                  ),
                  const SizedBox(width: AppSpace.s8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${c.criterion} (${c.criterionVi})',
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium!
                              .copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.of(context).onSurface),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          c.feedback,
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
                ],
              ),
            );
          }),
          const SizedBox(height: 14),

          // Line by line corrections
          if (result.lineCorrections.isNotEmpty) ...[
            Text(
              'Sửa lỗi ngữ pháp & câu từ (Line-by-line):',
              style: Theme.of(context).textTheme.titleSmall!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.of(context).onSurface),
            ),
            const SizedBox(height: AppSpace.s8),
            ...result.lineCorrections.map((corr) {
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFECACA)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '❌ Câu gốc: "${corr.originalSentence}"',
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall!
                          .copyWith(color: const Color(0xFF991B1B)),
                    ),
                    const SizedBox(height: AppSpace.s4),
                    Text(
                      '✅ Sửa lại: "${corr.correctedSentence}"',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF166534)),
                    ),
                    const SizedBox(height: AppSpace.s4),
                    Text(
                      '💡 ${corr.explanation}',
                      style: Theme.of(context).textTheme.bodySmall!.copyWith(
                          color: AppColors.of(context).onSurfaceVariant),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: AppSpace.s12),
          ],

          // Upgraded Essay Sample
          Text(
            'Bài viết tham khảo:',
            style: Theme.of(context).textTheme.titleSmall!.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.of(context).onSurface),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF0FDF4),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF86EFAC)),
            ),
            child: Text(
              result.upgradedEssay,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium!
                  .copyWith(color: const Color(0xFF166534), height: 1.45),
            ),
          ),
        ],
      ),
    );
  }
}
