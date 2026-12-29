import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../widgets/cefr_exercise_controls.dart';
import '../../../app/theme.dart';
import '../../../app/routes/study_time_tracking.dart';
import '../../../core/storage/user_scope.dart';
import '../../../models/edu_word.dart';
import '../../../services/vocabulary_practice_score_repository.dart';
import '../../../services/vocabulary_practice_source.dart';
import '../../../shared/widgets/learn_hub.dart';
import 'cefr_practice_questions.dart';

/// Meaning-choice practice. Only the completed original round is retained
/// on the current account's device; flashcard checkpoints and SRS are unchanged.
class CefrVocabularyPracticeScreen extends StatefulWidget {
  const CefrVocabularyPracticeScreen({
    super.key,
    required this.deckTitle,
    required this.words,
    this.deckId,
    this.sourceBinding,
    this.sourceLease,
    this.random,
    this.isCurrent,
  });

  final String deckTitle;
  final String? deckId;
  final VocabularyPracticeSourceBinding? sourceBinding;
  final UserLease? sourceLease;
  final List<EduWord> words;
  final Random? random;
  final bool Function()? isCurrent;

  @override
  State<CefrVocabularyPracticeScreen> createState() =>
      _CefrVocabularyPracticeScreenState();
}

class _CefrVocabularyPracticeScreenState
    extends State<CefrVocabularyPracticeScreen> {
  late final List<CefrPracticeQuestion> _initialQuestions;
  final _scroll = ScrollController();
  late List<CefrPracticeQuestion> _questions;
  final _missed = <CefrPracticeQuestion>[];
  int _index = 0;
  int? _selected;
  bool _checked = false;
  bool _finished = false;
  bool _retrying = false;
  bool _expired = false;
  final _lease = UserScope.instance.capture();
  late final bool _sourceValid = _validateSource();
  bool _sourceReceiptInvalid = false;

  bool _validateSource() {
    final origin = widget.sourceLease;
    if (origin != null &&
        (!origin.isCurrent || !identical(origin.scope, _lease.scope) ||
            origin.owner != _lease.owner || origin.generation != _lease.generation)) {
      return false;
    }
    final binding = widget.sourceBinding;
    if (binding == null) return true;
    final raw = widget.deckId;
    if (raw == null || origin == null) return false;
    final canonical = raw.startsWith('CEFR_') ? raw.substring(5) : raw;
    return binding.isCefr && binding.deckId == canonical &&
        binding.matchesWords(widget.words);
  }
  final _scores = VocabularyPracticeScoreRepository();
  VocabularyPracticeScore? _originalScore;
  int? _originalCorrect, _originalTotal;
  bool _savingScore = false, _scoreSaved = false, _saveFailed = false;
  bool _leaving = false;
  bool get _receiptPending =>
      _current && _originalScore != null && !_scoreSaved;
  // Install the Back guard while the final advance button is rendered, not
  // one frame later when a first-round receipt is already being written.
  bool get _finishingReceipt =>
      _current &&
      !_retrying &&
      !_finished &&
      _checked &&
      _index + 1 == _questions.length &&
      _lease.owner != null &&
      widget.deckId?.trim().isNotEmpty == true;
  bool get _current =>
      !_expired && _lease.isCurrent && _sourceValid &&
      (widget.sourceLease?.isCurrent ?? true) &&
      (widget.isCurrent?.call() ?? true);

  @override
  void initState() {
    super.initState();
    _initialQuestions = _current
        ? buildCefrPracticeQuestions(widget.words, random: widget.random)
        : const [];
    _questions = _initialQuestions;
    UserScope.instance.addListener(_accountChanged);
  }

  void _accountChanged() {
    if (!mounted || _current || _expired) return;
    setState(() {
      _expired = true;
      _questions = const [];
      _missed.clear();
      _selected = null;
    });
    if (widget.isCurrent?.call() == false &&
        ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_accountChanged);
    _scroll.dispose();
    super.dispose();
  }

  /// Both missed-only and full restarts are extra practice in this route.
  /// A new route, not a restart, begins another scored first round.
  void _startReview(List<CefrPracticeQuestion> questions) {
    if (!_current ||
        !_finished ||
        _originalTotal == null ||
        questions.isEmpty) {
      return;
    }
    setState(() {
      _questions = questions;
      _missed.clear();
      _index = 0;
      _selected = null;
      _checked = false;
      _finished = false;
      _retrying = true;
    });
  }

  void _check(CefrPracticeQuestion question) {
    if (!_current ||
        _finished ||
        _checked ||
        _selected == null ||
        !identical(_questions[_index], question)) {
      return;
    }
    setState(() {
      _checked = true;
      if (_selected != question.correctIndex) _missed.add(question);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _current && _checked && _scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _advance() {
    if (!_current || !_checked || _finished) return;
    setState(() {
      if (_index + 1 == _questions.length) {
        _finished = true;
        if (!_retrying) {
          _originalCorrect = _questions.length - _missed.length;
          _originalTotal = _questions.length;
        }
      } else {
        _index++;
        _selected = null;
        _checked = false;
      }
    });
    if (_finished &&
        !_retrying &&
        _lease.owner != null &&
        widget.deckId?.trim().isNotEmpty == true) {
      try {
        _originalScore ??= VocabularyPracticeScore.firstRound(
          deckId: widget.deckId!,
          kind: VocabularyPracticeKind.cefr,
          correct: _originalCorrect!,
          total: _originalTotal!,
          sourceBinding: widget.sourceBinding,
          questionWordIds: widget.sourceBinding == null ? null
              : _initialQuestions.map((question) => question.word.id).toList(),
        );
      } on FormatException {
        // Do not turn an invalid supplied source identity into a v1 receipt.
        setState(() => _sourceReceiptInvalid = true);
        return;
      }
      unawaited(_saveOriginalScore());
    }
  }

  Future<void> _saveOriginalScore() async {
    final score = _originalScore;
    if (!_current || _savingScore || _scoreSaved || score == null) return;
    setState(() {
      _savingScore = true;
      _saveFailed = false;
    });
    try {
      await _scores.record(score);
      if (mounted && _current) setState(() => _scoreSaved = true);
    } catch (_) {
      if (mounted && _current) setState(() => _saveFailed = true);
    } finally {
      if (mounted && _current) setState(() => _savingScore = false);
    }
  }

  Widget _receiptStatus() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_retrying) Text('Lượt đầu: $_originalCorrect / $_originalTotal'),
          Text(_sourceReceiptInvalid
              ? 'Không xác minh được nguồn để lưu điểm lượt đầu.'
              : _scoreSaved
              ? 'Đã lưu điểm lượt đầu trên thiết bị.'
              : _savingScore
                  ? 'Đang lưu điểm lượt đầu...'
                  : _saveFailed
                      ? 'Chưa lưu được điểm lượt đầu.'
                      : 'Điểm lượt đầu chưa được lưu vào tài khoản.'),
          if (_saveFailed && !_sourceReceiptInvalid)
            TextButton(
              onPressed: _saveOriginalScore,
              child: const Text('Thử lưu lại'),
            ),
        ],
      );

  void _backToDeck() => Navigator.of(context).maybePop();

  Future<void> _leaveWithPendingReceipt() async {
    if (!_receiptPending || _savingScore || _leaving) return;
    _leaving = true;
    try {
      // Retry the same immutable first-round receipt, never grade again.
      await _saveOriginalScore();
      if (!mounted || !_current || ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      if (_scoreSaved) {
        Navigator.of(context).pop();
        return;
      }
      // A queued second action must not close the practice route after this
      // confirmation has already resolved (or been dismissed by Back).
      var responded = false;
      void respond(BuildContext dialogContext, bool discard) {
        if (responded ||
            !dialogContext.mounted ||
            ModalRoute.of(dialogContext)?.isCurrent != true) {
          return;
        }
        responded = true;
        Navigator.of(dialogContext).pop(discard);
      }

      final discard = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Chưa lưu được điểm lượt đầu'),
          content: const Text(
            'Nếu rời bài lúc này, điểm lượt đầu chưa lưu sẽ bị mất. '
            'Bạn có thể ở lại để thử lưu lại.',
          ),
          actions: [
            TextButton(
              onPressed: () => respond(dialogContext, false),
              child: const Text('Ở lại'),
            ),
            TextButton(
              onPressed: () => respond(dialogContext, true),
              child: const Text('Rời bài'),
            ),
          ],
        ),
      );
      if (discard == true &&
          mounted &&
          _current &&
          ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    } finally {
      _leaving = false;
    }
  }

  String _displayFirstLetter(String value) {
    if (value.isEmpty) return value;
    final first = value.characters.first;
    return first.toUpperCase() + value.substring(first.length);
  }

  @override
  Widget build(BuildContext context) => StudyTimeRoutePhase(
        // Questions (including explicit retry) and a displayed missed-word
        // review are learning material. Empty, stale, saving-only and a
        // score-only overview are not. A retry need not wait for its earlier
        // receipt write if actual questions are already visible.
        active: _current && _questions.isNotEmpty &&
            (!_finished || (!_savingScore && _missed.isNotEmpty)),
        child: PopScope<void>(
        canPop: !_receiptPending && !_finishingReceipt,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (_receiptPending) {
            unawaited(_leaveWithPendingReceipt());
          } else if (_finishingReceipt &&
              ModalRoute.of(context)?.isCurrent == true) {
            // The learner chose to leave before explicitly finishing.
            Navigator.of(context).pop();
          }
        },
        child: _buildPage(context),
        ),
      );

  Widget _buildPage(BuildContext context) {
    if (!_current) {
      return Scaffold(
        appBar: AppBar(title: const Text('Luyện từ')),
        body: const Center(
          child: Text('Phiên luyện đã kết thúc vì tài khoản thay đổi.'),
        ),
      );
    }
    final theme = Theme.of(context);
    final question =
        _questions.isEmpty || _finished ? null : _questions[_index];
    final title = _finished
        ? 'Kết quả luyện từ'
        : _questions.isEmpty
            ? 'Chưa đủ từ để luyện'
            : widget.deckTitle;
    final colors = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Luyện từ')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    key: ValueKey((_index, _finished, _retrying)),
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(16, 16, 19, 16),
                    children: [
                      Text(title, style: theme.textTheme.titleLarge),
                      const SizedBox(height: 12),
                      if (question != null) ...[
                        Text(
                          '${_retrying ? 'Ôn lại · ' : ''}Câu ${_index + 1}/${_questions.length}',
                          style: theme.textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value:
                              (_index + (_checked ? 1 : 0)) / _questions.length,
                          color: colors.primary,
                          semanticsLabel: 'Tiến độ luyện từ',
                        ),
                        const SizedBox(height: 16),
                        DecoratedBox(
                          decoration: LearnHub.surface(
                            context,
                            color: LearnHub.sky,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Chọn nghĩa tiếng Việt',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: LearnHub.ink,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _displayFirstLetter(question.word.title),
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(color: LearnHub.ink),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        for (var i = 0; i < question.options.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _CefrOption(
                              index: i,
                              label: _displayFirstLetter(question.options[i]),
                              selected: _selected == i,
                              checked: _checked,
                              correct: question.correctIndex == i,
                              onTap: () {
                                if (_current &&
                                    !_finished &&
                                    !_checked &&
                                    identical(_questions[_index], question)) {
                                  setState(() => _selected = i);
                                }
                              },
                            ),
                          ),
                        if (_checked) ...[
                          const SizedBox(height: 8),
                          _feedback(
                            context,
                            question,
                            correct: _selected == question.correctIndex,
                          ),
                        ],
                      ] else if (_finished)
                        _resultSummary(context)
                      else
                        const Text(
                          'Bộ thẻ này chưa có đủ nghĩa tiếng Việt khác nhau '
                          'để tạo câu hỏi. Bạn vẫn có thể ôn bằng Lật thẻ.',
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 19, 14),
                  child: SizedBox(
                    width: double.infinity,
                    child: question == null
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_finished && _missed.isNotEmpty)
                                HubAction(
                                  'Luyện lại từ sai',
                                  onPressed: () =>
                                      _startReview(List.of(_missed)),
                                ),
                              if (_finished && _missed.isNotEmpty)
                                const SizedBox(height: 10),
                              HubAction(
                                'Về bộ thẻ',
                                secondary: true,
                                onPressed: _backToDeck,
                              ),
                            ],
                          )
                        : !_checked && _selected == null
                            ? FilledButton(
                                onPressed: null,
                                style: cefrHubButtonStyle(context),
                                child: const Text('Kiểm tra'),
                              )
                            : HubAction(
                                _checked
                                    ? (_index + 1 == _questions.length
                                        ? 'Xem kết quả'
                                        : 'Tiếp tục')
                                    : 'Kiểm tra',
                                onPressed: _checked
                                    ? _advance
                                    : () => _check(question),
                              ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _resultSummary(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final correct = _questions.length - _missed.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: LearnHub.surface(context, color: LearnHub.gold),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.emoji_events_outlined, color: LearnHub.ink),
                const SizedBox(height: 8),
                Text(
                  '$correct/${_questions.length} câu đúng',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: LearnHub.ink,
                  ),
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: correct / _questions.length,
                    minHeight: 8,
                    color: LearnHub.ink,
                    backgroundColor: LearnHub.ink.withValues(alpha: .18),
                    semanticsLabel: 'Tỷ lệ câu đúng trong lượt này',
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Điểm luyện từ, không phải đánh giá trình độ CEFR.',
                  style:
                      theme.textTheme.bodySmall?.copyWith(color: LearnHub.ink),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        _receiptStatus(),
        const SizedBox(height: 20),
        if (_missed.isEmpty)
          Text('Không có từ cần ôn lại.', style: theme.textTheme.bodyMedium)
        else ...[
          Text('Từ cần ôn lại', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final item in _missed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: DecoratedBox(
                decoration:
                    LearnHub.surface(context, color: colors.surface, depth: 0),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    children: [
                      ExcludeSemantics(
                        child: Icon(Icons.refresh_rounded,
                            color: colors.onSurface),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_displayFirstLetter(item.word.title),
                                style: theme.textTheme.titleSmall),
                            Text(_displayFirstLetter(item.word.viword.trim()),
                                style: theme.textTheme.bodyMedium),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
        if (_missed.isEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => _startReview(_initialQuestions),
              child: const Text('Làm lại từ đầu'),
            ),
          ),
      ],
    );
  }

  Widget _feedback(
    BuildContext context,
    CefrPracticeQuestion question, {
    required bool correct,
  }) {
    final word = question.word;
    return Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: LearnHub.surface(
          context,
          color: correct ? LearnHub.mint : LearnHub.peach,
          depth: 0,
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: LearnHub.ink),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  correct ? 'Chính xác!' : 'Chưa đúng',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Text('${_displayFirstLetter(word.title)} · '
                    '${_displayFirstLetter(word.viword.trim())}'),
                if (word.videscription.trim().isNotEmpty &&
                    cefrPracticeCanonical(word.videscription) !=
                        cefrPracticeCanonical(word.viword))
                  Text(word.videscription.trim()),
                if (word.example.trim().isNotEmpty) Text(word.example.trim()),
                if (word.exampleVi.trim().isNotEmpty)
                  Text(word.exampleVi.trim()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CefrOption extends StatelessWidget {
  const _CefrOption({
    required this.index,
    required this.label,
    required this.selected,
    required this.checked,
    required this.correct,
    required this.onTap,
  });

  final int index;
  final String label;
  final bool selected, checked, correct;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final marked = checked && (selected || correct);
    final tint = marked
        ? correct
            ? LearnHub.mint
            : LearnHub.peach
        : colors.surface;
    final border = marked
        ? LearnHub.ink
        : selected
            ? colors.onSurface
            : colors.outline;
    return Semantics(
      selected: selected,
      child: OutlinedButton(
        key: ValueKey('cefr-option-$index'),
        style: ButtonStyle(
          alignment: AlignmentDirectional.centerStart,
          minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
          backgroundColor: WidgetStatePropertyAll(tint),
          foregroundColor: WidgetStatePropertyAll(
            marked ? LearnHub.ink : colors.onSurface,
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.button)),
          ),
          side: WidgetStatePropertyAll(
            BorderSide(color: border, width: selected || marked ? 2 : 1),
          ),
        ),
        onPressed: checked ? null : onTap,
        child: Text('${String.fromCharCode(65 + index)}.  $label'),
      ),
    );
  }
}
