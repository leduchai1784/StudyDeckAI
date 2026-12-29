import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../app/routes/study_time_tracking.dart';
import '../../../core/storage/user_scope.dart';
import '../../../models/edu_word.dart';
import '../../../services/tts_service.dart';
import '../../../services/vocabulary_practice_score_repository.dart';
import '../../../services/vocabulary_practice_source.dart';
import '../../../shared/widgets/learn_hub.dart';
import '../widgets/cefr_exercise_controls.dart';
import '../widgets/vocabulary_audio_feedback.dart';
import 'ielts_practice_questions.dart';

/// Meaning-choice practice from an already-authorized topic. Only the
/// completed first-round score is retained on-device; no SRS writes.
class IeltsVocabularyPracticeScreen extends StatefulWidget {
  const IeltsVocabularyPracticeScreen({
    super.key,
    required this.deckTitle,
    required this.words,
    this.deckId,
    this.sourceBinding,
    this.sourceLease,
    this.isCurrent,
    this.random,
    this.playWord,
  });

  final String deckTitle;
  final String? deckId;
  final VocabularyPracticeSourceBinding? sourceBinding;
  final UserLease? sourceLease;
  final List<EduWord> words;
  final bool Function()? isCurrent;
  final Random? random;
  @visibleForTesting
  final Future<void> Function(String)? playWord;

  @override
  State<IeltsVocabularyPracticeScreen> createState() => _PracticeState();
}

class _PracticeState extends State<IeltsVocabularyPracticeScreen> {
  final _scroll = ScrollController();
  late final List<IeltsPracticeQuestion> _initialQuestions;
  late List<IeltsPracticeQuestion> _questions;
  final _missed = <IeltsPracticeQuestion>[];
  int _index = 0;
  int? _originalCorrect;
  int? _originalTotal;
  int? _selected;
  bool _checked = false, _finished = false, _expired = false, _retrying = false;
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
    return origin != null && !binding.isCefr &&
        binding.deckId == widget.deckId && binding.matchesWords(widget.words);
  }
  final _scores = VocabularyPracticeScoreRepository();
  VocabularyPracticeScore? _originalScore;
  bool _savingScore = false, _scoreSaved = false, _saveFailed = false;
  bool _leaving = false;
  int? _playingWord;
  int _playbackVersion = 0;
  final _wordPlaybackOwner = Object();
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
        ? List.unmodifiable(
            buildIeltsPracticeQuestions(widget.words, random: widget.random))
        : const [];
    _questions = _initialQuestions;
    UserScope.instance.addListener(_onAccountChanged);
  }

  void _onAccountChanged() {
    if (!mounted || _current || _expired) return;
    _cancelPlayback();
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
    _cancelPlayback();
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
      try {
        _originalScore ??= VocabularyPracticeScore.firstRound(
          deckId: widget.deckId!,
          kind: VocabularyPracticeKind.ielts,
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

  void _startReview(List<IeltsPracticeQuestion> questions) {
    if (!_current || !_finished || questions.isEmpty) return;
    // Review either the current mistakes or the original full question set.
    // Neither review can create or replace the first-round receipt.
    final next = List<IeltsPracticeQuestion>.unmodifiable(questions);
    _cancelPlayback();
    setState(() {
      _questions = next;
      _missed.clear();
      _index = 0;
      _selected = null;
      _checked = false;
      _finished = false;
      _retrying = true;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _cancelPlayback() {
    ++_playbackVersion;
    if (widget.playWord == null) {
      unawaited(TtsService().stopOwned(_wordPlaybackOwner));
    }
    _playingWord = null;
  }

  Future<void> _playWrongWord(IeltsPracticeQuestion question) async {
    if (!_current ||
        !_finished ||
        _playingWord != null ||
        !_missed.contains(question)) {
      return;
    }
    final version = ++_playbackVersion;
    setState(() => _playingWord = question.word.id);
    try {
      final fixture = widget.playWord;
      if (fixture != null) {
        await fixture(question.word.title);
      } else {
        await playVocabularyWord(context, TtsService(), question.word.title,
          owner: _wordPlaybackOwner,
          isCurrent: () => mounted && _current && _finished &&
              version == _playbackVersion && _missed.contains(question));
      }
    } catch (_) {
      if (mounted && _current && version == _playbackVersion) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Chưa phát được âm thanh. Vui lòng thử lại.'),
        ));
      }
    } finally {
      if (mounted && _current && version == _playbackVersion) {
        setState(() => _playingWord = null);
      }
    }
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
        appBar: AppBar(title: const Text('Luyện từ IELTS')),
        body: const Center(
          child: Text('Phiên luyện đã kết thúc vì tài khoản thay đổi.'),
        ),
      );
    }
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final question = !_finished && _questions.isNotEmpty
        ? _questions[_index]
        : null;
    return Scaffold(
      appBar: AppBar(title: const Text('Luyện từ IELTS')),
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
                      Text(
                        _finished ? 'Kết quả luyện từ' : widget.deckTitle,
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      if (question != null) ...[
                        if (_retrying) const Text('Đang ôn lại từ vựng'),
                        Text('Câu ${_index + 1} / ${_questions.length}',
                            style: theme.textTheme.bodyMedium),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value:
                              (_index + (_checked ? 1 : 0)) / _questions.length,
                          color: colors.primary,
                          semanticsLabel: 'Tiến độ lượt luyện',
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
                                Text('Chọn nghĩa tiếng Việt',
                                    style: theme.textTheme.bodyMedium
                                        ?.copyWith(color: LearnHub.ink)),
                                const SizedBox(height: 4),
                                Text(question.word.title,
                                    style: theme.textTheme.headlineSmall
                                        ?.copyWith(color: LearnHub.ink)),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        for (var i = 0; i < question.options.length; i++)
                          _option(context, question, i),
                      ] else if (_finished) ...[
                        Text(widget.deckTitle, style: theme.textTheme.bodyMedium),
                        const SizedBox(height: 12),
                        _resultSummary(context),
                      ] else
                        const Text(
                          'Bộ thẻ chưa có đủ nghĩa khác nhau để luyện chọn đáp án.',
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
                              if (_finished && _missed.isNotEmpty) ...[
                                HubAction(
                                  'Ôn sai (${_missed.length})',
                                  onPressed: () => _startReview(_missed),
                                ),
                                const SizedBox(height: 8),
                              ],
                              if (_finished) ...[
                                HubAction(
                                  'Học lại',
                                  secondary: _missed.isNotEmpty,
                                  onPressed: () => _startReview(_initialQuestions),
                                ),
                                const SizedBox(height: 8),
                              ],
                              TextButton(
                                onPressed: _backToDeck,
                                child: const Text('Về chủ đề'),
                              ),
                            ],
                          )
                        : !_checked && _selected == null
                            ? FilledButton(
                                style: cefrHubButtonStyle(context),
                                onPressed: null,
                                child: const Text('Nộp đáp án'),
                              )
                            : HubAction(
                                _checked
                                    ? (_index + 1 == _questions.length
                                        ? 'Tổng kết'
                                        : 'Tiếp tục')
                                    : 'Nộp đáp án',
                                onPressed: _checked
                                    ? _advance
                                    : () => _submit(question),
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
    final total = _questions.length;
    final correct = total - _missed.length;
    final ratio = correct / total;
    final percent = (ratio * 100).round();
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
                Text('Đúng $correct / $total',
                    style: theme.textTheme.headlineSmall
                        ?.copyWith(color: LearnHub.ink)),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 8,
                    color: LearnHub.ink,
                    backgroundColor: LearnHub.ink.withValues(alpha: .18),
                    semanticsLabel: 'Tỷ lệ câu đúng trong lượt này',
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 16,
                  runSpacing: 4,
                  children: [
                    Text('$percent% chính xác',
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: LearnHub.ink)),
                    Text('Sai ${_missed.length} câu',
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: LearnHub.ink)),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Điểm luyện từ, không phải band IELTS; không đổi lịch ôn.',
                  style: theme.textTheme.bodySmall?.copyWith(color: LearnHub.ink),
                ),
              ],
            ),
          ),
        ),
        if (_retrying && _originalTotal != null) ...[
          const SizedBox(height: 10),
          Text('Lượt đầu: $_originalCorrect / $_originalTotal'),
        ],
        const SizedBox(height: 10),
        _receiptStatus(),
        const SizedBox(height: 16),
        if (_missed.isEmpty)
          Text('Không có từ cần ôn lại.', style: theme.textTheme.bodyMedium)
        else ...[
          Text('Từ cần ôn lại (${_missed.length})',
              style: theme.textTheme.titleMedium),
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
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.word.title,
                                style: theme.textTheme.titleSmall),
                            Text(item.options[item.correctIndex],
                                style: theme.textTheme.bodyMedium),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        key: ValueKey('ielts-review-audio-${item.word.id}'),
                        tooltip: 'Nghe ${item.word.title}',
                        style: cefrHubButtonStyle(
                            context, tint: LearnHub.sky, compact: true),
                        icon: const Icon(Icons.volume_up_rounded),
                        onPressed: _playingWord == null
                            ? () => _playWrongWord(item)
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ],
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
    final border = correct
        ? AppTheme.success
        : wrong
            ? const Color(0xFFAB2929)
            : selected && !_checked
                ? colors.primary
                : colors.outline;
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
