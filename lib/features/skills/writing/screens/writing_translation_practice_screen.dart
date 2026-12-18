import '../../../../shared/responsive/responsive_builder.dart';
import 'package:flutter/material.dart';
import '../../../../app/theme.dart';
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
  bool _saving = false;
  late int _currentIndex;
  final TextEditingController _inputController = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  // Word masking state per sentence
  final Map<int, Set<int>> _revealedWordIndices = {};
  final Map<int, bool> _revealedAll = {};

  // Submission state
  bool _isSubmitted = false;
  bool _isCorrect = false;
  String _lastSubmittedText = '';
  Set<int> _completedSentenceIndices = {};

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
    _inputController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _loadProgress() async {
    try {
      final completed = await _repository
          .getCompletedSentenceIndices(widget.exercise.exerciseId);
      if (mounted) {
        setState(() {
          _completedSentenceIndices = completed;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _completedSentenceIndices = {};
        });
      }
    }
  }

  WritingTranslationSentence get _currentSentence =>
      widget.exercise.sentences[_currentIndex];

  List<String> get _answerWords {
    final text = _currentSentence.answer.trim();
    if (text.isEmpty) return [];
    return text.split(RegExp(r'\s+'));
  }

  bool _isWordRevealed(int wordIndex) {
    if (_revealedAll[_currentIndex] == true) return true;
    final set = _revealedWordIndices[_currentIndex];
    return set != null && set.contains(wordIndex);
  }

  void _toggleWordReveal(int wordIndex) {
    setState(() {
      _revealedWordIndices.putIfAbsent(_currentIndex, () => <int>{});
      if (_revealedWordIndices[_currentIndex]!.contains(wordIndex)) {
        _revealedWordIndices[_currentIndex]!.remove(wordIndex);
      } else {
        _revealedWordIndices[_currentIndex]!.add(wordIndex);
      }
    });
  }

  void _toggleRevealAll() {
    setState(() {
      final current = _revealedAll[_currentIndex] ?? false;
      _revealedAll[_currentIndex] = !current;
    });
  }

  String _maskWord(String word) {
    if (word.length <= 1) return word;
    // Extract trailing punctuation if any
    final puncMatch = RegExp(r'[.,!?;:"]+$').firstMatch(word);
    String core = word;
    String punct = '';
    if (puncMatch != null) {
      punct = puncMatch.group(0)!;
      core = word.substring(0, word.length - punct.length);
    }
    if (core.length <= 1) return word;
    final masked = core[0] + ('*' * (core.length - 1));
    return masked + punct;
  }

  Future<void> _handleSubmit() async {
    if (_saving) return;
    final sentenceIndex = _currentIndex;
    final input = _inputController.text.trim();
    if (input.isEmpty) return;

    final normInput = _normalizeText(input);
    final normAnswer = _normalizeText(_currentSentence.answer);

    final correct = normInput == normAnswer;

    setState(() {
      _isSubmitted = true;
      _isCorrect = correct;
      _lastSubmittedText = input;
    });

    if (correct) {
      _saving = true;
      try {
        await _repository.markSentenceCompleted(
            widget.exercise.exerciseId, sentenceIndex);
        if (mounted) {
          setState(() => _completedSentenceIndices.add(sentenceIndex));
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Chưa lưu được tiến độ. Vui lòng thử lại.')));
        }
      } finally {
        _saving = false;
      }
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
      _currentIndex = newIndex;
      _inputController.clear();
      _isSubmitted = false;
      _isCorrect = false;
      _lastSubmittedText = '';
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
    final progress = (total > 0) ? (_currentIndex + 1) / total : 0.0;
    final revealAll = _revealedAll[_currentIndex] ?? false;

    return Scaffold(
      backgroundColor: AppColors.of(context).surfaceContainerLow,
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0.5,
        leading: const AppBackButton(),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.exercise.title,
              style: Theme.of(context).textTheme.titleMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurface,
                  ),
            ),
            Text(
              widget.exercise.bandTarget,
              style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    color: AppColors.of(context).onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
            ),
          ],
        ),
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
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Vietnamese prompt card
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
                                    'Đã hoàn thành',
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

                  // 2. Word Masking hint card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.of(context).surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: AppColors.of(context).outline, width: 1.5),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          runSpacing: AppSpace.s8,
                          alignment: WrapAlignment.spaceBetween,
                          children: [
                            Wrap(
                              runSpacing: AppSpace.s8,
                              children: [
                                Icon(Icons.touch_app_outlined,
                                    size: AppDimensions.iconExtraSmall,
                                    color:
                                        AppColors.of(context).onSurfaceVariant),
                                const SizedBox(width: 6),
                                Text(
                                  'Chạm vào từ để xem gợi ý:',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium!
                                      .copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.of(context)
                                            .onSurfaceVariant,
                                      ),
                                ),
                              ],
                            ),
                            InkWell(
                              onTap: _toggleRevealAll,
                              borderRadius: BorderRadius.circular(6),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                child: Text(
                                  revealAll ? 'Ẩn gợi ý' : 'Hiện tất cả',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium!
                                      .copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.of(context).primary,
                                      ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 8,
                          children: List.generate(_answerWords.length, (wIdx) {
                            final word = _answerWords[wIdx];
                            final isRevealed = _isWordRevealed(wIdx);
                            final displayText =
                                isRevealed ? word : _maskWord(word);

                            return InkWell(
                              onTap: () => _toggleWordReveal(wIdx),
                              borderRadius: BorderRadius.circular(6),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 5),
                                decoration: BoxDecoration(
                                  color: isRevealed
                                      ? const Color(0xFFFEF3C7)
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: isRevealed
                                        ? const Color(0xFFF59E0B)
                                        : AppColors.of(context).outlineVariant,
                                  ),
                                ),
                                child: Text(
                                  displayText,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium!
                                      .copyWith(
                                        fontWeight: isRevealed
                                            ? FontWeight.bold
                                            : FontWeight.w500,
                                        color: isRevealed
                                            ? const Color(0xFF92400E)
                                            : AppColors.of(context).onSurface,
                                        fontFamily:
                                            isRevealed ? null : 'monospace',
                                      ),
                                ),
                              ),
                            );
                          }),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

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
                          focusNode: _focusNode,
                          minLines: 2,
                          maxLines: 5,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _handleSubmit(),
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium!
                              .copyWith(height: 1.4),
                          decoration: InputDecoration(
                            hintText: widget.exercise.step == 5
                                ? 'Nhập đoạn văn tiếng Anh dịch của bạn tại đây...'
                                : 'Nhập câu tiếng Anh dịch của bạn tại đây...',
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
                        Divider(
                            height: 1,
                            color: AppColors.of(context).outlineVariant),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 6),
                          child: Wrap(
                            runSpacing: AppSpace.s8,
                            alignment: WrapAlignment.spaceBetween,
                            children: [
                              TextButton.icon(
                                onPressed: () {
                                  _inputController.clear();
                                  setState(() {
                                    _isSubmitted = false;
                                  });
                                },
                                icon: Icon(Icons.clear_all_rounded,
                                    size: AppDimensions.iconExtraSmall,
                                    color:
                                        AppColors.of(context).onSurfaceVariant),
                                label: Text(
                                  'XOÁ HẾT',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium!
                                      .copyWith(
                                          color: AppColors.of(context)
                                              .onSurfaceVariant,
                                          fontWeight: FontWeight.bold),
                                ),
                              ),
                              ElevatedButton.icon(
                                onPressed: _handleSubmit,
                                icon: const Icon(Icons.send_rounded,
                                    size: AppDimensions.iconExtraSmall),
                                label: Text('NỘP (ENTER)',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium!
                                        .copyWith(fontWeight: FontWeight.bold)),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor:
                                      AppColors.of(context).primary,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 8),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                          AppRadius.button)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 4. Feedback & Answer Box
                  if (_isSubmitted) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: _isCorrect
                            ? const Color(0xFFF0FDF4)
                            : const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _isCorrect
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
                                _isCorrect
                                    ? Icons.check_circle_rounded
                                    : Icons.info_outline_rounded,
                                color: _isCorrect
                                    ? const Color(0xFF16A34A)
                                    : const Color(0xFFD97706),
                                size: AppDimensions.iconSmall,
                              ),
                              const SizedBox(width: AppSpace.s8),
                              Expanded(
                                child: Text(
                                  _isCorrect
                                      ? '✓ Bài làm khớp bản dịch tham khảo.'
                                      : 'Đối chiếu bản dịch tham khảo bên dưới. Cách diễn đạt khác vẫn có thể phù hợp:',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall!
                                      .copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: _isCorrect
                                            ? const Color(0xFF15803D)
                                            : const Color(0xFF92400E),
                                      ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            '💡 ĐÁP ÁN CHUẨN:',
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
                          if (!_isCorrect && _lastSubmittedText.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              'BÀI BẠN GÕ:',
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
                                  .copyWith(color: const Color(0xFFDC2626)),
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
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.of(context).surface,
              border: Border(
                  top: BorderSide(color: AppColors.of(context).outlineVariant)),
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
                    label: Text(
                        widget.exercise.step == 5 ? 'Đoạn trước' : 'Câu trước'),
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
                  flex: 3,
                  child: TextButton.icon(
                    onPressed: _showSentencePickerBottomSheet,
                    icon: const Icon(Icons.format_list_numbered_rounded,
                        size: AppDimensions.iconExtraSmall),
                    label: Text('${_currentIndex + 1}/$total'),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpace.s8),
                Expanded(
                  flex: 4,
                  child: ElevatedButton.icon(
                    onPressed: _currentIndex < total - 1
                        ? () => _goToSentence(_currentIndex + 1)
                        : null,
                    icon: const Icon(AppIcons.next,
                        size: AppDimensions.navigationIcon),
                    label: Text(
                        widget.exercise.step == 5 ? 'Đoạn sau' : 'Câu sau'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.of(context).primary,
                      foregroundColor: Colors.white,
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
