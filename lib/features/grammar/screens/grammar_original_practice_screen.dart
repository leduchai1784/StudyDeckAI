import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/routes/study_time_tracking.dart';
import '../../../core/storage/user_scope.dart';
import '../../../services/grammar_original_receipts.dart';
import '../../../shared/responsive/responsive_builder.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/foundation_buttons.dart';
import '../../../shared/widgets/learn_hub.dart';
import '../data/grammar_original_practice.dart';
import '../widgets/grammar_answer_option.dart';

/// Short independent self-practice, never a fallback for a source assessment.
/// Its score is distinct from the existing exact server-scored section.
class GrammarOriginalPracticeScreen extends StatefulWidget {
  const GrammarOriginalPracticeScreen({
    super.key,
    required this.lessonId,
    required this.sectionId,
    required this.title,
    required this.lease,
    this.returnLabel = 'Về bài học',
  });

  final String lessonId, sectionId, title, returnLabel;
  final UserLease lease;

  @override
  State<GrammarOriginalPracticeScreen> createState() =>
      _GrammarOriginalPracticeScreenState();
}

class _GrammarOriginalPracticeScreenState
    extends State<GrammarOriginalPracticeScreen> {
  late final _items = GrammarOriginalPractice.questionsFor(
      widget.lessonId, widget.sectionId);
  late final GrammarOriginalReceipts? _receipts =
      widget.lease.owner == null
          ? null : GrammarOriginalReceipts(scope: widget.lease.scope);
  final _answers = <int, int>{};
  int _index = 0;
  bool _submitting = false;
  bool _saved = false;
  bool _saving = false;
  bool _confirmingDiscard = false;
  GrammarOriginalReceipt? _receipt;
  List<int> _review = const [];
  int? _reviewIndex;
  bool get _current => widget.lease.isCurrent;
  bool get _summary => _receipt != null;
  bool get _reviewing => _reviewIndex != null;
  bool get _receiptPending => _receipt != null && _receipts != null && !_saved;

  Future<void> _submit() async {
    if (_submitting || _summary || !_current || _items.isEmpty) return;
    setState(() => _submitting = true);
    try {
      final blank = _items.length - _answers.length;
      if (blank != 0) {
        // Flutter may deliver two callbacks from the same visible dialog
        // before its exit transition paints. Resolve only that route once.
        var responded = false;
        void respond(BuildContext dialogContext, bool? yes) {
          if (responded ||
              !dialogContext.mounted ||
              ModalRoute.of(dialogContext)?.isCurrent != true) {
            return;
          }
          responded = true;
          Navigator.of(dialogContext).pop(yes);
        }

        final yes = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => ListenableBuilder(
            listenable: widget.lease.scope,
            builder: (context, _) => !_current ? AlertDialog(
              title: const Text('Phiên học đã đổi tài khoản.'),
              actions: [TextButton(onPressed: () => respond(dialogContext, null),
                  child: const Text('Đóng'))],
            ) : AlertDialog(
            title: const Text('Nộp bài luyện?'),
            content: Text('Còn $blank câu bỏ trống.'),
            actions: [
              TextButton(onPressed: () => respond(dialogContext, false),
                  child: const Text('Làm tiếp')),
              TextButton(onPressed: () => respond(dialogContext, true),
                  child: const Text('Nộp bài')),
            ],
          )),
        );
        if (yes != true) return;
      }
      if (!mounted || !_current || ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      final receipt = GrammarOriginalReceipt.fromAnswers(
        attemptId: GrammarOriginalReceipt.newAttemptId(),
        lessonId: widget.lessonId,
        sectionId: widget.sectionId,
        receivedAt: DateTime.now(),
        answers: _answers,
      );
      setState(() => _receipt = receipt);
      await _save();
    } finally {
      if (mounted && _current) setState(() => _submitting = false);
    }
  }

  Future<void> _save() async {
    final receipt = _receipt;
    final repository = _receipts;
    if (receipt == null || repository == null ||
        _saving || _saved || _confirmingDiscard || !_current) {
      return;
    }
    setState(() => _saving = true);
    try {
      await repository.record(receipt);
      if (mounted && _current) setState(() => _saved = true);
    } catch (_) {
      // Retry the same frozen receipt. No false claim that storage succeeded.
    } finally {
      if (mounted && _current) setState(() => _saving = false);
    }
  }

  void _jump(int displayed, int index) {
    if (!_current || _submitting || _summary || _index != displayed) return;
    setState(() => _index = index);
  }

  void _openReview(bool onlyWrong) {
    if (!_current || _saving || _confirmingDiscard || _reviewing || _receipt == null) {
      return;
    }
    final receipt = _receipt!;
    final review = <int>[
      for (var i = 0; i < _items.length; i++)
        if (!onlyWrong || receipt.answers[i] != _items[i].correctIndex) i,
    ];
    if (review.isEmpty) return;
    setState(() {
      _review = review;
      _reviewIndex = 0;
    });
  }

  void _nextReview(int displayed) {
    if (!_current || _reviewIndex != displayed) return;
    setState(() => _reviewIndex =
        displayed + 1 < _review.length ? displayed + 1 : null);
  }

  void _resetPractice() {
    setState(() {
      _receipt = null;
      _saved = false;
      _answers.clear();
      _index = 0;
      _reviewIndex = null;
    });
  }

  Future<void> _leaveOrRestart({required bool restart}) async {
    if (!_current || !_summary || _saving || _submitting ||
        _confirmingDiscard || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    if (!_receiptPending) {
      if (restart) {
        _resetPractice();
      } else {
        Navigator.of(context).pop();
      }
      return;
    }
    setState(() => _confirmingDiscard = true);
    try {
      var responded = false;
      void respond(BuildContext dialogContext, bool? discard) {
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
        builder: (dialogContext) => ListenableBuilder(
          listenable: widget.lease.scope,
          builder: (context, _) => !_current ? AlertDialog(
            title: const Text('Phiên học đã đổi tài khoản.'),
            actions: [TextButton(onPressed: () => respond(dialogContext, null),
                child: const Text('Đóng'))],
          ) : AlertDialog(
            title: const Text('Điểm chưa được lưu'),
            content: Text(restart
                ? 'Nếu luyện lại lúc này, kết quả chưa lưu sẽ bị mất. '
                    'Bạn có thể ở lại để thử lưu lại.'
                : 'Nếu rời bài lúc này, kết quả chưa lưu sẽ bị mất. '
                    'Bạn có thể ở lại để thử lưu lại.'),
            actions: [
              TextButton(onPressed: () => respond(dialogContext, false),
                  child: const Text('Ở lại')),
              TextButton(onPressed: () => respond(dialogContext, true),
                  child: const Text('Bỏ kết quả')),
            ],
          ),
        ),
      );
      if (discard != true || !mounted || !_current ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      if (restart) {
        _resetPractice();
      } else {
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted && _current) {
        setState(() => _confirmingDiscard = false);
      } else {
        _confirmingDiscard = false;
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.lease.scope,
    builder: (context, _) => StudyTimeRoutePhase(
      active: _current && _items.isNotEmpty && (!_summary || _reviewing),
      child: _current && _items.isNotEmpty
          ? _content(context)
          : Scaffold(
              appBar: AppBar(leading: const AppBackButton(),
                  title: const Text('Luyện ngữ pháp')),
              body: Center(child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(_current
                    ? 'Không có bài luyện cho mục này.'
                    : 'Tài khoản đã thay đổi. Hãy mở lại bài.'),
              )),
            ),
    ),
  );

  Widget _content(BuildContext context) => PopScope(
    canPop: !_reviewing && !_receiptPending && !_saving && !_submitting,
    onPopInvokedWithResult: (didPop, _) {
      if (didPop || !_current) return;
      if (_reviewing) {
        setState(() => _reviewIndex = null);
      } else if (_receiptPending && !_saving) {
        unawaited(_leaveOrRestart(restart: false));
      }
    },
    child: Scaffold(
      appBar: AppBar(
        leading: AppBackButton(
          enabled: !_saving && !_submitting && !_confirmingDiscard,
          onPressed: _reviewing ? () => setState(() => _reviewIndex = null) : null,
        ),
        title: Text(_reviewing ? 'Ôn đáp án' :
            _summary ? 'Tổng kết bài luyện' : 'Luyện ngữ pháp'),
      ),
      body: ResponsiveContent(
        child: _reviewing
            ? _reviewQuestion(context)
            : _summary ? _report(context) : _practice(context),
      ),
      bottomNavigationBar: _reviewing ? _reviewActions() :
          _summary ? null : _practiceActions(),
    ),
  );

  Color _barColor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? LearnHub.green : const Color(0xff137142);

  Widget _card(BuildContext context, List<Widget> children) => DecoratedBox(
    decoration: LearnHub.surface(context),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        spacing: 12,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );

  Widget _practice(BuildContext context) {
    final index = _index;
    final question = _items[index];
    return ListView(
      key: ValueKey('grammar-original-question-$index'),
      padding: const EdgeInsets.all(16),
      children: [
        Text(widget.title, style: Theme.of(context).textTheme.titleMedium,
            maxLines: 2, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 4),
        Text('Bài luyện riêng StudyDeck • Không phải đề gốc',
            style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 12),
        Text('Câu ${index + 1}/${_items.length} • Đã chọn ${_answers.length}/${_items.length}'),
        const SizedBox(height: 4),
        LinearProgressIndicator(
          key: const ValueKey('grammar-original-progress'),
          value: _answers.length / _items.length,
          color: _barColor(context),
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
          semanticsLabel: 'Tiến độ trả lời',
        ),
        const SizedBox(height: 12),
        _card(context, [
          Text(question.questionText,
              style: Theme.of(context).textTheme.titleLarge),
        ]),
        const SizedBox(height: 12),
        for (var option = 0; option < question.options.length; option++)
          GrammarAnswerOption(
            key: ValueKey('grammar-original-answer-$index-$option'),
            label: String.fromCharCode(65 + option),
            answer: question.options[option],
            answered: false,
            selected: _answers[index] == option,
            correct: false,
            onTap: _submitting ? null : () {
              if (!_current || _submitting || _summary || _index != index) return;
              setState(() {
                if (_answers[index] == option) {
                  _answers.remove(index);
                } else {
                  _answers[index] = option;
                }
              });
            },
          ),
      ],
    );
  }

  Widget _practiceActions() {
    final index = _index;
    return SafeArea(top: false, child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
      child: Row(children: [
        Expanded(child: SecondaryButton(label: 'Câu trước',
            onPressed: index == 0 || _submitting ? null : () => _jump(index, index - 1))),
        const SizedBox(width: 8),
        Expanded(child: PrimaryButton(
          label: _submitting ? 'Đang nộp…' :
              index + 1 == _items.length ? 'Nộp bài' : 'Câu tiếp',
          onPressed: _submitting ? null :
              index + 1 == _items.length ? _submit : () => _jump(index, index + 1),
        )),
      ]),
    ));
  }

  Widget _report(BuildContext context) {
    final receipt = _receipt!;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _card(context, [
          Text('Đúng ${receipt.correct}/${receipt.total} câu',
              style: Theme.of(context).textTheme.headlineSmall),
          LinearProgressIndicator(
            value: receipt.correct / receipt.total,
            color: _barColor(context),
            backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
          ),
          Text('Sai ${receipt.wrong} • Bỏ trống ${receipt.blank}'),
          const Text('Điểm bài luyện riêng, không thay thế điểm đề gốc hoặc trình độ IELTS.'),
          if (_receipts == null)
            const Text('Lượt này không lưu vào tiến độ.')
          else if (_saved)
            const Text('Đã lưu kết quả trên thiết bị này.')
          else ...[
            Text(_saving ? 'Đang lưu kết quả…' :
                'Chưa lưu được kết quả trên thiết bị.'),
            if (!_saving)
              TextButton(onPressed: _save, child: const Text('Thử lưu lại')),
          ],
        ]),
        const SizedBox(height: 12),
        if (receipt.wrong + receipt.blank > 0) ...[
          PrimaryButton(
              label: 'Ôn câu chưa đúng (${receipt.wrong + receipt.blank})',
              onPressed: _saving ? null : () => _openReview(true)),
          const SizedBox(height: 8),
        ],
        SecondaryButton(label: 'Ôn tất cả đáp án',
            onPressed: _saving ? null : () => _openReview(false)),
        const SizedBox(height: 8),
        SecondaryButton(label: 'Luyện lại',
            onPressed: _saving || _submitting || _confirmingDiscard
                ? null : () => _leaveOrRestart(restart: true)),
        const SizedBox(height: 8),
        SecondaryButton(label: widget.returnLabel,
            onPressed: _saving || _submitting || _confirmingDiscard
                ? null : () => _leaveOrRestart(restart: false)),
      ],
    );
  }

  Widget _reviewQuestion(BuildContext context) {
    final index = _review[_reviewIndex!];
    final question = _items[index];
    final answer = _receipt!.answers[index];
    return ListView(
      key: ValueKey('grammar-original-review-$index'),
      padding: const EdgeInsets.all(16),
      children: [
        Text('Ôn ${_reviewIndex! + 1}/${_review.length} • Câu ${index + 1}'),
        LinearProgressIndicator(
          value: (_reviewIndex! + 1) / _review.length,
          color: _barColor(context),
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        ),
        const SizedBox(height: 12),
        _card(context, [
          Text(question.questionText,
              style: Theme.of(context).textTheme.titleLarge),
          if (answer == null) const Text('Bỏ trống lượt gốc'),
        ]),
        const SizedBox(height: 12),
        for (var i = 0; i < question.options.length; i++)
          GrammarAnswerOption(
            label: String.fromCharCode(65 + i),
            answer: question.options[i],
            answered: true,
            selected: answer == i,
            correct: question.correctIndex == i,
            onTap: null,
          ),
        _card(context, [
          Text(question.explanation),
          const Text('Điểm lượt gốc không đổi.'),
        ]),
      ],
    );
  }

  Widget _reviewActions() {
    final displayed = _reviewIndex!;
    return SafeArea(top: false, child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
      child: PrimaryButton(
        label: displayed + 1 == _review.length ? 'Về tổng kết' : 'Câu tiếp',
        onPressed: () => _nextReview(displayed),
      ),
    ));
  }
}
