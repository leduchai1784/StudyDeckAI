import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/routes/study_time_tracking.dart';
import '../../../../core/storage/user_scope.dart';
import '../../../../services/reading_typed_original_receipts.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/foundation_buttons.dart';
import '../../../../shared/widgets/learn_hub.dart';
import '../data/reading_typed_original_practice.dart';

/// Independent authored fifteen-question practice. Existing six/forty
/// original exercises and imported server-scored exams are not modified.
class ReadingTypedOriginalScreen extends StatefulWidget {
  const ReadingTypedOriginalScreen({super.key, required this.ownerLease});

  final UserLease ownerLease;

  @override
  State<ReadingTypedOriginalScreen> createState() => _ReadingTypedOriginalScreenState();
}

class _ReadingTypedOriginalScreenState extends State<ReadingTypedOriginalScreen> {
  final _answers = <String, String>{};
  final _input = TextEditingController();
  final _passageScroll = ScrollController();
  final _questionScroll = ScrollController();
  var _question = 0;
  var _questionsOpen = false;
  double _passageOffset = 0, _questionOffset = 0;
  var _overlayOpen = false;
  var _submitting = false;
  late final _lease = widget.ownerLease;
  late final ReadingTypedOriginalReceipts? _receipts = _lease.owner == null
      ? null : ReadingTypedOriginalReceipts(scope: _lease.scope);

  List<ReadingTypedQuestion> get _items => ReadingTypedOriginalPractice.questions;
  ReadingTypedQuestion get _current => _items[_question];
  bool get _active => mounted && _lease.isCurrent && !_submitting;

  @override
  void initState() {
    super.initState();
    _lease.scope.addListener(_accountChanged);
  }

  @override
  void dispose() {
    _lease.scope.removeListener(_accountChanged);
    _input.dispose();
    _passageScroll.dispose();
    _questionScroll.dispose();
    super.dispose();
  }

  void _accountChanged() {
    if (!mounted || _lease.isCurrent) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _answers.clear();
      _input.clear();
    });
  }

  void _rememberOffset() {
    final controller = _questionsOpen ? _questionScroll : _passageScroll;
    if (!controller.hasClients) return;
    if (_questionsOpen) {
      _questionOffset = controller.offset;
    } else {
      _passageOffset = controller.offset;
    }
  }

  void _restoreOffset(bool questions) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _questionsOpen != questions || !_lease.isCurrent) return;
      final controller = questions ? _questionScroll : _passageScroll;
      if (!controller.hasClients) return;
      final offset = questions ? _questionOffset : _passageOffset;
      controller.jumpTo(offset.clamp(0.0, controller.position.maxScrollExtent).toDouble());
    });
  }

  void _tab(bool questions) {
    if (!_active || _questionsOpen == questions) return;
    _rememberOffset();
    FocusManager.instance.primaryFocus?.unfocus();
    if (questions && _current.kind == ReadingTypedKind.gapFill) {
      _input.text = _answers[_current.id] ?? '';
    }
    setState(() => _questionsOpen = questions);
    _restoreOffset(questions);
  }

  void _select(int next) {
    if (!_active || next < 0 || next >= _items.length) return;
    _rememberOffset();
    FocusManager.instance.primaryFocus?.unfocus();
    final nextQuestion = _items[next];
    setState(() {
      if (_question != next) _questionOffset = 0;
      _question = next;
      _questionsOpen = true;
      _input.text = nextQuestion.kind == ReadingTypedKind.gapFill
          ? _answers[nextQuestion.id] ?? '' : '';
    });
    _restoreOffset(true);
  }

  void _answer(ReadingTypedQuestion question, String value) {
    if (!_active || _current.id != question.id) return;
    final raw = value.trim();
    setState(() {
      if (question.supports(raw)) {
        _answers[question.id] = raw;
      } else {
        _answers.remove(question.id);
      }
    });
  }

  Widget _overlay(WidgetBuilder builder) => _TypedLeaseBoundary(
    lease: _lease, expired: (context) => SafeArea(
      child: Padding(padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Tài khoản đã thay đổi. Hãy mở lại bài.'),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Đóng')),
        ]),
      ),
    ), builder: builder,
  );

  Future<void> _headingBank(ReadingTypedQuestion question) async {
    if (!_active || _overlayOpen || question.id != _current.id) return;
    _overlayOpen = true;
    try {
      final selected = await showModalBottomSheet<String>(
        context: context, isScrollControlled: true,
        builder: (context) => _overlay((context) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .82),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(padding: const EdgeInsets.all(14), child: Row(children: [
                Expanded(child: Text('Tiêu đề đoạn ${question.paragraph}',
                  style: Theme.of(context).textTheme.titleLarge)),
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close),
                  tooltip: 'Đóng'),
              ])),
              Flexible(child: ListView(
                shrinkWrap: true,
                children: [
                  for (final option in question.options)
                    ListTile(
                      key: ValueKey('reading-typed-heading-${option.id}'),
                      title: Text(option.label),
                      trailing: _answers[question.id] == option.id
                          ? const Icon(Icons.check_rounded) : null,
                      onTap: () {
                        if (_active && ModalRoute.of(context)?.isCurrent == true) {
                          Navigator.pop(context, option.id);
                        }
                      },
                    ),
                  if (_answers.containsKey(question.id))
                    TextButton(onPressed: () => Navigator.pop(context, ''),
                      child: const Text('Bỏ lựa chọn')),
                ],
              )),
            ]),
          ),
        )),
      );
      if (selected != null && _active && _current.id == question.id) {
        _answer(question, selected);
      }
    } finally {
      _overlayOpen = false;
    }
  }

  Future<void> _jump() async {
    if (!_active || _overlayOpen) return;
    _overlayOpen = true;
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      final selected = await showModalBottomSheet<int>(
        context: context, isScrollControlled: true,
        builder: (context) => _overlay((context) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Expanded(child: Text('Chọn câu', style: Theme.of(context).textTheme.titleLarge)),
                IconButton(onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close), tooltip: 'Đóng'),
              ]),
              Text('Đã trả lời ${_answers.length}/${_items.length}'),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (var i = 0; i < _items.length; i++)
                  ChoiceChip(
                    key: ValueKey('reading-typed-jump-$i'),
                    label: Text('${i + 1}'),
                    selected: _answers.containsKey(_items[i].id),
                    selectedColor: LearnHub.sky,
                    labelStyle: _answers.containsKey(_items[i].id)
                        ? const TextStyle(color: LearnHub.ink) : null,
                    checkmarkColor: LearnHub.ink,
                    onSelected: (_) {
                      if (_active && ModalRoute.of(context)?.isCurrent == true) {
                        Navigator.pop(context, i);
                      }
                    },
                  ),
              ]),
            ]),
          ),
        )),
      );
      if (selected != null && _active) _select(selected);
    } finally {
      _overlayOpen = false;
    }
  }

  Future<void> _submit() async {
    if (!_active || _overlayOpen) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _submitting = true);
    var replaced = false;
    try {
      final missing = _items.length - _answers.length;
      if (missing > 0) {
        var consumed = false;
        final confirm = await showDialog<bool>(
          context: context,
          builder: (context) => _TypedLeaseBoundary(
            lease: _lease,
            expired: (context) => AlertDialog(
              title: const Text('Tài khoản đã thay đổi.'),
              actions: [TextButton(onPressed: () => Navigator.pop(context, false),
                child: const Text('Đóng'))],
            ),
            builder: (context) {
              void finish(bool yes) {
                if (consumed || ModalRoute.of(context)?.isCurrent != true) return;
                consumed = true;
                Navigator.pop(context, yes);
              }
              return AlertDialog(
                title: const Text('Nộp bài đọc?'),
                content: Text('Còn $missing câu bỏ trống.'),
                actions: [
                  TextButton(onPressed: () => finish(false), child: const Text('Làm tiếp')),
                  FilledButton(onPressed: () => finish(true), child: const Text('Nộp bài')),
                ],
              );
            },
          ),
        );
        if (confirm != true) return;
      }
      if (!mounted || !_lease.isCurrent) return;
      final receipt = ReadingTypedOriginalReceipt.fromAnswers(
        attemptId: ReadingTypedOriginalReceipt.newAttemptId(),
        receivedAt: DateTime.now(), answers: Map.of(_answers));
      final repository = _receipts;
      var saved = false;
      if (repository != null) {
        try {
          await repository.record(receipt);
          saved = true;
        } catch (_) {
          // Exact first answer map remains frozen. Retry from result.
        }
      }
      if (!mounted || !_lease.isCurrent) return;
      Navigator.of(context).pushReplacement<void, void>(MaterialPageRoute(
        builder: (_) => _TypedReadingSummary(receipt: receipt, ownerLease: _lease,
          repository: repository, saved: saved),
      ));
      replaced = true;
    } finally {
      if (mounted && !replaced) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => _TypedLeaseBoundary(
    lease: _lease, builder: _buildPractice,
  );

  Widget _buildPractice(BuildContext context) {
    final count = _items.length;
    return StudyTimeRoutePhase(
      active: true,
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        appBar: AppBar(
          leading: const AppBackButton(),
          title: const Text('Luyện đọc 15 câu'),
          actions: [
            TextButton(onPressed: _submitting ? null : _submit,
              child: const Text('Nộp bài')),
          ],
        ),
        body: ResponsiveContent(
          reading: true,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: Row(children: [
                Expanded(child: _tabChip('Bài đọc', false)),
                const SizedBox(width: 8),
                Expanded(child: _tabChip('Câu hỏi', true)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Column(children: [
                Row(children: [
                  Expanded(child: Text(_questionsOpen
                      ? 'Câu ${_question + 1}/$count · Đã trả lời ${_answers.length}/$count'
                      : 'Đã trả lời ${_answers.length}/$count')),
                  IconButton(key: const ValueKey('reading-typed-jump'),
                    tooltip: 'Chọn câu', onPressed: _submitting ? null : _jump,
                    icon: const Icon(Icons.grid_view_rounded)),
                ]),
                LinearProgressIndicator(
                  key: const ValueKey('reading-typed-progress'),
                  value: _answers.length / count,
                  color: Theme.of(context).brightness == Brightness.dark
                      ? LearnHub.green : const Color(0xff137142),
                  backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                  semanticsLabel: 'Đã trả lời ${_answers.length} trên $count câu',
                ),
              ]),
            ),
            Expanded(child: _questionsOpen ? _questionBody(context) : _passageBody(context)),
            // Footer is inside the resized body, so it stays above a real
            // keyboard and the scrollable question remains independently usable.
            SafeArea(top: false, child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: _questionsOpen ? Row(children: [
                Expanded(child: OutlinedButton(
                  onPressed: !_active || _question == 0 ? null : () => _select(_question - 1),
                  child: const Text('Câu trước', textAlign: TextAlign.center))),
                const SizedBox(width: 8),
                Expanded(child: FilledButton(
                  onPressed: !_active ? null : _question + 1 == count ? _submit : () => _select(_question + 1),
                  child: Text(_question + 1 == count ? 'Nộp bài' : 'Câu tiếp theo',
                    textAlign: TextAlign.center))),
              ]) : PrimaryButton(label: 'Sang câu hỏi', onPressed: () => _tab(true)),
            )),
          ]),
        ),
      ),
    );
  }

  Widget _tabChip(String text, bool questions) => ChoiceChip(
    key: ValueKey(questions ? 'reading-typed-tab-questions' : 'reading-typed-tab-passage'),
    label: SizedBox(width: double.infinity, child: Text(text, textAlign: TextAlign.center)),
    selected: _questionsOpen == questions,
    selectedColor: LearnHub.sky,
    checkmarkColor: LearnHub.ink,
    labelStyle: _questionsOpen == questions ? const TextStyle(color: LearnHub.ink) : null,
    onSelected: _submitting ? null : (_) => _tab(questions),
  );

  Widget _passageBody(BuildContext context) => ListView(
    key: const ValueKey('reading-typed-passage-scroll'),
    controller: _passageScroll, padding: const EdgeInsets.all(16),
    children: [
      _TypedPanel(children: [
        Text(ReadingTypedOriginalPractice.title,
          style: Theme.of(context).textTheme.headlineSmall),
        const Text('Bài luyện StudyDeck · Không phải đề IELTS'),
        for (final paragraph in ReadingTypedOriginalPractice.paragraphs.entries) ...[
          Text('Đoạn ${paragraph.key}', style: Theme.of(context).textTheme.titleMedium),
          Text(paragraph.value),
        ],
      ]),
    ],
  );

  Widget _questionBody(BuildContext context) {
    final item = _current;
    final selected = _answers[item.id];
    return ListView(
      key: ValueKey('reading-typed-question-${item.id}'),
      controller: _questionScroll, padding: const EdgeInsets.all(16),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        _TypedPanel(children: [
          Text(switch (item.kind) {
            ReadingTypedKind.heading => 'Ghép tiêu đề · 5 đoạn, 7 tiêu đề',
            ReadingTypedKind.gapFill => 'Điền từ · Không quá 2 từ trong bài đọc',
            ReadingTypedKind.multipleChoice => 'Trắc nghiệm · Chọn một đáp án',
          }, style: Theme.of(context).textTheme.labelLarge),
          Text(item.prompt, style: Theme.of(context).textTheme.titleMedium),
          if (item.kind == ReadingTypedKind.heading)
            SizedBox(width: double.infinity, child: OutlinedButton.icon(
              key: const ValueKey('reading-typed-heading-bank'),
              icon: const Icon(Icons.expand_more),
              onPressed: !_active ? null : () => _headingBank(item),
              label: Text(selected == null ? 'Chọn tiêu đề' : item.displayAnswer(selected)),
            )),
          if (item.kind == ReadingTypedKind.gapFill)
            TextField(
              key: ValueKey('reading-typed-gap-${item.id}'),
              controller: _input,
              enabled: _active,
              maxLength: 80, maxLines: 1,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(labelText: 'Nhập đáp án',
                border: OutlineInputBorder()),
              inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'[\x00-\x1f\x7f]'))],
              onChanged: (value) => _answer(item, value),
            ),
          if (item.kind == ReadingTypedKind.multipleChoice)
            for (final option in item.options)
              SizedBox(width: double.infinity, child: ChoiceChip(
                key: ValueKey('reading-typed-choice-${item.id}-${option.id}'),
                label: SizedBox(width: double.infinity, child: Text(option.label)),
                selected: selected == option.id,
                selectedColor: LearnHub.sky,
                labelStyle: selected == option.id ? const TextStyle(color: LearnHub.ink) : null,
                checkmarkColor: LearnHub.ink,
                onSelected: !_active ? null : (chosen) => _answer(item, chosen ? option.id : ''),
              )),
        ]),
      ],
    );
  }
}

enum _ReviewFilter { all, wrong, blank }

class _TypedReadingSummary extends StatefulWidget {
  const _TypedReadingSummary({required this.receipt, required this.ownerLease,
      required this.repository, required this.saved});
  final ReadingTypedOriginalReceipt receipt;
  final UserLease ownerLease;
  final ReadingTypedOriginalReceipts? repository;
  final bool saved;

  @override
  State<_TypedReadingSummary> createState() => _TypedReadingSummaryState();
}

class _TypedReadingSummaryState extends State<_TypedReadingSummary> {
  late bool _saved = widget.saved;
  bool _saving = false;
  _ReviewFilter _filter = _ReviewFilter.all;

  Future<void> _saveAgain() async {
    final repository = widget.repository;
    if (_saving || _saved || repository == null || !widget.ownerLease.isCurrent) return;
    setState(() => _saving = true);
    try {
      await repository.record(widget.receipt);
      if (mounted && widget.ownerLease.isCurrent) setState(() => _saved = true);
    } catch (_) {
      // The original attempt remains frozen for another retry.
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  List<ReadingTypedQuestion> get _review => ReadingTypedOriginalPractice.questions.where((item) {
    final answer = widget.receipt.answers[item.id];
    return switch (_filter) {
      _ReviewFilter.all => true,
      _ReviewFilter.wrong => answer != null && !item.isCorrect(answer),
      _ReviewFilter.blank => answer == null,
    };
  }).toList();

  @override
  Widget build(BuildContext context) => _TypedLeaseBoundary(
    lease: widget.ownerLease,
    builder: (context) => StudyTimeRoutePhase(active: false, child: _summary(context)),
  );

  Widget _summary(BuildContext context) {
    final receipt = widget.receipt;
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(leading: const AppBackButton(), title: const Text('Kết quả bài đọc')),
      body: ResponsiveContent(
        reading: true,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          _TypedPanel(children: [
            Text('Điểm tự luyện ${receipt.correct}/${receipt.total}',
              style: Theme.of(context).textTheme.headlineSmall),
            const Text('StudyDeck · Không phải điểm IELTS'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              Chip(key: const ValueKey('reading-typed-correct'),
                backgroundColor: LearnHub.mint, label: Text('Đúng ${receipt.correct}',
                  style: const TextStyle(color: LearnHub.ink))),
              Chip(key: const ValueKey('reading-typed-wrong'),
                backgroundColor: colors.errorContainer,
                label: Text('Sai ${receipt.wrong}', style: TextStyle(color: colors.onErrorContainer))),
              Chip(key: const ValueKey('reading-typed-blank'), label: Text('Bỏ trống ${receipt.blank}')),
            ]),
            Text('Đã trả lời ${receipt.answered}/${receipt.total}'),
            if (widget.repository != null)
              Text(_saved ? 'Đã lưu lượt tự luyện trên thiết bị.' :
                _saving ? 'Đang lưu lượt tự luyện...' : 'Chưa lưu được lượt tự luyện.'),
            if (widget.repository != null && !_saved)
              TextButton(onPressed: _saving ? null : _saveAgain, child: const Text('Thử lưu lại')),
            if (widget.repository == null)
              const Text('Lượt khách · Không lưu vào tài khoản.'),
          ]),
          const SizedBox(height: 12),
          Text('Xem lại bài làm', style: Theme.of(context).textTheme.titleLarge),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final entry in const [
              (_ReviewFilter.all, 'Tất cả'),
              (_ReviewFilter.wrong, 'Câu sai'),
              (_ReviewFilter.blank, 'Bỏ trống'),
            ])
              ChoiceChip(
                key: ValueKey('reading-typed-review-${entry.$1.name}'),
                label: Text(entry.$2), selected: _filter == entry.$1,
                selectedColor: LearnHub.sky, checkmarkColor: LearnHub.ink,
                labelStyle: _filter == entry.$1 ? const TextStyle(color: LearnHub.ink) : null,
                onSelected: (_) => setState(() => _filter = entry.$1),
              ),
          ]),
          if (_review.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('Không có câu trong mục này.')),
          for (final item in _review)
            ListTile(
              key: ValueKey('reading-typed-review-${item.id}'),
              contentPadding: EdgeInsets.zero,
              title: Text(item.prompt),
              subtitle: Text(widget.receipt.answers[item.id] == null ? 'Bỏ trống' :
                item.isCorrect(widget.receipt.answers[item.id]!) ? 'Đúng' : 'Sai',
                style: TextStyle(color: widget.receipt.answers[item.id] == null
                    ? colors.onSurfaceVariant
                    : item.isCorrect(widget.receipt.answers[item.id]!)
                        ? colors.brightness == Brightness.dark
                            ? LearnHub.green : const Color(0xff137142)
                        : colors.error)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                if (!widget.ownerLease.isCurrent) return;
                Navigator.of(context).push<void>(MaterialPageRoute(
                  settings: activeStudyRouteSettings,
                  builder: (_) => _TypedReadingReviewItem(
                    item: item, answer: receipt.answers[item.id], ownerLease: widget.ownerLease),
                ));
              },
            ),
          const SizedBox(height: 12),
          PrimaryButton(label: 'Làm lại bài', onPressed: _saving ? null : () {
            if (!widget.ownerLease.isCurrent) return;
            Navigator.of(context).pushReplacement<void, void>(MaterialPageRoute(
              settings: activeStudyRouteSettings,
              builder: (_) => ReadingTypedOriginalScreen(ownerLease: widget.ownerLease),
            ));
          }),
        ]),
      ),
    );
  }
}

class _TypedReadingReviewItem extends StatelessWidget {
  const _TypedReadingReviewItem({required this.item, required this.answer, required this.ownerLease});
  final ReadingTypedQuestion item;
  final String? answer;
  final UserLease ownerLease;

  @override
  Widget build(BuildContext context) => _TypedLeaseBoundary(
    lease: ownerLease,
    builder: (context) {
      final colors = Theme.of(context).colorScheme;
      final answered = answer;
      final correct = answered != null && item.isCorrect(answered);
      return StudyTimeRoutePhase(active: true, child: Scaffold(
        appBar: AppBar(leading: const AppBackButton(), title: const Text('Xem lại câu')),
        body: ResponsiveContent(reading: true, child: ListView(
          padding: const EdgeInsets.all(16), children: [
            _TypedPanel(children: [
              Chip(
                backgroundColor: answered == null ? colors.surface :
                  correct ? LearnHub.mint : colors.errorContainer,
                label: Text(answered == null ? 'Bỏ trống' : correct ? 'Đúng' : 'Sai',
                  style: TextStyle(color: answered == null ? colors.onSurface :
                    correct ? LearnHub.ink : colors.onErrorContainer)),
              ),
              Text(item.prompt, style: Theme.of(context).textTheme.titleMedium),
              Text('Bạn trả lời: ${answered == null ? '—' : item.displayAnswer(answered)}'),
              Text('Đáp án: ${item.displayAnswer(item.answer)}'),
              Text(item.explanation),
              Text('Dẫn chứng · Đoạn ${item.paragraph}',
                style: Theme.of(context).textTheme.titleMedium),
              Text(item.evidence),
              const Divider(),
              Text(ReadingTypedOriginalPractice.paragraphs[item.paragraph]!),
            ]),
          ],
        )),
      ));
    },
  );
}

class _TypedLeaseBoundary extends StatelessWidget {
  const _TypedLeaseBoundary({required this.lease, required this.builder, this.expired});
  final UserLease lease;
  final WidgetBuilder builder;
  final WidgetBuilder? expired;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: lease.scope,
    builder: (context, _) => lease.isCurrent ? builder(context) :
        StudyTimeRoutePhase(active: false, child: expired?.call(context) ??
          Scaffold(
            appBar: AppBar(leading: const AppBackButton(), title: const Text('Luyện đọc StudyDeck')),
            body: const Center(child: Padding(padding: EdgeInsets.all(16),
              child: Text('Tài khoản đã thay đổi. Hãy mở lại bài.'))),
          )),
  );
}

class _TypedPanel extends StatelessWidget {
  const _TypedPanel({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: LearnHub.surface(context),
    child: Padding(padding: const EdgeInsets.all(14),
      child: Column(spacing: 10, crossAxisAlignment: CrossAxisAlignment.start, children: children)),
  );
}
