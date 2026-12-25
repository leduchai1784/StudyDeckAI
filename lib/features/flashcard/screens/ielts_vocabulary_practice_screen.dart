import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../../models/edu_word.dart';
import '../../../services/vocabulary_practice_score_repository.dart';
import '../../../shared/widgets/learn_hub.dart';
import 'ielts_practice_questions.dart';

/// Meaning-choice practice from an already-authorized topic. Only the
/// completed first-round score is retained on-device; no SRS writes.
class IeltsVocabularyPracticeScreen extends StatefulWidget {
  const IeltsVocabularyPracticeScreen({
    super.key,
    required this.deckTitle,
    required this.words,
    this.deckId,
    this.isCurrent,
    this.random,
  });

  final String deckTitle;
  final String? deckId;
  final List<EduWord> words;
  final bool Function()? isCurrent;
  final Random? random;

  @override
  State<IeltsVocabularyPracticeScreen> createState() => _PracticeState();
}

class _PracticeState extends State<IeltsVocabularyPracticeScreen> {
  final _scroll = ScrollController();
  late List<IeltsPracticeQuestion> _questions;
  final _missed = <IeltsPracticeQuestion>[];
  int _index = 0;
  int? _originalCorrect;
  int? _originalTotal;
  int? _selected;
  bool _checked = false, _finished = false, _expired = false, _retrying = false;
  final _lease = UserScope.instance.capture();
  final _scores = VocabularyPracticeScoreRepository();
  VocabularyPracticeScore? _originalScore;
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
      !_expired && _lease.isCurrent && (widget.isCurrent?.call() ?? true);

  @override
  void initState() {
    super.initState();
    _questions = _current
        ? buildIeltsPracticeQuestions(widget.words, random: widget.random)
        : const [];
    UserScope.instance.addListener(_onAccountChanged);
  }

  void _onAccountChanged() {
    if (!mounted || _current || _expired) return;
    setState(() {
      _expired = true;
      _questions = const [];
      _missed.clear();
      _selected = null;
    });
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_onAccountChanged);
    _scroll.dispose();
    super.dispose();
  }

  void _submit(IeltsPracticeQuestion question) {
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
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (_finished &&
        !_retrying &&
        _lease.owner != null &&
        widget.deckId?.trim().isNotEmpty == true) {
      _originalScore ??= VocabularyPracticeScore.firstRound(
        deckId: widget.deckId!,
        kind: VocabularyPracticeKind.ielts,
        correct: _originalCorrect!,
        total: _originalTotal!,
      );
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
          Text(_scoreSaved
              ? 'Đã lưu điểm lượt đầu trên thiết bị.'
              : _savingScore
                  ? 'Đang lưu điểm lượt đầu...'
                  : _saveFailed
                      ? 'Chưa lưu được điểm lượt đầu.'
                      : 'Điểm lượt đầu chưa được lưu vào tài khoản.'),
          if (_saveFailed)
            TextButton(
              onPressed: _saveOriginalScore,
              child: const Text('Thử lưu lại'),
            ),
        ],
      );

  void _retryMissed() {
    if (!_current || !_finished || _missed.isEmpty) return;
    setState(() {
      _questions = List.unmodifiable(_missed);
      _missed.clear();
      _index = 0;
      _selected = null;
      _checked = false;
      _finished = false;
      _retrying = true;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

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
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Ở lại'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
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

  @override
  Widget build(BuildContext context) => PopScope<void>(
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
      );

  Widget _buildPage(BuildContext context) {
    final question = _current && !_finished && _questions.isNotEmpty
        ? _questions[_index]
        : null;
    return Scaffold(
      appBar: AppBar(
        title: Text(_finished && _current ? 'Tổng kết' : 'Luyện từ IELTS'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(16, 12, 19, 24),
              children: [
                if (!_current)
                  const Text('Phiên luyện đã kết thúc vì tài khoản thay đổi.')
                else ...[
                  Text(
                    widget.deckTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  if (_questions.isEmpty)
                    const Text(
                      'Bộ thẻ chưa có đủ nghĩa khác nhau để luyện chọn đáp án.',
                    )
                  else if (_finished) ...[
                    _panel(
                      context,
                      'Đúng ${_questions.length - _missed.length} / ${_questions.length}',
                      'Điểm luyện từ, không phải band IELTS; không đổi lịch ôn.',
                      LearnHub.mint,
                    ),
                    if (_retrying && _originalTotal != null) ...[
                      const SizedBox(height: 10),
                      Text('Lượt đầu: $_originalCorrect / $_originalTotal'),
                    ],
                    const SizedBox(height: 10),
                    _receiptStatus(),
                    if (_missed.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      HubAction(
                        'Luyện lại từ sai (${_missed.length})',
                        onPressed: _retryMissed,
                      ),
                    ],
                  ] else if (question != null) ...[
                    if (_retrying) const Text('Đang luyện lại từ sai'),
                    Text('Câu ${_index + 1} / ${_questions.length}'),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: (_index + (_checked ? 1 : 0)) / _questions.length,
                      semanticsLabel: 'Tiến độ lượt luyện',
                    ),
                    const SizedBox(height: 16),
                    _panel(
                      context,
                      question.word.title,
                      'Chọn nghĩa tiếng Việt',
                      LearnHub.gold,
                    ),
                    const SizedBox(height: 14),
                    for (var i = 0; i < question.options.length; i++)
                      _option(context, question, i),
                    if (_checked) ...[
                      const SizedBox(height: 12),
                      HubAction(
                        _index + 1 == _questions.length
                            ? 'Tổng kết'
                            : 'Tiếp tục',
                        onPressed: _advance,
                      ),
                    ] else
                      FilledButton(
                        onPressed:
                            _selected == null ? null : () => _submit(question),
                        child: const Text('Nộp đáp án'),
                      ),
                  ],
                ],
                if (question == null) ...[
                  const SizedBox(height: 16),
                  HubAction(
                    'Về bộ thẻ',
                    onPressed: _backToDeck,
                    secondary: _finished && _missed.isNotEmpty,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _panel(
    BuildContext context,
    String title,
    String subtitle,
    Color tint,
  ) {
    return DecoratedBox(
      decoration: LearnHub.surface(context, color: tint),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(color: LearnHub.ink),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: LearnHub.ink),
            ),
          ],
        ),
      ),
    );
  }

  Widget _option(BuildContext context, IeltsPracticeQuestion question, int i) {
    final selected = _selected == i;
    final correct = _checked && i == question.correctIndex;
    final wrong = _checked && selected && !correct;
    final tint = correct
        ? AppTheme.successContainer
        : wrong
            ? const Color(0xFFFDE7E5)
            : selected
                ? LearnHub.sky
                : null;
    final colors = AppColors.of(context);
    final ink = tint == null ? colors.onSurface : LearnHub.ink;
    final border = selected && !_checked ? colors.primary : colors.outline;
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Semantics(
        selected: selected,
        button: true,
        enabled: !_checked,
        value: correct
            ? 'Đáp án đúng'
            : wrong
                ? 'Bạn đã chọn sai'
                : null,
        child: Material(
          color: tint ?? colors.surface,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: border, width: selected ? 2 : 1),
          ),
          child: InkWell(
            onTap: _checked
                ? null
                : () {
                    // The previous frame may still accept a tap immediately
                    // after submit. Do not let it change the checked answer.
                    if (_current &&
                        !_finished &&
                        !_checked &&
                        identical(_questions[_index], question)) {
                      setState(() => _selected = i);
                    }
                  },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                child: Row(
                  children: [
                    Icon(
                      correct
                          ? Icons.check_circle_outline
                          : wrong
                              ? Icons.cancel_outlined
                              : selected
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_off,
                      color: correct
                          ? AppTheme.success
                          : wrong
                              ? const Color(0xFFAB2929)
                              : ink,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        question.options[i],
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(color: ink),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
