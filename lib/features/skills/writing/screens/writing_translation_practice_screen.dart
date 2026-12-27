import '../../../../app/routes/study_time_tracking.dart';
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
  final WritingTranslationRepository? repository;
  final UserLease? launchLease;

  const WritingTranslationPracticeScreen({
    super.key,
    required this.exercise,
    this.initialSentenceIndex = 0,
    this.repository,
    this.launchLease,
  });

  @override
  State<WritingTranslationPracticeScreen> createState() =>
      _WritingTranslationPracticeScreenState();
}

class _WritingTranslationPracticeScreenState
    extends State<WritingTranslationPracticeScreen> {
  late final WritingTranslationRepository _repository =
      widget.repository ?? WritingTranslationRepository.instance;
  final _feedback = GlobalKey();
  final _scroll = ScrollController();
  late final UserLease _lease =
      widget.launchLease ?? UserScope.instance.capture();
  final _failedSaves = <int>{};
  bool _saving = false;
  bool _progressReadFailed = false;
  bool _progressLoaded = false;
  final _openHintPanels = <int>{};
  late int _currentIndex;
  final TextEditingController _inputController = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  // Word masking state per sentence
  final Map<int, Set<int>> _revealedWordIndices = {};
  final Map<int, bool> _revealedAll = {};

  // Submission state
  bool _isSubmitted = false;
  final _attempts = <int, ({String text, bool? match})>{};
  final _drafts = <int, String>{};
  bool get _isCorrect => _attempts[_currentIndex]?.match == true;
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
    _lease.scope.addListener(_scopeChanged);
    _loadProgress();
  }

  @override
  void dispose() {
    _lease.scope.removeListener(_scopeChanged);
    _scroll.dispose();
    _inputController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _scopeChanged() {
    if (!mounted || _lease.isCurrent) return;
    _focusNode.unfocus();
    _inputController.clear();
    setState(() {
      _attempts.clear();
      _drafts.clear();
      _completedSentenceIndices.clear();
      _failedSaves.clear();
      _revealedAll.clear();
      _revealedWordIndices.clear();
      _openHintPanels.clear();
      _isSubmitted = false;
      _saving = false;
    });
  }

  Future<void> _loadProgress() async {
    if (!_lease.isCurrent || _lease.owner == null) return;
    try {
      final completed = await _repository.getCompletedSentenceIndices(
          widget.exercise.exerciseId, strict: true);
      if (mounted && _lease.isCurrent) {
        setState(() {
          _completedSentenceIndices.addAll(completed.where(
              (index) => index < widget.exercise.sentences.length));
          _progressLoaded = true;
          _progressReadFailed = false;
        });
      }
    } catch (_) {
      if (mounted && _lease.isCurrent) {
        setState(() => _progressReadFailed = true);
      }
    }
  }

  Future<void> _showSummary() async {
    if (!_lease.isCurrent) return;
    final total = widget.exercise.sentences.length;
    final unit = widget.exercise.unitLabel;
    final indices = _attempts.keys.toList()..sort();
    final matches = _attempts.values.where((a) => a.match == true).length;
    final compared = _attempts.values.where((a) => a.match != null).length;
    final finish = await Navigator.push(
      context,
      MaterialPageRoute<bool>(
        builder: (ctx) => ListenableBuilder(
          listenable: _lease.scope,
          builder: (ctx, _) {
            if (!_lease.isCurrent) {
              return Scaffold(
                appBar: AppBar(title: const Text('Tổng kết')),
                body: const Center(
                    child: Text('Phiên học đã kết thúc vì tài khoản thay đổi.')),
              );
            }
            final colors = AppColors.of(ctx);
            return Scaffold(
              appBar: AppBar(title: const Text('Tổng kết')),
              bottomNavigationBar: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Kết thúc lượt luyện'),
                  ),
                ),
              ),
              body: ResponsiveContent(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(widget.exercise.title,
                        style: Theme.of(ctx).textTheme.titleLarge),
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('Đã trả lời ${indices.length}/$total $unit',
                                style: Theme.of(ctx).textTheme.titleMedium),
                            const SizedBox(height: 8),
                            LinearProgressIndicator(
                              value: total > 0 ? indices.length / total : 0,
                              minHeight: 6,
                              semanticsLabel: 'Tiến độ lượt luyện',
                            ),
                            const SizedBox(height: 10),
                            if (compared > 0)
                              Text('$matches/$compared bản dịch khớp mẫu'),
                            const Text(
                                'Chỉ tính lần gửi gần nhất; đối chiếu, không phải điểm số.'),
                            if (_lease.owner == null)
                              const Text('Kết quả chỉ giữ trong lượt luyện.')
                            else if (_failedSaves.isNotEmpty)
                              const Text('Có bản khớp mẫu chưa lưu được.'),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final i in indices)
                      Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${i + 1}. ${widget.exercise.sentences[i].vi}',
                                  style: Theme.of(ctx).textTheme.titleSmall),
                              const SizedBox(height: 8),
                              Text(
                                _attempts[i]!.match == true
                                    ? 'Khớp mẫu'
                                    : _attempts[i]!.match == null
                                        ? 'Chưa có mẫu đối chiếu'
                                        : 'Bản dịch khác mẫu',
                                style: Theme.of(ctx).textTheme.labelMedium
                                    ?.copyWith(color: colors.onSurfaceVariant),
                              ),
                              const SizedBox(height: 10),
                              Text('Bạn đã gửi',
                                  style: Theme.of(ctx).textTheme.labelMedium),
                              Text(_attempts[i]!.text),
                              const SizedBox(height: 10),
                              Text('Bản dịch tham khảo',
                                  style: Theme.of(ctx).textTheme.labelMedium),
                              Text(
                                _attempts[i]!.match == null
                                    ? 'Chưa có bản dịch tham khảo.'
                                    : widget.exercise.sentences[i].answer,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
    if (mounted && finish == true && _lease.isCurrent) {
      Navigator.of(context).maybePop();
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
      if (feedback != null && mounted && _lease.isCurrent) {
        Scrollable.ensureVisible(feedback);
      }
    });

    // Saved progress tracks reference matches. The session includes all sends.
    _failedSaves.remove(sentenceIndex);
    if (_isCorrect && _lease.owner != null) await _saveMatch(sentenceIndex);
  }

  Future<void> _saveMatch(int sentenceIndex) async {
    if (_saving ||
        _completedSentenceIndices.contains(sentenceIndex) ||
        !_lease.isCurrent || _lease.owner == null ||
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
      if (!_progressLoaded || _progressReadFailed) await _loadProgress();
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
        .replaceAll(RegExp('[‘’]'), "'")
        // Ignore sentence-ending emphasis only; internal punctuation (e.g.
        // can't versus cant) can change meaning and must be retained.
        .replaceAll(RegExp(r'[.!?]+(?=\s|$)'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  void _moveFrom(int displayedIndex, int offset) {
    // Ignore a second tap on the previous frame's navigation button.
    if (_currentIndex != displayedIndex) return;
    _goToSentence(displayedIndex + offset);
  }

  void _goToSentence(int newIndex) {
    if (!_lease.isCurrent || newIndex < 0 ||
        newIndex >= widget.exercise.sentences.length) {
      return;
    }
    setState(() {
      _focusNode.unfocus();
      if (_scroll.hasClients) _scroll.jumpTo(0);
      _drafts[_currentIndex] = _inputController.text;
      _currentIndex = newIndex;
      final attempt = _attempts[newIndex];
      _inputController.text = _drafts[newIndex] ?? '';
      _isSubmitted =
          attempt != null && attempt.text == _inputController.text.trim();
    });
  }

  void _showSentencePickerBottomSheet() {
    if (!_lease.isCurrent) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => ListenableBuilder(
        listenable: _lease.scope,
        builder: (ctx, _) {
          if (!_lease.isCurrent) {
            return const SafeArea(child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('Phiên học đã kết thúc vì tài khoản thay đổi.'),
            ));
          }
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
                        'Danh Sách ${widget.exercise.isParagraphPractice ? 'Đoạn' : 'Câu'} (${widget.exercise.sentences.length} ${widget.exercise.unitLabel})',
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
                        bg = AppColors.of(ctx).primary;
                        textCol = AppColors.of(ctx).onPrimary;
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
                          key: ValueKey('writing-sentence-jump-$idx'),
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_lease.isCurrent || widget.exercise.sentences.isEmpty) {
      return StudyTimeRoutePhase(
        active: false,
        child: Scaffold(
          appBar: AppBar(title: Text(widget.exercise.title)),
          body: Center(child: Text(!_lease.isCurrent
              ? 'Phiên học đã kết thúc vì tài khoản thay đổi.'
              : 'Chưa có câu hỏi cho bài tập này.')),
        ),
      );
    }

    final total = widget.exercise.sentences.length;
    final displayedIndex = _currentIndex;
    final progress = _attempts.length / total;
    final paragraph = widget.exercise.isParagraphPractice;
    final showHints = !paragraph || _openHintPanels.contains(_currentIndex);
    final hasReference = _normalizeText(_currentSentence.answer).isNotEmpty;
    final revealAll = _revealedAll[_currentIndex] ?? false;
    final comparisonArea =
        _isCorrect ? LearningArea.vocabulary : LearningArea.grammar;
    final comparisonInk = comparisonArea.foregroundFor(context);
    final comparisonBackground = comparisonArea.backgroundFor(context);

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
            key: const ValueKey('writing-translation-attempt-progress'),
            value: progress,
            semanticsLabel: 'Tiến độ lượt luyện: ${_attempts.length} trên $total',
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
                  Text('Đã trả lời ${_attempts.length}/$total ${widget.exercise.unitLabel}',
                      style: Theme.of(context).textTheme.labelMedium),
                  if (_lease.owner == null)
                    const Text('Không lưu tiến độ ở chế độ khách')
                  else if (_progressReadFailed)
                    TextButton(
                        onPressed: _loadProgress,
                        child: const Text('Chưa đọc được tiến độ · Thử lại tiến độ'))
                  else if (_progressLoaded)
                    Text('Khớp mẫu đã lưu ${_completedSentenceIndices.length}/$total',
                        style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 8),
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
                                paragraph
                                    ? 'ĐOẠN ${_currentIndex + 1} / $total'
                                    : 'CÂU ${_currentIndex + 1} / $total',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium!
                                    .copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.of(context).onPrimaryContainer,
                                    ),
                              ),
                            ),
                            if (_completedSentenceIndices
                                .contains(_currentIndex))
                              Wrap(
                                runSpacing: AppSpace.s8,
                                children: [
                                  Icon(Icons.check_circle_rounded,
                                      color: LearningArea.vocabulary.foregroundFor(context),
                                      size: AppDimensions.iconExtraSmall),
                                  const SizedBox(width: AppSpace.s4),
                                  Text(
                                    'Đã lưu khớp mẫu',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium!
                                        .copyWith(
                                          fontWeight: FontWeight.bold,
                                          color: LearningArea.vocabulary.foregroundFor(context),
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

                  // Long paragraph hints do not push the editor off screen.
                  if (paragraph)
                    OutlinedButton.icon(
                      onPressed: () => setState(() {
                        if (!_openHintPanels.add(_currentIndex)) {
                          _openHintPanels.remove(_currentIndex);
                        }
                      }),
                      icon: const Icon(Icons.lightbulb_outline_rounded),
                      label: Text(showHints ? 'Thu gọn gợi ý' : 'Gợi ý từ'),
                    ),
                  if (showHints && hasReference)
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
                                        color: AppColors.of(context).onSurfaceVariant,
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
                                key: ValueKey('writing-hint-word-$wIdx'),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 5),
                                decoration: BoxDecoration(
                                  color: isRevealed
                                      ? LearningArea.grammar.backgroundFor(context)
                                      : AppColors.of(context).surface,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: isRevealed
                                        ? LearningArea.grammar.foregroundFor(context)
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
                                            ? LearningArea.grammar.foregroundFor(context)
                                            : AppColors.of(context).onSurface,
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
                          onChanged: (_) =>
                              setState(() => _isSubmitted = false),
                          focusNode: _focusNode,
                          minLines: paragraph ? 4 : 2,
                          maxLines: paragraph ? 10 : 5,
                          textInputAction: paragraph
                              ? TextInputAction.newline : TextInputAction.done,
                          onSubmitted: paragraph ? null : (_) => _handleSubmit(),
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium!
                              .copyWith(height: 1.4),
                          decoration: InputDecoration(
                            suffixIcon: IconButton(
                              tooltip: 'Gửi bản dịch',
                              onPressed: _saving ||
                                      _isSubmitted ||
                                      _inputController.text.trim().isEmpty
                                  ? null
                                  : _handleSubmit,
                              icon: const Icon(Icons.send_rounded),
                            ),
                            hintText: paragraph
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
                        if (_inputController.text.isNotEmpty)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: () {
                                _inputController.clear();
                                _focusNode.requestFocus();
                                if (_isSubmitted) {
                                  _revealedAll.remove(_currentIndex);
                                  _revealedWordIndices.remove(_currentIndex);
                                }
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
                                        color: AppColors.of(context).onSurfaceVariant,
                                        fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),

                  // 4. Feedback & Answer Box
                  if (_isSubmitted) ...[
                    const SizedBox(height: 14),
                    Container(
                      key: _feedback,
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: comparisonBackground,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: comparisonInk),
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
                                color: comparisonInk,
                                size: AppDimensions.iconSmall,
                              ),
                              const SizedBox(width: AppSpace.s8),
                              Expanded(
                                child: Text(
                                  _isCorrect
                                      ? '✓ Bài làm khớp bản dịch tham khảo.'
                                      : hasReference
                                          ? 'Đối chiếu bản dịch tham khảo bên dưới. Cách diễn đạt khác vẫn có thể phù hợp:'
                                          : 'Chưa có bản dịch tham khảo. Đã ghi nhận bản dịch bạn gửi.',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall!
                                      .copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: comparisonInk,
                                      ),
                                ),
                              ),
                            ],
                          ),
                          if (_failedSaves.contains(_currentIndex)) ...[
                            const SizedBox(height: 10),
                            Text('Chưa lưu được tiến độ.',
                                style: TextStyle(color: comparisonInk)),
                            TextButton(
                              style: TextButton.styleFrom(
                                  foregroundColor: comparisonInk),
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
                                  color: comparisonInk,
                                ),
                          ),
                          const SizedBox(height: AppSpace.s4),
                          SelectableText(
                            hasReference ? _currentSentence.answer
                                : 'Chưa có bản dịch tham khảo.',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall!
                                .copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: comparisonInk,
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
                                      color: comparisonInk),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _lastSubmittedText,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium!
                                  .copyWith(color: comparisonInk),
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
                      onPressed: displayedIndex > 0
                          ? () => _moveFrom(displayedIndex, -1)
                          : null,
                      icon: const Icon(AppIcons.back,
                          size: AppDimensions.navigationIcon),
                      label: Text(paragraph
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
                      onPressed: displayedIndex < total - 1
                          ? () => _moveFrom(displayedIndex, 1)
                          : _isSubmitted && !_saving
                              ? _showSummary
                              : null,
                      icon: const Icon(AppIcons.next,
                          size: AppDimensions.navigationIcon),
                      label: Text(_currentIndex == total - 1
                          ? 'Tổng kết'
                          : paragraph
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
