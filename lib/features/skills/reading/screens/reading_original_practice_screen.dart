import '../../../../app/routes/study_time_tracking.dart';
import '../../../../core/storage/user_scope.dart';
import '../../../../services/reading_original_receipts.dart';
import 'package:flutter/material.dart';

import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/foundation_buttons.dart';
import '../../../../shared/widgets/learn_hub.dart';
import '../data/reading_original_practice.dart';

class ReadingOriginalPracticeScreen extends StatefulWidget {
  const ReadingOriginalPracticeScreen({
    super.key,
    this.returnLabel = 'Về danh sách Reading',
    this.ownerLease,
    this.extended = false,
    this.onSessionClosed,
  });

  final String returnLabel;
  final UserLease? ownerLease;
  final bool extended;
  /// Optional UI launch lifetime. Transferred across summary/retry, never a receipt.
  final VoidCallback? onSessionClosed;

  @override
  State<ReadingOriginalPracticeScreen> createState() =>
      _ReadingOriginalPracticeScreenState();
}

class _ReadingOriginalPracticeScreenState
    extends State<ReadingOriginalPracticeScreen> {
  // Even the catalog's short practice is owned by the session that opened it.
  // Guests may still practise; the account ledger itself excludes guests.
  late final _lease = widget.ownerLease ?? UserScope.instance.capture();
  final _answers = <int, int>{};
  int _question = 0;
  bool _questionsOpen = false;
  bool _submitting = false;
  bool _sessionTransferred = false;
  final _viewOffsets = <String, double>{};
  var _scroll = ScrollController(keepScrollOffset: false);
  List<ReadingOriginalQuestion> get _items => widget.extended
      ? ReadingOriginalExtended.questions : ReadingOriginalPractice.questions;
  int get _part => _items[_question].part;
  late final ReadingOriginalReceipts? _receipts =
      widget.extended && _lease.owner != null
          ? ReadingOriginalReceipts(scope: _lease.scope) : null;
  String get _viewIdentity => _questionsOpen
      ? 'question-$_question' : 'passage-$_part';

  @override
  void dispose() {
    _scroll.dispose();
    if (!_sessionTransferred) widget.onSessionClosed?.call();
    super.dispose();
  }

  void _switchView({required bool questions, required int index}) {
    if (_submitting || !_lease.isCurrent ||
        (_questionsOpen == questions && _question == index)) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final previous = _scroll;
    if (previous.hasClients) _viewOffsets[_viewIdentity] = previous.offset;
    setState(() {
      _questionsOpen = questions;
      _question = index;
      _scroll = ScrollController(
        initialScrollOffset: _viewOffsets[_viewIdentity] ?? 0,
        keepScrollOffset: false,
      );
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
  }

  void _selectTab(bool questions) => _switchView(questions: questions, index: _question);

  void _selectQuestion(int index) => _switchView(questions: true, index: index);

  Widget _guardOverlay(BuildContext context, WidgetBuilder current,
      WidgetBuilder expired) {
    final lease = _lease;
    return ListenableBuilder(
      listenable: lease.scope,
      builder: (context, _) =>
          lease.isCurrent ? current(context) : expired(context),
    );
  }

  Widget _expiredDialog(BuildContext context) => AlertDialog(
    title: const Text('Phiên học đã đổi tài khoản.'),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context),
          child: const Text('Đóng')),
    ],
  );

  Future<void> _submit() async {
    if (_submitting || !_lease.isCurrent) return;
    setState(() => _submitting = true);
    var openedSummary = false;
    try {
      final blank = _items.length - _answers.length;
      if (blank > 0) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => _guardOverlay(context, (context) => AlertDialog(
            title: const Text('Nộp bài đọc?'),
            content: Text('Còn $blank câu bỏ trống.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Làm tiếp'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Nộp bài'),
              ),
            ],
          ), _expiredDialog),
        );
        if (confirmed != true) return;
      }
      if (!mounted || !_lease.isCurrent) return;
      final answers = Map<int, int>.unmodifiable(_answers);
      final returnLabel = widget.returnLabel;
      final ownerLease = _lease;
      final extended = widget.extended;
      final onSessionClosed = widget.onSessionClosed;
      final receipts = _receipts;
      ReadingOriginalReceipt? receipt;
      var saved = false;
      if (receipts != null) {
        receipt = ReadingOriginalReceipt.fromAnswers(
          attemptId: ReadingOriginalReceipt.newAttemptId(),
          receivedAt: DateTime.now(),
          answers: answers,
        );
        try {
          await receipts.record(receipt);
          saved = true;
        } catch (_) {
          // The exact answers stay frozen; retry this same receipt from summary.
        }
      }
      if (!mounted || !ownerLease.isCurrent) return;
      Navigator.of(context).pushReplacement<void, void>(
        MaterialPageRoute(
          // The score overview is not an activity. The summary screen
          // announces its study phase only while reviewing actual content.
          builder: (_) => _ReadingOriginalSummary(
            answers: answers,
            returnLabel: returnLabel,
            ownerLease: ownerLease,
            extended: extended,
            receipt: receipt,
            receipts: receipts,
            saved: saved,
            onSessionClosed: onSessionClosed,
          ),
        ),
      );
      _sessionTransferred = true;
      openedSummary = true;
    } finally {
      if (!openedSummary && mounted && _lease.isCurrent) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => _PracticeLeaseBoundary(
        lease: _lease,
        active: !_submitting,
        builder: _buildPractice,
        title: widget.extended ? 'Luyện đọc 40 câu' : 'Thử thách hôm nay',
      );

  Widget _buildPractice(BuildContext context) {
    final total = _items.length;
    return Scaffold(
      bottomNavigationBar: _questionsOpen ? _questionActions(total, _question) :
          SafeArea(top: false, child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            child: PrimaryButton(label: 'Sang câu hỏi',
                onPressed: () => _selectTab(true)),
          )),
      appBar: AppBar(
        title: Text(widget.extended ? 'Luyện đọc 40 câu' : 'Luyện đọc có chấm'),
        leading: const AppBackButton(),
      ),
      body: FocusTraversalGroup(
        child: ResponsiveContent(
          reading: true,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Row(
                  children: [
                    Expanded(child: _tab('Bài đọc', false)),
                    const SizedBox(width: 8),
                    Expanded(child: _tab('Câu hỏi', true)),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(_questionsOpen ?
                        'Câu ${_question + 1}/$total • Đã trả lời ${_answers.length}/$total' :
                        'Đã trả lời ${_answers.length}/$total'),
                    if (widget.extended)
                      TextButton.icon(
                        key: const ValueKey('reading-original-jump'),
                        onPressed: _submitting ? null : _jump,
                        icon: const Icon(Icons.grid_view_rounded),
                        label: Text('Phần ${_part + 1}/3 • Chọn câu'),
                      ),
                    const SizedBox(height: 4),
                    LinearProgressIndicator(
                      value: _answers.length / total,
                      color: _originalProgressFill(Theme.of(context).colorScheme),
                      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                      semanticsLabel: 'Đã trả lời ${_answers.length} trên $total câu',
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _questionsOpen
                    ? _questions(context)
                    : _passage(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tab(String title, bool questionsTab) => ChoiceChip(
        key: ValueKey(questionsTab ? 'reading-original-questions' : 'reading-original-passage'),
        label: SizedBox(
          width: double.infinity,
          child: Text(title, textAlign: TextAlign.center),
        ),
        showCheckmark: false,
        selected: _questionsOpen == questionsTab,
        selectedColor: LearnHub.mint,
        labelStyle: _questionsOpen == questionsTab
            ? const TextStyle(color: LearnHub.ink)
            : null,
        onSelected: (_) => _selectTab(questionsTab),
      );

  Widget _passage(BuildContext context) => ListView(
        key: const ValueKey('reading-original-passage-scroll'),
        controller: _scroll,
        primary: false,
        padding: const EdgeInsets.all(16),
        children: [
          _OriginalPanel(
            children: [
              Text(widget.extended ? ReadingOriginalExtended.titles[_part] : ReadingOriginalPractice.title,
                  style: Theme.of(context).textTheme.headlineSmall),
              const Text('Bài luyện StudyDeck • Không phải đề IELTS'),
              for (final paragraph in (widget.extended
                  ? ReadingOriginalExtended.passages[_part]
                  : ReadingOriginalPractice.paragraphs))
                SelectableText(paragraph),
            ],
          ),

        ],
      );

  Widget _questions(BuildContext context) {
    final index = _question;
    final question = _items[index];
    return ListView(
      // Preserve question scroll when switching to the passage and back.
      key: ValueKey('reading-original-question-$index'),
      controller: _scroll,
      primary: false,
      padding: const EdgeInsets.all(16),
      children: [

        _OriginalPanel(
          children: [
            Text(question.fact
                ? 'Chọn theo thông tin có trong bài đọc.'
                : 'Chọn một đáp án.'),
            Text(question.text, style: Theme.of(context).textTheme.titleMedium),
            for (var i = 0; i < question.options.length; i++)
              SizedBox(
                width: double.infinity,
                child: ChoiceChip(
                  key: ValueKey('reading-original-answer-$index-$i'),
                  label: SizedBox(
                    width: double.infinity,
                    child: Text(question.options[i]),
                  ),
                  selected: _answers[index] == i,
                  selectedColor: LearnHub.sky,
                  checkmarkColor: _answers[index] == i ? LearnHub.ink : null,
                  labelStyle: _answers[index] == i
                      ? const TextStyle(color: LearnHub.ink)
                      : null,
                  onSelected: (selected) {
                    if (_submitting || !_lease.isCurrent) return;
                    setState(() {
                      if (selected) {
                        _answers[index] = i;
                      } else {
                        _answers.remove(index);
                      }
                    });
                  },
                ),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _jump() async {
    if (_submitting || !_lease.isCurrent) return;
    final index = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _guardOverlay(context, (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .70),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: const Text('Chọn câu hỏi'),
                trailing: IconButton(
                  tooltip: 'Đóng',
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
              Flexible(child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  for (var part = 0; part < 3; part++) ...[
                    Text('Phần ${part + 1}'),
                    Wrap(spacing: 8, children: [
                      for (var i = 0; i < _items.length; i++)
                        if (_items[i].part == part)
                          ChoiceChip(
                            key: ValueKey('reading-original-jump-$i'),
                            label: Text(
                              '${i + 1}${_answers.containsKey(i) ? " ✓" : ""}',
                            ),
                            selected: i == _question,
                            selectedColor: LearnHub.sky,
                            labelStyle: i == _question
                                ? const TextStyle(color: LearnHub.ink) : null,
                            onSelected: (_) => Navigator.pop(context, i),
                          ),
                    ]),
                    const SizedBox(height: 8),
                  ],
                ],
              )),
            ],
          ),
        ),
      ), (context) => SafeArea(
        child: ListTile(
          title: const Text('Phiên học đã đổi tài khoản.'),
          trailing: IconButton(
            tooltip: 'Đóng',
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.pop(context),
          ),
        ),
      )),
    );
    if (index != null && mounted && !_submitting &&
        _lease.isCurrent) {
      _selectQuestion(index);
    }
  }

  // Taps before the next frame must target the same adjacent question.
  Widget _questionActions(int total, int index) => SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.bottomCenter,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: SecondaryButton(
                      label: 'Câu trước',
                      onPressed: index == 0
                          ? null
                          : () => _selectQuestion(index - 1),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: PrimaryButton(
                      label: index == total - 1 ? 'Nộp bài' : 'Câu tiếp',
                      onPressed: index == total - 1
                          ? _submit
                          : () => _selectQuestion(index + 1),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

class _ReadingOriginalSummary extends StatefulWidget {
  const _ReadingOriginalSummary({
    required this.answers,
    required this.returnLabel,
    this.ownerLease,
    required this.extended,
    this.receipt,
    this.receipts,
    required this.saved,
    this.onSessionClosed,
  });

  final Map<int, int> answers;
  final String returnLabel;
  final UserLease? ownerLease;
  final bool extended, saved;
  final ReadingOriginalReceipt? receipt;
  final ReadingOriginalReceipts? receipts;
  final VoidCallback? onSessionClosed;

  @override
  State<_ReadingOriginalSummary> createState() => _ReadingOriginalSummaryState();
}

enum _OriginalReviewFilter { all, incorrect, blank }

class _ReadingOriginalSummaryState extends State<_ReadingOriginalSummary> {
  List<ReadingOriginalQuestion> get _questions => widget.extended
      ? ReadingOriginalExtended.questions : ReadingOriginalPractice.questions;
  late bool _saved = widget.saved;
  bool _saving = false;
  bool _sessionTransferred = false;

  @override
  void dispose() {
    if (!_sessionTransferred) widget.onSessionClosed?.call();
    super.dispose();
  }

  Future<void> _retrySave() async {
    if (_saving || _saved || !_current || widget.receipt == null) return;
    setState(() => _saving = true);
    try {
      await widget.receipts!.record(widget.receipt!);
      if (mounted && _current) setState(() => _saved = true);
    } catch (_) {
      // A failed device-local save is not a completed history entry.
    } finally {
      if (mounted && _current) setState(() => _saving = false);
    }
  }
  var _filter = _OriginalReviewFilter.all;
  int? _reviewIndex;
  bool _showPassage = false;

  int get _correct => widget.answers.entries
      .where((answer) => _questions[answer.key].correct == answer.value).length;
  int get _incorrect => widget.answers.length - _correct;
  int get _blank => _questions.length - widget.answers.length;
  bool get _current => widget.ownerLease?.isCurrent != false;

  List<int> get _filtered => [
    for (var i = 0; i < _questions.length; i++)
      if (switch (_filter) {
        _OriginalReviewFilter.all => true,
        _OriginalReviewFilter.incorrect => widget.answers.containsKey(i) &&
            widget.answers[i] != _questions[i].correct,
        _OriginalReviewFilter.blank => !widget.answers.containsKey(i),
      }) i,
  ];

  @override
  Widget build(BuildContext context) => _PracticeLeaseBoundary(
      lease: widget.ownerLease, active: _reviewIndex != null && !_saving,
      builder: _buildSummary,
      title: widget.extended ? 'Luyện đọc 40 câu' : 'Thử thách hôm nay');

  void _openReview(int index, {_OriginalReviewFilter? filter}) {
    if (!_current) return;
    setState(() {
      if (filter != null) _filter = filter;
      _reviewIndex = index;
      _showPassage = false;
    });
  }

  void _back() {
    setState(() {
      if (_showPassage) {
        _showPassage = false;
      } else {
        _reviewIndex = null;
      }
    });
  }

  void _next(int? displayedIndex, _OriginalReviewFilter displayedFilter) {
    // A second tap can arrive before the next review question is rendered.
    // An old callback may advance only the question and filter it displayed.
    if (!_current ||
        displayedIndex == null ||
        _reviewIndex != displayedIndex ||
        _filter != displayedFilter ||
        _showPassage) {
      return;
    }
    setState(() => _reviewIndex =
        displayedIndex + 1 < _filtered.length ? displayedIndex + 1 : null);
  }

  void _retry() {
    if (!_current || _sessionTransferred) return;
    final onSessionClosed = widget.onSessionClosed;
    Navigator.of(context).pushReplacement<void, void>(
      MaterialPageRoute(
        builder: (_) => ReadingOriginalPracticeScreen(
          returnLabel: widget.returnLabel,
          ownerLease: widget.ownerLease,
          extended: widget.extended,
          onSessionClosed: onSessionClosed,
        ),
      ),
    );
    _sessionTransferred = true;
  }

  Widget _buildSummary(BuildContext context) {
    final displayedIndex = _reviewIndex;
    final displayedFilter = _filter;
    final detail = displayedIndex != null;
    final question = detail ? _filtered[_reviewIndex!] : null;
    return PopScope(
        canPop: !detail,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && detail) _back();
        },
        child: Scaffold(
          appBar: AppBar(
            title: Text(!detail ? 'Tổng kết bài đọc' :
                _showPassage ? 'Bài đọc' :
                _filter == _OriginalReviewFilter.incorrect ? 'Ôn câu sai' : 'Ôn đáp án'),
            leading: AppBackButton(onPressed: detail ? _back : null),
          ),
          bottomNavigationBar: detail && !_showPassage
              ? SafeArea(top: false, child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                  child: PrimaryButton(
                    label: _reviewIndex! + 1 == _filtered.length
                        ? 'Về tổng kết' : 'Câu tiếp theo',
                    onPressed: () => _next(displayedIndex, displayedFilter),
                  ),
                ))
              : null,
          body: ResponsiveContent(
            reading: true,
            child: question == null ? _summary(context) :
                _showPassage ? _passage(context, question) : _reviewPage(context, question),
          ),
        ),
    );
  }

  Widget _summary(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListView(
      key: const PageStorageKey('reading-original-summary'),
      padding: const EdgeInsets.all(12),
      children: [
        Text('Bài luyện StudyDeck • ${_questions.length} câu'),
        const SizedBox(height: 8),
        _OriginalPanel(children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text('Đúng $_correct/${_questions.length} câu',
                  style: Theme.of(context).textTheme.headlineSmall),
              Chip(
                backgroundColor: LearnHub.mint,
                label: Text('${(_correct * 100 / _questions.length).round()}%',
                    style: const TextStyle(color: LearnHub.ink)),
              ),
            ],
          ),
          LinearProgressIndicator(
              key: const ValueKey('reading-original-score-progress'),
              value: _correct / _questions.length,
              color: _originalProgressFill(colors),
              backgroundColor: colors.surfaceContainerHighest),
          Text.rich(TextSpan(children: [
            TextSpan(text: 'Sai $_incorrect', style: TextStyle(color: colors.error)),
            const TextSpan(text: ' • '),
            TextSpan(text: 'Bỏ trống $_blank',
                style: TextStyle(color: colors.onSurfaceVariant)),
          ])),
          Text('Đã trả lời ${widget.answers.length}/${_questions.length}'),
          if (widget.extended) ...[
            const Text('Kết quả luyện tập, không quy đổi điểm IELTS.'),
            if (widget.receipt == null)
              const Text('Lượt này không lưu vào tiến độ.')
            else if (_saved)
              const Text('Đã lưu kết quả luyện tập trên thiết bị này.')
            else ...[
              const Text('Chưa lưu được kết quả luyện tập trên thiết bị.'),
              TextButton(
                onPressed: _saving ? null : _retrySave,
                child: Text(_saving ? 'Đang lưu…' : 'Thử lưu lại'),
              ),
            ],
          ] else
            const Text('Kết quả luyện tập, không quy đổi điểm IELTS. '
                'Lượt này không lưu vào tiến độ.'),
        ]),
        const SizedBox(height: 8),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final filter in _OriginalReviewFilter.values)
              ChoiceChip(
                key: ValueKey('reading-original-review-${filter.name}'),
                label: Text(switch (filter) {
                  _OriginalReviewFilter.all => 'Tất cả (${_questions.length})',
                  _OriginalReviewFilter.incorrect => 'Câu sai ($_incorrect)',
                  _OriginalReviewFilter.blank => 'Bỏ trống ($_blank)',
                }),
                selected: _filter == filter,
                selectedColor: LearnHub.sky,
                showCheckmark: false,
                labelStyle: _filter == filter ? const TextStyle(color: LearnHub.ink) : null,
                onSelected: (_) => setState(() => _filter = filter),
              ),
          ],
        ),
        if (_incorrect > 0)
          PrimaryButton(label: 'Ôn $_incorrect câu sai',
              onPressed: () => _openReview(0, filter: _OriginalReviewFilter.incorrect)),
        const SizedBox(height: 8),
        if (_filtered.isEmpty) const Text('Không có câu nào trong mục này.'),
        for (final (position, i) in _filtered.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _OriginalPanel(children: [
              Material(
                color: Colors.transparent,
                child: ListTile(
                  key: ValueKey('reading-original-review-question-$i'),
                  contentPadding: EdgeInsets.zero,
                  leading: Text('${i + 1}.'),
                  title: Text(_questions[i].text,
                      maxLines: 3, overflow: TextOverflow.ellipsis),
                  subtitle: Text(!widget.answers.containsKey(i) ? 'Bỏ trống' :
                      widget.answers[i] == _questions[i].correct ? 'Đúng' : 'Sai'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _openReview(position),
                ),
              ),
            ]),
          ),
        SecondaryButton(label: 'Luyện lại', onPressed: _retry),
        const SizedBox(height: 8),
        SecondaryButton(label: widget.returnLabel,
            onPressed: () => Navigator.of(context).pop()),
      ],
    );
  }

  Widget _passage(BuildContext context, int index) => ListView(
    padding: const EdgeInsets.all(12),
    children: [
      _OriginalPanel(children: [
        Text(widget.extended ? ReadingOriginalExtended.titles[_questions[index].part] : ReadingOriginalPractice.title,
            style: Theme.of(context).textTheme.titleLarge),
        for (final paragraph in (widget.extended
            ? ReadingOriginalExtended.passages[_questions[index].part]
            : ReadingOriginalPractice.paragraphs))
          SelectableText(paragraph),
      ]),
      SecondaryButton(label: 'Về câu đang ôn', onPressed: _back),
    ],
  );

  Widget _reviewPage(BuildContext context, int index) => ListView(
    key: ValueKey('reading-original-focused-review-$index'),
    padding: const EdgeInsets.all(12),
    children: [
      Text('${_reviewIndex! + 1}/${_filtered.length}'),
      LinearProgressIndicator(
          key: const ValueKey('reading-original-focused-progress'),
          value: (_reviewIndex! + 1) / _filtered.length,
          color: _originalProgressFill(Theme.of(context).colorScheme),
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest),
      const SizedBox(height: 12),
      _review(context, index, _questions[index]),
      const SizedBox(height: 12),
      SecondaryButton(label: 'Xem đoạn bài đọc', icon: Icons.menu_book_outlined,
          onPressed: () => setState(() => _showPassage = true)),
      const Text('Điểm lượt gốc không đổi.'),
    ],
  );

  Widget _review(
      BuildContext context, int index, ReadingOriginalQuestion question) {
    final answer = widget.answers[index];
    final correct = answer == question.correct;
    final status = answer == null ? 'Bỏ trống' : (correct ? 'Đúng' : 'Sai');
    final colors = Theme.of(context).colorScheme;
    Widget optionTile(String label, {bool? right}) => Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: right == null ? colors.surfaceContainer :
            right ? LearnHub.mint : colors.errorContainer,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: right == null ? colors.outline :
            right ? LearnHub.green : colors.error),
      ),
      child: Row(children: [
        if (right != null) ...[
          Icon(right ? Icons.check_circle_outline : Icons.cancel_outlined,
              color: right ? LearnHub.ink : colors.onErrorContainer,
              semanticLabel: right ? 'Đúng' : 'Sai'),
          const SizedBox(width: 8),
        ],
        Expanded(child: Text(label, style: TextStyle(
          color: right == null ? colors.onSurface :
              right ? LearnHub.ink : colors.onErrorContainer,
        ))),
      ]),
    );
    return _OriginalPanel(
      children: [
        Chip(
          label: Text('Câu ${index + 1} · $status',
              style: TextStyle(
                  color: answer == null ? colors.onSurface :
                      correct ? LearnHub.ink : colors.onErrorContainer)),
          backgroundColor: answer == null ? colors.surface :
              correct ? LearnHub.mint : colors.errorContainer,
        ),
        Text(question.text, style: Theme.of(context).textTheme.titleMedium),
        for (var i = 0; i < question.options.length; i++)
          optionTile(question.options[i], right: i == question.correct
              ? true : i == answer ? false : null),
        if (answer != null) Text('Bạn chọn: ${question.options[answer]}'),
        Text('Đáp án: ${question.options[question.correct]}'),
        Text(question.explanation),
      ],
    );
  }
}

/// Exactly one phase owns the route, both before and after account change.
class _PracticeLeaseBoundary extends StatelessWidget {
  const _PracticeLeaseBoundary({required this.lease, required this.active,
      required this.builder, required this.title});

  final UserLease? lease;
  final bool active;
  final WidgetBuilder builder;
  final String title;

  @override
  Widget build(BuildContext context) {
    final captured = lease;
    Widget phase(BuildContext context) {
      final current = captured?.isCurrent != false;
      return StudyTimeRoutePhase(
        active: current && active,
        child: current
            ? builder(context)
            : Scaffold(
                appBar: AppBar(
                  leading: const AppBackButton(),
                  title: Text(title),
                ),
                body: const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Tài khoản đã thay đổi. Hãy mở lại bài.'),
                  ),
                ),
              ),
      );
    }

    if (captured == null) return phase(context);
    return ListenableBuilder(
      listenable: captured.scope,
      builder: (context, _) => phase(context),
    );
  }
}

Color _originalProgressFill(ColorScheme colors) => colors.brightness == Brightness.dark
    ? LearnHub.green : const Color(0xff137142);

class _OriginalPanel extends StatelessWidget {
  const _OriginalPanel({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: LearnHub.surface(context),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            spacing: 10,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          ),
        ),
      );
}
