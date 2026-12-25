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
        final proceed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Nộp đề Reading?'),
            content: Text('Còn $blank câu bỏ trống hoặc chưa chọn đủ.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Làm tiếp'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Nộp đề'),
              ),
            ],
          ),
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

  @override
  Widget build(BuildContext context) {
    final current = widget.lease.isCurrent && widget.lease.owner != null;
    final part = widget.exam.parts[_part];
    final answers = _answers();
    final partAnswered =
        part.questions.where((question) => answers.containsKey(question.id)).length;
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(widget.exam.title),
      ),
      bottomNavigationBar: !current || _attempt == null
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
                        SizedBox(
                          width: double.infinity,
                          child: PrimaryButton(
                            label: _frozen == null ? 'Nộp đề' : 'Thử gửi lại',
                            loading: _busy,
                            onPressed: _busy ? null : _submit,
                          ),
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
                : Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              children: [
                                _tab('Bài đọc', !_questionsOpen, () => setState(() => _questionsOpen = false)),
                                _tab('Câu hỏi', _questionsOpen, () => setState(() => _questionsOpen = true)),
                              ],
                            ),
                            Wrap(
                              spacing: 8,
                              children: [
                                for (var i = 0; i < widget.exam.parts.length; i++)
                                  _tab('Phần ${i + 1}', _part == i, () => setState(() => _part = i)),
                              ],
                            ),
                            _answerProgress(
                              key: const ValueKey('reading-full-progress-total'),
                              text: 'Đã trả lời ${answers.length}/${ReadingFullExam.length} câu',
                              semanticLabel: 'Tiến độ toàn đề Reading',
                              answered: answers.length,
                              total: ReadingFullExam.length,
                            ),
                            const SizedBox(height: 6),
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
                      Expanded(
                        child: ListView(
                          key: PageStorageKey('reading-full-$_part-$_questionsOpen'),
                          padding: const EdgeInsets.all(16),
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
                                  Text(part.title, style: Theme.of(context).textTheme.titleLarge),
                                  const SizedBox(height: 12),
                                  SelectableText(part.body),
                                ],
                        ),
                      ),
                    ],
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
  }) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(text, style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 4),
        LinearProgressIndicator(
          key: key,
          value: total > 0 ? answered / total : 0,
          minHeight: 6,
          color: colors.primary,
          backgroundColor: colors.outlineVariant,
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

  Widget _tab(String label, bool selected, VoidCallback onTap) => ChoiceChip(
        label: Text(label),
        selected: selected,
        selectedColor: LearnHub.sky,
        labelStyle: selected ? const TextStyle(color: LearnHub.ink) : null,
        onSelected: (_) => onTap(),
      );

  Widget _question(ReadingFullQuestion question, {required bool showInstructions}) {
    final editable = _frozen == null && !_busy;
    final selected = _choices[question.id] ?? const <String>{};
    final key = 'reading-full-answer-${question.number}';
    return _ReadingPanel(children: [
      if (showInstructions && question.instructions.isNotEmpty)
        SelectableText(question.instructions),
      Text('Câu ${question.number}', style: Theme.of(context).textTheme.titleMedium),
      if (question.prompt.isNotEmpty) SelectableText(question.prompt),
      if (question.options.isEmpty)
        TextFormField(
          key: ValueKey(key),
          initialValue: _text[question.id] ?? '',
          readOnly: !editable,
          maxLength: 120,
          decoration: InputDecoration(labelText: 'Đáp án câu ${question.number}'),
          onChanged: (value) => setState(() => _text[question.id] = value),
        )
      else ...[
        if (question.choose > 1) Text('Chọn ${question.choose} đáp án.'),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final option in question.options)
              FilterChip(
                key: ValueKey('$key-${option.value}'),
                label: Text(widget.exam.id == ReadingCam15ThreePin.testId &&
                        option.value != option.label
                    ? '${option.value} · ${option.label}'
                    : option.label),
                selected: selected.contains(option.value),
                selectedColor: LearnHub.sky,
                labelStyle: selected.contains(option.value)
                    ? const TextStyle(color: LearnHub.ink)
                    : null,
                onSelected: !editable
                    ? null
                    : (on) {
                        if (_busy ||
                            _frozen != null ||
                            !widget.lease.isCurrent ||
                            widget.lease.owner == null) {
                          return;
                        }
                        setState(() {
                          // Two different chips can be tapped before the
                          // next frame. Read the latest selection, not the
                          // snapshot captured by this widget's build.
                          final updated = {
                            ...(_choices[question.id] ?? const <String>{}),
                          };
                          if (!on) {
                            updated.remove(option.value);
                          } else if (question.choose == 1) {
                            updated
                              ..clear()
                              ..add(option.value);
                          } else if (updated.length < question.choose) {
                            updated.add(option.value);
                          }
                          _choices[question.id] = updated;
                        });
                      },
              ),
          ],
        ),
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

  void _ownerChanged() => setState(() {});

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
      if (mounted) setState(() => _review = checked);
    } catch (_) {
      // Verified total remains available even if review is withdrawn or offline.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          leading: const AppBackButton(),
          title: const Text('Tổng kết Reading'),
        ),
        body: ResponsiveContent(
          reading: true,
          child: !widget.lease.isCurrent || widget.lease.owner == null
              ? const Center(child: Text('Phiên học đã thay đổi. Hãy quay lại.'))
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _ReadingPanel(children: [
                      Text('Đúng ${widget.score}/${ReadingFullExam.length} câu',
                          style: Theme.of(context).textTheme.headlineSmall),
                      Text('Sai ${widget.answers.length - widget.score} • '
                          'Bỏ trống ${ReadingFullExam.length - widget.answers.length}'),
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
                        Text('Ôn đáp án',
                            style: Theme.of(context).textTheme.titleMedium),
                        const Text('Chỉ xem lại bài đã nộp; điểm không thay đổi.'),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            for (final filter in _ReadingReviewFilter.values)
                              ChoiceChip(
                                key: ValueKey('reading-review-${filter.name}'),
                                label: Text('${_label(filter)} (${_count(filter)})'),
                                selected: _filter == filter,
                                selectedColor: LearnHub.sky,
                                labelStyle: _filter == filter
                                    ? const TextStyle(color: LearnHub.ink)
                                    : null,
                                onSelected: (_) => setState(() => _filter = filter),
                              ),
                          ],
                        ),
                        Text('Đang xem ${_count(_filter)}/${ReadingFullExam.length} câu'),
                      ]),
                      if (_count(_filter) == 0)
                        const Text('Không có câu nào trong mục này.'),
                      for (final part in widget.exam.parts)
                        if (part.questions.any(_visible)) ...[
                          Text('Phần ${part.number} · ${part.title}',
                              style: Theme.of(context).textTheme.titleLarge),
                          for (final question in part.questions.where(_visible))
                            _reviewQuestion(context, question),
                        ],
                    ],
                  ],
                ),
        ),
      );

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
    return _ReadingPanel(children: [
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
      if (answer != null) Text('Bạn chọn: ${display(answer)}')
      else const Text('Bạn chưa trả lời câu này.'),
      Text('Đáp án: ${display(row.answer)}'),
      if (row.explanation.isNotEmpty) Text(row.explanation),
    ]);
  }
}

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
