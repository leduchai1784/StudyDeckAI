import 'dart:async';

import '../../../../app/routes/study_time_tracking.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../core/storage/user_scope.dart';
import '../../../../services/assessment_service.dart';
import '../../../../services/reading_cam15_three_receipts.dart';
import '../../../../services/reading_cam15_three_service.dart';
import '../../../../services/reading_full_score_repository.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/foundation_buttons.dart';
import '../../../../shared/widgets/learn_hub.dart';
import '../models/reading_full_exam.dart';
import '../models/reading_cam15_three_pin.dart';

class ReadingFullExamScreen extends StatefulWidget {
  const ReadingFullExamScreen({
    super.key,
    required this.exam,
    this.service,
    this.cam15ThreeService,
    required this.lease,
  });

  final ReadingFullExam exam;
  final AssessmentService? service;
  final ReadingCam15ThreeService? cam15ThreeService;
  final UserLease lease;

  @override
  State<ReadingFullExamScreen> createState() => _ReadingFullExamScreenState();
}

typedef _ReadingAcknowledgement = ({
  int score,
  Future<void> Function()? save,
  Future<bool>? initialSave,
});

class _ReadingFullExamScreenState extends State<ReadingFullExamScreen> {
  late final _submissionKey = AssessmentService.submissionKey();
  late final ReadingFullScoreRepository _scores;
  final _choices = <String, Set<String>>{};
  final _text = <String, String>{};
  Map<String, String>? _frozen;
  _ReadingAcknowledgement? _acknowledged;
  String? _attempt, _error;
  var _part = 0;
  var _questionsOpen = false;
  var _busy = false;
  bool _discardOpen = false;
  final _viewOffsets = <String, double>{};
  var _scroll = ScrollController(keepScrollOffset: false);
  String get _viewIdentity => '$_part-$_questionsOpen';

  @override
  void initState() {
    super.initState();
    _scores = ReadingFullScoreRepository(scope: widget.lease.scope);
    widget.lease.scope.addListener(_ownerChanged);
    _begin();
  }

  @override
  void dispose() {
    widget.lease.scope.removeListener(_ownerChanged);
    _scroll.dispose();
    super.dispose();
  }

  void _ownerChanged() => setState(() {});

  Future<void> _begin() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      widget.lease.validate(writing: true);
      final attempt = await (widget.exam.id == ReadingCam15ThreePin.testId
              ? widget.cam15ThreeService!.begin(_submissionKey)
              : widget.service!.beginFullReading(widget.exam.id, _submissionKey))
          .timeout(const Duration(seconds: 15));
      widget.lease.validate(writing: true);
      if (mounted) setState(() => _attempt = attempt);
    } catch (_) {
      if (mounted) {
        setState(() => _error =
            'Chưa mở được lượt làm đề. Đề có thể đã thay đổi hoặc bị tắt chấm.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Map<String, String> _answers() {
    final answers = <String, String>{};
    for (final question in widget.exam.questions) {
      if (question.options.isEmpty) {
        final value = _text[question.id]?.trim();
        if (value != null && value.isNotEmpty) answers[question.id] = value;
      } else {
        final selected = _choices[question.id] ?? const <String>{};
        if (selected.length != question.choose) continue;
        answers[question.id] = question.options
            .where((option) => selected.contains(option.value))
            .map((option) => option.value)
            .join(', ');
      }
    }
    return answers;
  }

  Future<_ReadingAcknowledgement> _submitAndRetain(
      String attempt, Map<String, String> answers) async {
    // This continuation belongs to the original submission, not the screen's
    // bounded UI wait. A valid server acknowledgement may arrive after
    // timeout or Back, and still be retained for the original owner.
    final exam = widget.exam;
    final lease = widget.lease;
    final isCandidate = exam.id == ReadingCam15ThreePin.testId;
    final candidateStore = isCandidate ? Cam15ThreeReceipts(scope: lease.scope) : null;
    final service = widget.service;
    final exact = widget.cam15ThreeService;
    final outcome = await (isCandidate
        ? exact!.submit(attempt, answers)
        : service!.submitFullReading(attempt, answers));
    lease.validate(writing: true);
    if (outcome['result_id'] != attempt ||
        outcome['total_questions'] != ReadingFullExam.length ||
        (outcome['score'] as int) > answers.length) {
      throw const FormatException('Reading total changed');
    }
    final receipt = exam.id == ReadingFullPracticeScore.testId
        ? ReadingFullPracticeScore.fromOutcome(
            examId: exam.id,
            attemptId: attempt,
            answeredCount: answers.length,
            outcome: outcome,
            receivedAt: DateTime.now())
        : null;
    // Validate the exact candidate result before reusing any acknowledgement.
    final candidate = isCandidate
        ? Cam15ThreeReceipt.fromSubmit(attempt, answers.length, outcome, DateTime.now())
        : null;
    // An explicit same-attempt retry can overlap the initial RPC. The
    // server contract is idempotent; retain only the first valid receipt.
    final prior = _acknowledged;
    if (prior != null) {
      if (prior.score != outcome['score']) {
        throw const FormatException('Conflicting Reading acknowledgement');
      }
      return prior;
    }
    final scores = _scores;
    final Future<void> Function()? save = candidate != null
        ? () => candidateStore!.record(candidate)
        : receipt != null ? () => scores.record(receipt) : null;
    final initialSave = save == null ? null : _recordReceipt(save);
    final acknowledgement = (
      score: outcome['score'] as int,
      save: save,
      initialSave: initialSave,
    );
    _acknowledged = acknowledgement;
    return acknowledgement;
  }

  Future<void> _submit() async {
    final attempt = _attempt;
    if (attempt == null || _busy) return;
    final answers = _frozen ?? Map<String, String>.unmodifiable(_answers());
    setState(() => _busy = true);
    var completed = false;
    try {
      final blank = ReadingFullExam.length - answers.length;
      if (_frozen == null && blank > 0) {
        var responded = false;
        final proceed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) {
            final route = ModalRoute.of(dialogContext);
            void respond(bool confirmed) {
              // A queued action must never pop the editor beneath this dialog.
              if (responded || !mounted || !dialogContext.mounted ||
                  route?.isCurrent != true) {
                return;
              }
              responded = true;
              Navigator.of(dialogContext).pop(confirmed);
            }

            return AlertDialog(
              title: const Text('Nộp đề Reading?'),
              content: Text('Còn $blank câu bỏ trống hoặc chưa chọn đủ.'),
              actions: [
                TextButton(
                  onPressed: () => respond(false),
                  child: const Text('Làm tiếp'),
                ),
                TextButton(
                  onPressed: () => respond(true),
                  child: const Text('Nộp đề'),
                ),
              ],
            );
          },
        );
        if (proceed != true) return;
      }
      if (!mounted) return;
      widget.lease.validate(writing: true);
      setState(() {
        _frozen = answers;
        _error = null;
      });
      final exam = widget.exam;
      final lease = widget.lease;
      final isCandidate = exam.id == ReadingCam15ThreePin.testId;
      final service = widget.service;
      final exact = widget.cam15ThreeService;
      // Only the UI wait times out; the original validated receipt
      // continuation remains alive. Retry reuses an already acknowledged result.
      final acknowledgement = _acknowledged ??
          await _submitAndRetain(attempt, answers)
              .timeout(const Duration(seconds: 20));
      lease.validate(writing: true);
      if (!mounted) return;
      Navigator.of(context).pushReplacement<void, void>(
        MaterialPageRoute(
          settings: activeStudyRouteSettings,
          builder: (_) => _ReadingFullResult(
            exam: exam,
            lease: lease,
            loadReview: isCandidate ? exact!.review : service!.getFullReadingReview,
            attempt: attempt,
            answers: answers,
            score: acknowledgement.score,
            save: acknowledgement.save,
            initialSave: acknowledgement.initialSave,
          ),
        ),
      );
      completed = true;
    } catch (_) {
      if (mounted) {
        setState(() => _error =
            'Chưa xác nhận được điểm. Thử gửi lại cùng lựa chọn để không tạo lượt mới.');
      }
    } finally {
      if (mounted && !completed) setState(() => _busy = false);
    }
  }

  // Include partially selected multi-answer questions: the completed-count
  // may still be zero even though the learner has entered work.
  bool get _hasUnsubmittedWork => widget.lease.isCurrent &&
      widget.lease.owner != null &&
      _frozen == null &&
      (_text.values.any((value) => value.trim().isNotEmpty) ||
          _choices.values.any((choices) => choices.isNotEmpty));

  Future<void> _confirmDiscard() async {
    if (!mounted || !_hasUnsubmittedWork || _discardOpen) return;
    final editorRoute = ModalRoute.of(context);
    if (editorRoute?.isCurrent != true) return;
    _discardOpen = true;
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      var responded = false;
      final leave = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          final dialogRoute = ModalRoute.of(dialogContext);
          void respond(bool value) {
            if (responded || !dialogContext.mounted ||
                dialogRoute?.isCurrent != true) {
              return;
            }
            responded = true;
            Navigator.of(dialogContext).pop(value);
          }
          return AlertDialog(
            title: const Text('Rời đề Reading?'),
            content: const Text(
                'Đáp án chưa nộp không được lưu. Rời đề sẽ bỏ phần bạn đã làm.'),
            actions: [
              TextButton(onPressed: () => respond(false),
                  child: const Text('Làm tiếp')),
              TextButton(onPressed: () => respond(true),
                  child: const Text('Rời đề')),
            ],
          );
        },
      );
      responded = true;
      // Only this exact still-visible editor may leave. This never submits,
      // writes a score, or transfers the draft to another owner.
      if (leave == true && mounted && editorRoute?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    } finally {
      _discardOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.lease.isCurrent && widget.lease.owner != null;
    final displayedPart = _part;
    final part = widget.exam.parts[displayedPart];
    final hasNextPart = displayedPart + 1 < widget.exam.parts.length;
    final nextPartPrimary = _frozen == null && _questionsOpen && hasNextPart;
    final answers = _answers();
    final partAnswered =
        part.questions.where((question) => answers.containsKey(question.id)).length;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return PopScope<void>(
      canPop: !_hasUnsubmittedWork,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_confirmDiscard());
      },
      child: Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(widget.exam.title),
      ),
      bottomNavigationBar: !current || _attempt == null || keyboardOpen
          ? null
          : SafeArea(
              top: false,
              child: Align(
                alignment: Alignment.bottomCenter,
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 700),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_error != null) Text(_error!, textAlign: TextAlign.center),
                        Row(
                          children: [
                            Expanded(
                              child: PrimaryButton(
                                label: _frozen != null
                                    ? 'Thử gửi lại'
                                    : !_questionsOpen
                                        ? 'Sang câu hỏi'
                                        : nextPartPrimary
                                            ? 'Phần tiếp theo'
                                            : 'Nộp đề',
                                loading: _busy,
                                onPressed: _busy
                                    ? null
                                    : _frozen != null
                                        ? _submit
                                        : !_questionsOpen
                                            ? () => _selectTab(true)
                                            : nextPartPrimary
                                                ? () {
                                                    if (_editable &&
                                                        _part == displayedPart &&
                                                        _questionsOpen) {
                                                      _switchView(
                                                        part: displayedPart + 1,
                                                        questions: false,
                                                      );
                                                    }
                                                  }
                                                : _submit,
                              ),
                            ),
                            if (nextPartPrimary) ...[
                              const SizedBox(width: 8),
                              TextButton(
                                onPressed: _busy ? null : _submit,
                                child: const Text('Nộp đề'),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
      body: ResponsiveContent(
        reading: true,
        child: !current
            ? const Center(child: Text('Phiên học đã thay đổi. Hãy quay lại.'))
            : _attempt == null
                ? _startState()
                : LayoutBuilder(
                    builder: (context, constraints) => Column(
                      children: [
                        // The header stays above the reading/question scroll.
                        // With a keyboard or enlarged text it can scroll
                        // independently without replacing the focused field.
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: constraints.maxHeight * .52,
                          ),
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _answerProgress(
                                  key: const ValueKey('reading-full-progress-total'),
                                  text: 'Đã trả lời ${answers.length}/${ReadingFullExam.length} câu',
                                  semanticLabel: 'Tiến độ toàn đề Reading',
                                  answered: answers.length,
                                  total: ReadingFullExam.length,
                                  percent: true,
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    for (var i = 0; i < widget.exam.parts.length; i++) ...[
                                      if (i > 0) const SizedBox(width: 4),
                                      Expanded(child: _partTab(widget.exam.parts[i], i, answers)),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Expanded(child: _tab('Bài đọc', !_questionsOpen,
                                        () => _selectTab(false), color: LearnHub.mint)),
                                    const SizedBox(width: 4),
                                    Expanded(child: _tab('Câu hỏi', _questionsOpen,
                                        () => _selectTab(true), color: LearnHub.mint)),
                                  ],
                                ),
                                _answerProgress(
                                  key: const ValueKey('reading-full-progress-part'),
                                  text: 'Phần ${_part + 1}: $partAnswered/${part.questions.length} câu',
                                  semanticLabel: 'Tiến độ phần ${_part + 1}',
                                  answered: partAnswered,
                                  total: part.questions.length,
                                ),
                              ],
                            ),
                          ),
                        ),
                        Expanded(
                          child: FocusTraversalGroup(
                            child: ListView(
                              key: ValueKey('reading-full-$_viewIdentity'),
                              controller: _scroll,
                              primary: false,
                              padding: const EdgeInsets.all(12),
                              children: _questionsOpen
                                  ? [
                                      for (final (index, question) in part.questions.indexed)
                                        _question(
                                          question,
                                          showInstructions: index == 0 ||
                                              part.questions[index - 1].instructions != question.instructions,
                                        ),
                                    ]
                                  : [
                                      _ReadingPanel(children: [
                                        Text(part.title, style: Theme.of(context).textTheme.titleLarge),
                                        SelectableText(part.body),
                                      ]),
                                    ],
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

  Widget _answerProgress({
    required Key key,
    required String text,
    required String semanticLabel,
    required int answered,
    required int total,
    bool percent = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Expanded(child: Text(text, style: Theme.of(context).textTheme.labelMedium)),
          if (percent) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(color: LearnHub.mint, borderRadius: BorderRadius.circular(8)),
              child: Text('${(answered * 100 / total).round()}%',
                  style: const TextStyle(color: LearnHub.ink, fontWeight: FontWeight.bold)),
            ),
          ],
        ]),
        const SizedBox(height: 4),
        LinearProgressIndicator(
          key: key,
          value: total > 0 ? answered / total : 0,
          minHeight: 6,
          color: colors.primary,
          backgroundColor: colors.brightness == Brightness.dark
              ? colors.surfaceContainerHighest : colors.outlineVariant,
          borderRadius: BorderRadius.circular(8),
          // Keep Flutter's native numeric semantics value; the exact count
          // is supplied as the accessible label, not an invalid range value.
          semanticsLabel: '$semanticLabel: $answered/$total câu',
        ),
      ],
    );
  }

  Widget _startState() => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (_busy) const LinearProgressIndicator(),
          if (_error != null) ...[
            Text(_error!),
            const SizedBox(height: 8),
            SecondaryButton(label: 'Thử lại', onPressed: _begin),
          ],
        ],
      );

  void _switchView({required int part, required bool questions}) {
    if (_part == part && _questionsOpen == questions) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final previous = _scroll;
    if (previous.hasClients) _viewOffsets[_viewIdentity] = previous.offset;
    setState(() {
      _part = part;
      _questionsOpen = questions;
      _scroll = ScrollController(
        initialScrollOffset: _viewOffsets[_viewIdentity] ?? 0,
        keepScrollOffset: false,
      );
    });
    // The previous list detaches on the next frame; never dispose a
    // controller still used by the active Scrollable.
    WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
  }

  void _selectTab(bool questions) =>
      _switchView(part: _part, questions: questions);

  void _selectPart(int index) =>
      _switchView(part: index, questions: _questionsOpen);

  Widget _tab(String label, bool selected, VoidCallback onTap,
      {Color color = LearnHub.sky}) => ChoiceChip(
        label: SizedBox(width: double.infinity,
            child: Text(label, textAlign: TextAlign.center)),
        selected: selected,
        showCheckmark: false,
        selectedColor: color,
        labelStyle: selected ? const TextStyle(color: LearnHub.ink) : null,
        onSelected: (_) => onTap(),
      );

  Widget _partTab(ReadingFullPart part, int index, Map<String, String> answers) {
    final selected = _part == index;
    final count = part.questions.where((q) => answers.containsKey(q.id)).length;
    return ChoiceChip(
      key: ValueKey('reading-full-part-${index + 1}'),
      selected: selected,
      selectedColor: LearnHub.sky,
      showCheckmark: false,
      labelStyle: selected ? const TextStyle(color: LearnHub.ink) : null,
      labelPadding: EdgeInsets.zero,
      label: SizedBox(
        width: double.infinity,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Phần ${index + 1}', textAlign: TextAlign.center),
            Text('$count/${part.questions.length}', textAlign: TextAlign.center),
          ],
        ),
      ),
      onSelected: (_) => _selectPart(index),
    );
  }

  bool get _editable => _frozen == null && !_busy &&
      widget.lease.isCurrent && widget.lease.owner != null;

  void _selectOption(ReadingFullQuestion question, String value, bool on) {
    if (!_editable) return;
    setState(() {
      // Re-read state, not a snapshot; same-frame multi-selection is bounded.
      final updated = {...(_choices[question.id] ?? const <String>{})};
      if (!on) {
        updated.remove(value);
      } else if (question.choose == 1) {
        updated..clear()..add(value);
      } else if (updated.length < question.choose) {
        updated.add(value);
      }
      _choices[question.id] = updated;
    });
  }

  String _optionLabel(ReadingExamOption option) =>
      widget.exam.id == ReadingCam15ThreePin.testId && option.value != option.label
          ? '${option.value} · ${option.label}' : option.label;

  Widget _textField(ReadingFullQuestion question, String key) => TextFormField(
        key: ValueKey(key),
        initialValue: _text[question.id] ?? '',
        readOnly: !_editable,
        maxLength: 120,
        textInputAction: TextInputAction.done,
        scrollPadding: const EdgeInsets.fromLTRB(12, 24, 12, 96),
        decoration: InputDecoration(
          labelText: 'Đáp án câu ${question.number}',
          counterText: '',
          isDense: true,
        ),
        onChanged: (value) {
          if (_editable) setState(() => _text[question.id] = value);
        },
      );

  Widget _textQuestion(ReadingFullQuestion question, String key) {
    // A single literal underscore placeholder in the verified prompt may be
    // rendered inline. A group/table flattened into source text is not
    // reconstructed by guessing columns or answer locations.
    final blanks = RegExp(r'_{2,}').allMatches(question.prompt).toList();
    if (blanks.length == 1) {
      final blank = blanks.single;
      return Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 4,
        runSpacing: 4,
        children: [
          if (blank.start > 0) SelectableText(question.prompt.substring(0, blank.start)),
          SizedBox(width: 155, child: _textField(question, key)),
          if (blank.end < question.prompt.length)
            SelectableText(question.prompt.substring(blank.end)),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        if (question.prompt.isNotEmpty) SelectableText(question.prompt),
        _textField(question, key),
      ],
    );
  }

  Widget _matchingQuestion(ReadingFullQuestion question, String key,
      Set<String> selected) => InputDecorator(
        decoration: InputDecoration(labelText: 'Đáp án câu ${question.number}'),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            key: ValueKey('$key-dropdown'),
            isExpanded: true,
            itemHeight: null,
            value: selected.isEmpty ? null : selected.single,
            hint: const Text('Chọn đáp án'),
            items: [
              for (final option in question.options)
                DropdownMenuItem<String>(
                  key: ValueKey('$key-${option.value}'),
                  value: option.value,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(_optionLabel(option)),
                  ),
                ),
            ],
            onChanged: !_editable ? null : (value) {
              if (value != null) _selectOption(question, value, true);
            },
          ),
        ),
      );

  Widget _question(ReadingFullQuestion question, {required bool showInstructions}) {
    final selected = _choices[question.id] ?? const <String>{};
    final key = 'reading-full-answer-${question.number}';
    final matching = question.choose == 1 &&
        (question.type == 'matching-info' || question.type == 'matching-heading');
    final multi = question.choose > 1;
    return _ReadingPanel(children: [
      if (showInstructions && question.instructions.isNotEmpty)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.secondaryContainer,
            borderRadius: BorderRadius.circular(8),
          ),
          child: SelectableText(question.instructions,
            style: TextStyle(color: Theme.of(context).colorScheme.onSecondaryContainer)),
        ),
      Text('Câu ${question.number}', style: Theme.of(context).textTheme.titleMedium),
      if (question.options.isEmpty)
        _textQuestion(question, key)
      else ...[
        if (question.prompt.isNotEmpty) SelectableText(question.prompt),
        if (matching)
          _matchingQuestion(question, key, selected)
        else ...[
          if (multi) Text('Chọn ${question.choose} đáp án.'),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final option in question.options)
                FilterChip(
                  key: ValueKey('$key-${option.value}'),
                  label: Text(_optionLabel(option)),
                  showCheckmark: false,
                  avatar: Icon(
                    multi ? selected.contains(option.value)
                        ? Icons.check_box : Icons.check_box_outline_blank
                        : selected.contains(option.value)
                            ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                    color: selected.contains(option.value)
                        ? LearnHub.ink : Theme.of(context).colorScheme.onSurfaceVariant,
                    size: 18,
                  ),
                  selected: selected.contains(option.value),
                  selectedColor: LearnHub.sky,
                  disabledColor: selected.contains(option.value) ? LearnHub.sky : null,
                  labelStyle: selected.contains(option.value)
                      ? const TextStyle(color: LearnHub.ink)
                      : null,
                  onSelected: !_editable ? null :
                      (on) => _selectOption(question, option.value, on),
                ),
            ],
          ),
        ],
      ],
    ]);
  }
}

// Handle local failures even if there is no longer a screen to observe them.
Future<bool> _recordReceipt(
    Future<void> Function() save) async {
  try {
    await save();
    return true;
  } catch (_) {
    return false;
  }
}

class _ReadingFullResult extends StatefulWidget {
  const _ReadingFullResult({
    required this.exam,
    required this.lease,
    required this.loadReview,
    required this.attempt,
    required this.answers,
    required this.score,
    required this.save,
    required this.initialSave,
  });

  final ReadingFullExam exam;
  final UserLease lease;
  final Future<Map<String, dynamic>> Function(String) loadReview;
  final String attempt;
  final Map<String, String> answers;
  final int score;
  final Future<void> Function()? save;
  final Future<bool>? initialSave;

  @override
  State<_ReadingFullResult> createState() => _ReadingFullResultState();
}

enum _ReadingReviewFilter { all, incorrect, unanswered, needsReview }

class _ReadingFullResultState extends State<_ReadingFullResult> {
  Map<String, ({String answer, String explanation, bool correct})>? _review;
  bool _loading = false;
  bool? _receiptSaved;
  bool _savingReceipt = false;
  var _filter = _ReadingReviewFilter.all;
  int? _reviewIndex;
  bool _passageOpen = false;

  bool _visible(ReadingFullQuestion question) {
    final answered = widget.answers.containsKey(question.id);
    final correct = _review![question.id]!.correct;
    return switch (_filter) {
      _ReadingReviewFilter.all => true,
      _ReadingReviewFilter.incorrect => answered && !correct,
      _ReadingReviewFilter.unanswered => !answered,
      _ReadingReviewFilter.needsReview => !correct,
    };
  }

  int get _incorrectCount => widget.answers.length - widget.score;
  int get _unansweredCount => ReadingFullExam.length - widget.answers.length;

  int _count(_ReadingReviewFilter filter) => switch (filter) {
        _ReadingReviewFilter.all => ReadingFullExam.length,
        _ReadingReviewFilter.incorrect => _incorrectCount,
        _ReadingReviewFilter.unanswered => _unansweredCount,
        _ReadingReviewFilter.needsReview => _incorrectCount + _unansweredCount,
      };

  String _label(_ReadingReviewFilter filter) => switch (filter) {
        _ReadingReviewFilter.all => 'Tất cả',
        _ReadingReviewFilter.incorrect => 'Câu sai',
        _ReadingReviewFilter.unanswered => 'Bỏ trống',
        _ReadingReviewFilter.needsReview => 'Cần ôn',
      };

  @override
  void initState() {
    super.initState();
    widget.lease.scope.addListener(_ownerChanged);
    _loadReview();
    _saveReceipt(initialSave: widget.initialSave);
  }

  @override
  void dispose() {
    widget.lease.scope.removeListener(_ownerChanged);
    super.dispose();
  }

  void _ownerChanged() {
    if (!widget.lease.isCurrent) {
      _reviewIndex = null;
      _passageOpen = false;
      _review = null;
    }
    if (mounted) setState(() {});
  }

  // A local storage failure cannot erase an acknowledged server score.
  // Retry saves this immutable receipt; it never calls the grader again.
  Future<void> _saveReceipt({Future<bool>? initialSave}) async {
    final save = widget.save;
    if (save == null || _savingReceipt || _receiptSaved == true) return;
    final lease = widget.lease;
    if (!lease.isCurrent) return;
    setState(() => _savingReceipt = true);
    final saved = await (initialSave ?? _recordReceipt(save));
    if (!mounted || !lease.isCurrent) return;
    setState(() {
      _receiptSaved = saved;
      _savingReceipt = false;
    });
  }

  Future<void> _loadReview() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      widget.lease.validate(writing: true);
      final response = await widget.loadReview(widget.attempt)
          .timeout(const Duration(seconds: 15));
      widget.lease.validate(writing: true);
      final rows = response['questions'] as Map;
      final submitted = response['submitted_answers'] as Map;
      final checked = <String, ({String answer, String explanation, bool correct})>{};
      if (rows.length != ReadingFullExam.length ||
          !mapEquals(submitted, widget.answers)) {
        throw const FormatException('Reading review mismatch');
      }
      for (final question in widget.exam.questions) {
        final row = rows[question.id];
        if (row is! Map || row['answer'] is! String) {
          throw const FormatException('Reading review incomplete');
        }
        final variants = row['alternatives'];
        if (variants != null &&
            (variants is! List || variants.any((answer) => answer is! String))) {
          throw const FormatException('Unsupported Reading review');
        }
        final answer = row['answer'] as String;
        if (widget.exam.id == ReadingCam15ThreePin.testId &&
            (answer.trim().isEmpty ||
                (question.options.isNotEmpty &&
                    !question.options.any((option) => option.value == answer)))) {
          throw const FormatException('Reading candidate review option mismatch');
        }
        final picked = submitted[question.id] as String?;
        final normalized = picked?.trim().toLowerCase();
        final matches = normalized != null &&
            [answer, if (variants is List) ...variants.cast<String>()]
                .any((key) => key.trim().toLowerCase() == normalized);
        checked[question.id] = (
          answer: ReadingFullExam.plain(answer),
          explanation: ReadingFullExam.plain(row['explanation']),
          correct: matches,
        );
      }
      if (checked.values.where((row) => row.correct).length != widget.score) {
        throw const FormatException('Reading review score mismatch');
      }
      if (mounted && widget.lease.isCurrent) setState(() => _review = checked);
    } catch (_) {
      // Verified total remains available even if review is withdrawn or offline.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<ReadingFullQuestion> get _filtered =>
      widget.exam.questions.where(_visible).toList();

  void _setFilter(_ReadingReviewFilter filter) {
    setState(() => _filter = filter);
  }

  void _openReview(int index, {_ReadingReviewFilter? filter}) {
    if (!widget.lease.isCurrent || _review == null) return;
    setState(() {
      if (filter != null) _filter = filter;
      _reviewIndex = index;
      _passageOpen = false;
    });
  }

  void _backFromDetail() {
    setState(() {
      if (_passageOpen) {
        _passageOpen = false;
      } else {
        _reviewIndex = null;
      }
    });
  }

  void _nextReview(int? displayedIndex, _ReadingReviewFilter displayedFilter) {
    // Two taps from the same rendered question can arrive before the next
    // question paints. The old callback must not skip a question or finish
    // the review early, even though the mutable index has already advanced.
    if (displayedIndex == null ||
        _reviewIndex != displayedIndex ||
        _filter != displayedFilter ||
        _passageOpen ||
        _review == null ||
        !widget.lease.isCurrent) {
      return;
    }
    setState(() {
      _passageOpen = false;
      _reviewIndex = displayedIndex + 1 < _filtered.length
          ? displayedIndex + 1 : null;
    });
  }

  ReadingFullPart _partFor(ReadingFullQuestion question) =>
      widget.exam.parts.firstWhere((part) =>
          part.questions.any((candidate) => candidate.id == question.id));

  @override
  Widget build(BuildContext context) {
    final current = widget.lease.isCurrent && widget.lease.owner != null;
    final displayedReviewIndex = _reviewIndex;
    final displayedReviewFilter = _filter;
    final detail = current && _reviewIndex != null && _review != null;
    final question = detail ? _filtered[_reviewIndex!] : null;
    return PopScope(
      canPop: !detail,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && detail) _backFromDetail();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: AppBackButton(onPressed: detail ? _backFromDetail : null),
          title: Text(!detail ? 'Tổng kết Reading' :
              _passageOpen ? 'Bài đọc' :
              _filter == _ReadingReviewFilter.incorrect ? 'Ôn câu sai' : 'Ôn đáp án'),
        ),
        bottomNavigationBar: detail && !_passageOpen
            ? SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                  child: PrimaryButton(
                    label: _reviewIndex! + 1 == _filtered.length
                        ? 'Về tổng kết' : 'Câu tiếp theo',
                    onPressed: () => _nextReview(
                        displayedReviewIndex, displayedReviewFilter),
                  ),
                ),
              )
            : null,
        body: ResponsiveContent(
          reading: true,
          child: !current
              ? const Center(child: Text('Phiên học đã thay đổi. Hãy quay lại.'))
              : question == null ? _summary(context) :
                  _passageOpen ? _passageReview(context, question) :
                  _reviewPage(context, question),
        ),
      ),
    );
  }

  Widget _summary(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final percent = widget.score * 100 / ReadingFullExam.length;
    final percentLabel = percent.toStringAsFixed(percent % 1 == 0 ? 0 : 1);
    return ListView(
      padding: const EdgeInsets.all(12),
      key: const PageStorageKey('reading-full-summary'),
      children: [
        Text(widget.exam.title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        _ReadingPanel(children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text('Đúng ${widget.score}/${ReadingFullExam.length} câu',
                  style: Theme.of(context).textTheme.headlineSmall),
              Chip(label: Text('$percentLabel%', style: const TextStyle(color: LearnHub.ink)),
                    backgroundColor: LearnHub.mint),
            ],
          ),
          LinearProgressIndicator(
              key: const ValueKey('reading-full-score-progress'),
              value: widget.score / ReadingFullExam.length,
              color: _readingReviewFill(colors),
              backgroundColor: colors.surfaceContainerHighest),
          Text.rich(TextSpan(children: [
            TextSpan(text: 'Sai $_incorrectCount', style: TextStyle(color: colors.error)),
            const TextSpan(text: ' • '),
            TextSpan(text: 'Bỏ trống $_unansweredCount',
                style: TextStyle(color: colors.onSurfaceVariant)),
          ])),
          Text('Đã trả lời ${widget.answers.length}/${ReadingFullExam.length} câu'),
          const Text('Điểm từ máy chủ; không quy đổi band IELTS.'),
          if (_receiptSaved == true)
            const Text('Đã lưu điểm trên thiết bị này.'),
          if (_receiptSaved == false) ...[
            const Text('Chưa lưu được điểm trên thiết bị. Điểm máy chủ không thay đổi.'),
            SecondaryButton(label: 'Lưu lại kết quả',
                onPressed: _savingReceipt ? null : _saveReceipt),
          ],
        ]),
        if (_loading) const LinearProgressIndicator(),
        if (!_loading && _review == null) ...[
          const Text('Chưa tải được đáp án và giải thích.'),
          SecondaryButton(label: 'Tải lại đáp án', onPressed: _loadReview),
        ],
        if (_review != null) ...[
          _ReadingPanel(children: [
            Text('Ôn đáp án', style: Theme.of(context).textTheme.titleMedium),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final filter in _ReadingReviewFilter.values)
                  ChoiceChip(
                    key: ValueKey('reading-review-${filter.name}'),
                    label: Text('${_label(filter)} (${_count(filter)})'),
                    selected: _filter == filter,
                    selectedColor: LearnHub.sky,
                    showCheckmark: false,
                    labelStyle: _filter == filter
                        ? const TextStyle(color: LearnHub.ink) : null,
                    onSelected: (_) => _setFilter(filter),
                  ),
              ],
            ),
            Text('Đang xem ${_count(_filter)}/${ReadingFullExam.length} câu'),
            if (_count(_filter) == 0)
              const Text('Không có câu nào trong mục này.'),
            if (_incorrectCount > 0)
              SizedBox(width: double.infinity,
                child: PrimaryButton(label: 'Ôn $_incorrectCount câu sai',
                    onPressed: () => _openReview(0, filter: _ReadingReviewFilter.incorrect))),
          ]),
          for (final (index, question) in _filtered.indexed)
            _ReadingPanel(children: [
              Material(
                color: Colors.transparent,
                child: ListTile(
                  key: ValueKey('reading-review-question-${question.number}'),
                  contentPadding: EdgeInsets.zero,
                  leading: Text('${question.number}.'),
                  title: Text(question.prompt.isEmpty ? 'Câu ${question.number}' : question.prompt,
                      maxLines: 3, overflow: TextOverflow.ellipsis),
                  subtitle: Text(widget.answers.containsKey(question.id)
                      ? _review![question.id]!.correct ? 'Đúng' : 'Sai' : 'Bỏ trống'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _openReview(index),
                ),
              ),
            ]),
        ],
        TextButton(onPressed: () => Navigator.maybePop(context),
            child: const Text('Về danh sách đề')),
      ],
    );
  }

  Widget _passageReview(BuildContext context, ReadingFullQuestion question) {
    final part = _partFor(question);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        _ReadingPanel(children: [
          Text('Phần ${part.number} · ${part.title}',
              style: Theme.of(context).textTheme.titleLarge),
          SelectableText(part.body),
        ]),
        SecondaryButton(label: 'Về câu đang ôn', onPressed: _backFromDetail),
      ],
    );
  }

  Widget _reviewPage(BuildContext context, ReadingFullQuestion question) {
    final part = _partFor(question);
    return ListView(
      key: ValueKey('reading-full-review-${question.number}'),
      padding: const EdgeInsets.all(12),
      children: [
        Text('${_reviewIndex! + 1}/${_filtered.length}'),
        LinearProgressIndicator(
            key: const ValueKey('reading-full-focused-progress'),
            value: (_reviewIndex! + 1) / _filtered.length,
            color: _readingReviewFill(Theme.of(context).colorScheme),
            backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest),
        const SizedBox(height: 12),
        _reviewQuestion(context, question),
        SecondaryButton(label: 'Xem đoạn bài đọc',
            icon: Icons.menu_book_outlined,
            onPressed: () => setState(() => _passageOpen = true)),
        const SizedBox(height: 8),
        Text('Phần ${part.number} · ${part.title}'),
        const Text('Điểm lượt gốc không đổi.'),
      ],
    );
  }

  Widget _reviewQuestion(BuildContext context, ReadingFullQuestion question) {
    final row = _review![question.id]!;
    final answer = widget.answers[question.id];
    final status = answer == null ? 'Bỏ trống' : (row.correct ? 'Đúng' : 'Sai');
    final colors = Theme.of(context).colorScheme;
    String display(String value) {
      if (widget.exam.id == ReadingCam15ThreePin.testId) {
        for (final option in question.options) {
          if (option.value == value && option.label != value) {
            return '${option.value} · ${option.label}';
          }
        }
      }
      return value;
    }
    Widget tile(String label, {bool? correct}) => Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: correct == null ? colors.surfaceContainer :
            correct ? LearnHub.mint : colors.errorContainer,
        border: Border.all(color: correct == null ? colors.outline :
            correct ? LearnHub.green : colors.error),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          if (correct != null) ...[
            Icon(correct ? Icons.check_circle_outline : Icons.cancel_outlined,
                color: correct ? LearnHub.ink : colors.onErrorContainer,
                semanticLabel: correct ? 'Đúng' : 'Sai'),
            const SizedBox(width: 8),
          ],
          Expanded(child: Text(label, style: TextStyle(
            color: correct == null ? colors.onSurface :
                correct ? LearnHub.ink : colors.onErrorContainer,
          ))),
        ],
      ),
    );
    final selectedValues = answer == null ? const <String>{} : question.choose > 1
        ? answer.split(', ').toSet() : {answer};
    final correctValues = question.choose > 1
        ? row.answer.split(', ').toSet() : {row.answer};
    return _ReadingPanel(children: [
      Text('Phần ${_partFor(question).number} · Câu ${question.number}'),
      Chip(
        label: Text('Câu ${question.number} · $status',
            style: TextStyle(
                color: answer == null
                    ? colors.onSurface
                    : row.correct ? LearnHub.ink : colors.onErrorContainer)),
        backgroundColor: answer == null
            ? colors.surface
            : row.correct ? LearnHub.mint : colors.errorContainer,
      ),
      if (question.prompt.isNotEmpty) Text(question.prompt),
      if (question.options.isNotEmpty) ...[
        for (final option in question.options)
          tile(display(option.value) == option.value ? option.label : display(option.value),
              correct: row.correct && selectedValues.contains(option.value)
                  ? true : correctValues.contains(option.value)
                      ? true : selectedValues.contains(option.value) ? false : null),
      ],
      if (answer != null)
        tile('Bạn chọn: ${display(answer)}', correct: row.correct)
      else tile('Bạn chưa trả lời câu này.'),
      tile('Đáp án: ${display(row.answer)}', correct: true),
      if (row.explanation.isNotEmpty)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: colors.secondaryContainer,
              borderRadius: BorderRadius.circular(8)),
          child: Text(row.explanation, style: TextStyle(color: colors.onSecondaryContainer)),
        ),
    ]);
  }
}

// Success green retains the approved hue while distinguishing the filled bar
// from the track in each theme (>=3:1 non-text contrast).
Color _readingReviewFill(ColorScheme colors) => colors.brightness == Brightness.dark
    ? LearnHub.green : const Color(0xff137142);

class _ReadingPanel extends StatelessWidget {
  const _ReadingPanel({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: LearnHub.surface(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: children,
        ),
      );
}
