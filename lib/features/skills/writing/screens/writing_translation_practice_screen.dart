import 'package:shared_preferences/shared_preferences.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import 'package:flutter/material.dart';
import '../../../../app/theme.dart';
import '../../../../core/storage/user_scope.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../data/writing_translation_repository.dart';
import '../models/writing_translation_model.dart';

class WritingTranslationPracticeScreen extends StatefulWidget {
  final WritingTranslationExercise exercise;
  final int initialSentenceIndex;

  const WritingTranslationPracticeScreen({
    super.key,
    required this.exercise,
    this.initialSentenceIndex = 0,
  });

  @override
  State<WritingTranslationPracticeScreen> createState() =>
      _WritingTranslationPracticeScreenState();
}

class _WritingTranslationPracticeScreenState
    extends State<WritingTranslationPracticeScreen> {
  final WritingTranslationRepository _repository =
      WritingTranslationRepository.instance;
  final _feedback = GlobalKey();
  final _scroll = ScrollController();
  final _lease = UserScope.instance.capture();
  final _failedSaves = <int>{};
  bool _saving = false;
  late int _currentIndex;
  final TextEditingController _inputController = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  // Only submitted translations count. Editing a draft never changes the last comparison.
  final _attempts = <int, ({String text, bool? match})>{};
  final _drafts = <int, String>{};
  bool _showHint = false;

  // Submission state
  bool _isSubmitted = false;
  bool get _matchesReference => _attempts[_currentIndex]?.match == true;
  String get _lastSubmittedText => _attempts[_currentIndex]?.text ?? '';
  final _completedSentenceIndices = <int>{};

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialSentenceIndex.clamp(
      0,
      widget.exercise.sentences.isEmpty
          ? 0
          : widget.exercise.sentences.length - 1,
    );
    _loadProgress();
  }

  @override
  void dispose() {
    _scroll.dispose();
    _inputController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _loadProgress() async {
    try {
      final completed = await _repository
          .getCompletedSentenceIndices(widget.exercise.exerciseId);
      if (mounted && _lease.isCurrent) {
        setState(() {
          _completedSentenceIndices.addAll(completed);
        });
      }
    } catch (_) {
      // Keep any answers submitted while saved progress was loading.
    }
  }

  WritingTranslationSentence get _currentSentence =>
      widget.exercise.sentences[_currentIndex];

  String get _hint {
    final words = _currentSentence.answer.trim().split(RegExp(r'\s+'));
    if (words.length < 2) return 'Chú ý chủ ngữ và thì của động từ.';
    return '${words.take(words.length > 4 ? 2 : 1).join(" ")} …';
  }

  Future<void> _showSummary() async {
    final total = widget.exercise.sentences.length;
    final unit = widget.exercise.step == 5 ? 'đoạn' : 'câu';
    final indices = _attempts.keys.toList()..sort();
    final matches = _attempts.values.where((a) => a.match == true).length;
    final compared = _attempts.values.where((a) => a.match != null).length;
    final finish = await Navigator.push(
      context,
      MaterialPageRoute<bool>(
        builder: (ctx) => Scaffold(
          appBar: AppBar(title: const Text('Tổng kết')),
          body: ResponsiveContent(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  widget.exercise.title,
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                Text(
                  'Đã trả lời ${indices.length}/$total $unit',
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (compared > 0) Text('$matches/$compared bản dịch khớp mẫu'),
                Text(
                  'Chỉ tính lần gửi gần nhất của mỗi $unit trong lượt này. Đây là đối chiếu, không phải điểm số.',
                ),
                const SizedBox(height: 12),
                for (final i in indices)
                  Card(
                    margin: const EdgeInsets.only(bottom: 16),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${i + 1}. ${widget.exercise.sentences[i].vi}',
                            style: Theme.of(ctx).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Bạn đã gửi',
                            style: Theme.of(ctx).textTheme.labelMedium,
                          ),
                          Text(_attempts[i]!.text),
                          const SizedBox(height: 12),
                          Text(
                            'Bản dịch tham khảo',
                            style: Theme.of(ctx).textTheme.labelMedium,
                          ),
                          Text(
                            widget.exercise.sentences[i].answer.trim().isEmpty
                                ? 'Chưa có bản dịch tham khảo.'
                                : widget.exercise.sentences[i].answer,
                          ),
                        ],
                      ),
                    ),
                  ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Kết thúc lượt luyện'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (mounted && finish == true) Navigator.of(context).maybePop();
  }

  Future<void> _handleSubmit() async {
    if (_saving || _isSubmitted || !_lease.isCurrent) return;
    final sentenceIndex = _currentIndex;
    final input = _inputController.text.trim();
    if (input.isEmpty) return;

    _focusNode.unfocus();
    final normInput = _normalizeText(input);
    final normAnswer = _normalizeText(_currentSentence.answer);

    _attempts[sentenceIndex] = (
      text: input,
      match: normAnswer.isEmpty ? null : normInput == normAnswer,
    );

    setState(() => _isSubmitted = true);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final feedback = _feedback.currentContext;
      if (feedback != null) Scrollable.ensureVisible(feedback);
    });

    // Saved progress tracks reference matches. The session includes all sends.
    _failedSaves.remove(sentenceIndex);
    if (_matchesReference) await _saveMatch(sentenceIndex);
  }

  Future<void> _saveMatch(int sentenceIndex) async {
    if (_saving ||
        !_lease.isCurrent ||
        _attempts[sentenceIndex]?.match != true) {
      return;
    }
    setState(() => _saving = true);
    try {
      await _repository.markSentenceCompleted(
          widget.exercise.exerciseId, sentenceIndex);
      if (!mounted || !_lease.isCurrent) return;
      setState(() {
        _failedSaves.remove(sentenceIndex);
        _completedSentenceIndices.add(sentenceIndex);
      });
    } catch (_) {
      // Legacy preferences cache writes before the platform confirms them.
      // Discard an optimistic match so reopening cannot count a failed write.
      if (_lease.isCurrent) {
        try {
          final prefs = await SharedPreferences.getInstance();
          if (_lease.isCurrent) await prefs.reload();
        } catch (_) {
          // A read failure must still leave the original attempt retryable.
        }
      }
      if (mounted && _lease.isCurrent) {
        setState(() => _failedSaves.add(sentenceIndex));
      }
    } finally {
      if (mounted && _lease.isCurrent) setState(() => _saving = false);
    }
  }

  String _normalizeText(String text) {
    return text
        .toLowerCase()
        .replaceAll(RegExp(r'[^\w\s]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  void _goToSentence(int newIndex) {
    if (newIndex < 0 || newIndex >= widget.exercise.sentences.length) return;
    setState(() {
      _focusNode.unfocus();
      _scroll.jumpTo(0);
      _drafts[_currentIndex] = _inputController.text;
      _currentIndex = newIndex;
      _showHint = false;
      final attempt = _attempts[newIndex];
      _inputController.text = _drafts[newIndex] ?? '';
      _isSubmitted =
          attempt != null && attempt.text == _inputController.text.trim();
    });
  }

  void _showSentencePickerBottomSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.75,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    runSpacing: AppSpace.s8,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Text(
                        'Danh Sách ${widget.exercise.step == 5 ? 'Đoạn' : 'Câu'} (${widget.exercise.sentences.length} ${widget.exercise.step == 5 ? 'đoạn' : 'câu'})',
                        style:
                            Theme.of(context).textTheme.titleMedium!.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.of(context).onSurface,
                                ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close,
                            size: AppDimensions.iconSmall),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.s12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children:
                        List.generate(widget.exercise.sentences.length, (idx) {
                      final isCurrent = idx == _currentIndex;
                      final isCompleted =
                          _completedSentenceIndices.contains(idx);

                      Color bg = AppColors.of(context).surfaceContainerHigh;
                      Color textCol = AppColors.of(context).onSurfaceVariant;
                      Border? border;

                      if (isCompleted) {
                        bg = const Color(0xFFDCFCE7);
                        textCol = const Color(0xFF15803D);
                      }
                      if (isCurrent) {
                        bg = AppColors.of(context).primary;
                        textCol = Colors.white;
                        border = Border.all(
                            color: AppColors.of(context).primary, width: 2);
                      }

                      return InkWell(
                        onTap: () {
                          Navigator.pop(ctx);
                          _goToSentence(idx);
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          width: 44,
                          constraints: const BoxConstraints(minHeight: 44),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: bg,
                            borderRadius: BorderRadius.circular(8),
                            border: border,
                          ),
                          child: Text(
                            '${idx + 1}',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall!
                                .copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: textCol,
                                ),
                          ),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.exercise.sentences.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.exercise.title)),
        body: const ResponsiveContent(
            child: Center(child: Text('Chưa có câu hỏi cho bài tập này.'))),
      );
    }

    final total = widget.exercise.sentences.length;
    final progress = _attempts.length / total;

    return Scaffold(
      backgroundColor: AppColors.of(context).surfaceContainerLow,
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0.5,
        leading: const AppBackButton(),
        title: Text(widget.exercise.title,
            maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          TextButton.icon(
            onPressed: _showSentencePickerBottomSheet,
            icon: Icon(Icons.grid_view_rounded,
                size: AppDimensions.iconExtraSmall,
                color: AppColors.of(context).primary),
            label: Text(
              '${_currentIndex + 1}/$total',
              style: Theme.of(context).textTheme.titleSmall!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).primary,
                  ),
            ),
          ),
          const SizedBox(width: AppSpace.s8),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(3),
          child: LinearProgressIndicator(
            value: progress,
            backgroundColor: AppColors.of(context).outlineVariant,
            valueColor:
                AlwaysStoppedAnimation<Color>(AppColors.of(context).primary),
            minHeight: 3,
          ),
        ),
      ),
      body: ResponsiveContent(
          child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.exercise.bandTarget), const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.of(context).surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                          color: AppColors.of(context).outline, width: 1.5),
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
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: AppColors.of(context).primaryContainer,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                widget.exercise.step == 5
                                    ? 'ĐOẠN ${_currentIndex + 1} / $total'
                                    : 'CÂU ${_currentIndex + 1} / $total',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium!
                                    .copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.of(context).primary,
                                    ),
                              ),
                            ),
                            if (_completedSentenceIndices
                                .contains(_currentIndex))
                              Wrap(
                                runSpacing: AppSpace.s8,
                                children: [
                                  const Icon(Icons.check_circle_rounded,
                                      color: Color(0xFF16A34A),
                                      size: AppDimensions.iconExtraSmall),
                                  const SizedBox(width: AppSpace.s4),
                                  Text(
                                    'Đã khớp mẫu',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium!
                                        .copyWith(
                                          fontWeight: FontWeight.bold,
                                          color: const Color(0xFF16A34A),
                                        ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                        const SizedBox(height: AppSpace.s12),
                        Text(
                          _currentSentence.vi,
                          style:
                              Theme.of(context).textTheme.titleMedium!.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.of(context).onSurface,
                                    height: 1.4,
                                  ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  if (!_isSubmitted)
                    TextButton.icon(
                      icon: const Icon(Icons.lightbulb_outline),
                      onPressed: () => setState(() => _showHint = !_showHint),
                      label: Text(_showHint ? 'Ẩn gợi ý' : 'Gợi ý'),
                    ),
                  if (_showHint && !_isSubmitted)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(_hint),
                    ),

                  // 3. User Input Area
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.of(context).surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: AppColors.of(context).outline, width: 1.5),
                    ),
                    child: Column(
                      children: [
                        TextField(
                          controller: _inputController,
                          onChanged: (_) =>
                              setState(() => _isSubmitted = false),
                          focusNode: _focusNode,
                          minLines: 2,
                          maxLines: 5,
                          keyboardType: TextInputType.multiline,
                          textInputAction: TextInputAction.newline,
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium!
                              .copyWith(height: 1.4),
                          decoration: InputDecoration(
                            suffixIcon: IconButton(
                              tooltip: 'Gửi bản dịch',
                              onPressed: _isSubmitted ||
                                      _saving ||
                                      _inputController.text.trim().isEmpty
                                  ? null
                                  : _handleSubmit,
                              icon: const Icon(Icons.send_rounded),
                            ),
                            hintText: widget.exercise.step == 5
                                ? 'Nhập đoạn dịch tiếng Anh…'
                                : 'Nhập bản dịch tiếng Anh…',
                            hintStyle: Theme.of(context)
                                .textTheme
                                .bodyMedium!
                                .copyWith(
                                    color:
                                        AppColors.of(context).onSurfaceVariant),
                            contentPadding: const EdgeInsets.all(12),
                            border: InputBorder.none,
                          ),
                        ),
                        if (_inputController.text.isNotEmpty)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: () {
                                _inputController.clear();
                                _focusNode.requestFocus();
                                _showHint = false;
                                setState(() {
                                  _isSubmitted = false;
                                });
                              },
                              icon: Icon(Icons.clear_all_rounded,
                                  size: AppDimensions.iconExtraSmall,
                                  color:
                                      AppColors.of(context).onSurfaceVariant),
                              label: Text(
                                _isSubmitted ? 'Làm lại' : 'XOÁ HẾT',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium!
                                    .copyWith(
                                        color: AppColors.of(context)
                                            .onSurfaceVariant,
                                        fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),

                  // 4. Feedback & Answer Box
                  if (_isSubmitted && _currentSentence.answer.trim().isEmpty)
                    Text('Chưa có bản dịch tham khảo.', key: _feedback)
                  else if (_isSubmitted) ...[
                    const SizedBox(height: 14),
                    Container(
                      key: _feedback,
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: _matchesReference
                            ? const Color(0xFFF0FDF4)
                            : const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _matchesReference
                              ? const Color(0xFF86EFAC)
                              : const Color(0xFFFDE68A),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                _matchesReference
                                    ? Icons.check_circle_rounded
                                    : Icons.info_outline_rounded,
                                color: _matchesReference
                                    ? const Color(0xFF16A34A)
                                    : const Color(0xFFD97706),
                                size: AppDimensions.iconSmall,
                              ),
                              const SizedBox(width: AppSpace.s8),
                              Expanded(
                                child: Text(
                                  _matchesReference
                                      ? 'Bài làm khớp bản dịch tham khảo.'
                                      : 'Đối chiếu bản dịch tham khảo bên dưới. Cách diễn đạt khác vẫn có thể phù hợp.',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall!
                                      .copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: _matchesReference
                                            ? const Color(0xFF15803D)
                                            : const Color(0xFF92400E),
                                      ),
                                ),
                              ),
                            ],
                          ),
                          if (_failedSaves.contains(_currentIndex)) ...[
                            const SizedBox(height: 10),
                            const Text('Chưa lưu được tiến độ.'),
                            TextButton(
                              onPressed: _saving
                                  ? null
                                  : () => _saveMatch(_currentIndex),
                              child: const Text('Thử lưu lại'),
                            ),
                          ],
                          const SizedBox(height: 10),
                          Text(
                            'Bản dịch tham khảo',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.of(context).onSurfaceVariant,
                                ),
                          ),
                          const SizedBox(height: AppSpace.s4),
                          SelectableText(
                            _currentSentence.answer,
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall!
                                .copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.of(context).onSurface,
                                  height: 1.4,
                                ),
                          ),
                          if (!_matchesReference &&
                              _lastSubmittedText.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              'Bạn đã gửi',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium!
                                  .copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.of(context)
                                          .onSurfaceVariant),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _lastSubmittedText,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium!
                                  .copyWith(
                                    color: AppColors.of(context).onSurface,
                                  ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // Bottom Navigation Controls
          if (MediaQuery.viewInsetsOf(context).bottom == 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.of(context).surface,
                border: Border(
                    top: BorderSide(
                        color: AppColors.of(context).outlineVariant)),
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: OutlinedButton.icon(
                      onPressed: _currentIndex > 0
                          ? () => _goToSentence(_currentIndex - 1)
                          : null,
                      icon: const Icon(AppIcons.back,
                          size: AppDimensions.navigationIcon),
                      label: Text(widget.exercise.step == 5
                          ? 'Đoạn trước'
                          : 'Câu trước'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 10),
                        shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.button)),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpace.s8),
                  Expanded(
                    flex: 4,
                    child: OutlinedButton.icon(
                      iconAlignment: IconAlignment.end,
                      onPressed: !_isSubmitted
                          ? null
                          : _currentIndex < total - 1
                              ? () => _goToSentence(_currentIndex + 1)
                              : _showSummary,
                      icon: const Icon(AppIcons.next,
                          size: AppDimensions.navigationIcon),
                      label: Text(_currentIndex == total - 1
                          ? 'Tổng kết'
                          : widget.exercise.step == 5
                              ? 'Đoạn sau'
                              : 'Câu sau'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 10),
                        shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.button)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      )),
    );
  }
}
