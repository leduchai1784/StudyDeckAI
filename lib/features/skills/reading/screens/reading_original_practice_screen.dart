import '../../../../app/routes/study_time_tracking.dart';
import '../../../../core/storage/user_scope.dart';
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
  });

  final String returnLabel;
  final UserLease? ownerLease;

  @override
  State<ReadingOriginalPracticeScreen> createState() =>
      _ReadingOriginalPracticeScreenState();
}

class _ReadingOriginalPracticeScreenState
    extends State<ReadingOriginalPracticeScreen> {
  final _answers = <int, int>{};
  int _question = 0;
  bool _questionsOpen = false;
  bool _submitting = false;

  Future<void> _submit() async {
    if (_submitting || widget.ownerLease?.isCurrent == false) return;
    _submitting = true;
    var openedSummary = false;
    try {
      final blank = ReadingOriginalPractice.questions.length - _answers.length;
      if (blank > 0) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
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
          ),
        );
        if (confirmed != true) return;
      }
      if (!mounted || widget.ownerLease?.isCurrent == false) return;
      final answers = Map<int, int>.unmodifiable(_answers);
      final returnLabel = widget.returnLabel;
      final ownerLease = widget.ownerLease;
      Navigator.of(context).pushReplacement<void, void>(
        MaterialPageRoute(
          settings: activeStudyRouteSettings,
          builder: (_) => _ReadingOriginalSummary(
            answers: answers,
            returnLabel: returnLabel,
            ownerLease: ownerLease,
          ),
        ),
      );
      openedSummary = true;
    } finally {
      if (!openedSummary) _submitting = false;
    }
  }

  @override
  Widget build(BuildContext context) => _PracticeLeaseBoundary(
        lease: widget.ownerLease,
        builder: _buildPractice,
      );

  Widget _buildPractice(BuildContext context) {
    final total = ReadingOriginalPractice.questions.length;
    return Scaffold(
      bottomNavigationBar:
          _questionsOpen ? _questionActions(total, _question) : null,
      appBar: AppBar(
        title: const Text('Luyện đọc có chấm'),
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
              const SizedBox(height: 8),
              Expanded(
                child: _questionsOpen
                    ? _questions(context, total)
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
        selectedColor: LearnHub.sky,
        labelStyle: _questionsOpen == questionsTab
            ? const TextStyle(color: LearnHub.ink)
            : null,
        onSelected: (_) => setState(() => _questionsOpen = questionsTab),
      );

  Widget _passage(BuildContext context) => ListView(
        key: const PageStorageKey('reading-original-passage-scroll'),
        padding: const EdgeInsets.all(16),
        children: [
          _OriginalPanel(
            children: [
              Text(ReadingOriginalPractice.title,
                  style: Theme.of(context).textTheme.headlineSmall),
              const Text('Bài luyện StudyDeck • Không phải đề IELTS'),
              for (final paragraph in ReadingOriginalPractice.paragraphs)
                SelectableText(paragraph),
            ],
          ),
          const SizedBox(height: 14),
          PrimaryButton(
            label: 'Sang câu hỏi',
            onPressed: () => setState(() => _questionsOpen = true),
          ),
        ],
      );

  Widget _questions(BuildContext context, int total) {
    final index = _question;
    final question = ReadingOriginalPractice.questions[index];
    return ListView(
      // Changing question resets the small-screen scroll position.
      key: ValueKey('reading-original-question-$index'),
      padding: const EdgeInsets.all(16),
      children: [
        Text('Câu ${index + 1}/$total • Đã trả lời ${_answers.length}/$total'),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: _answers.length / total,
          semanticsLabel: 'Đã trả lời ${_answers.length} trên $total câu',
        ),
        const SizedBox(height: 14),
        _OriginalPanel(
          children: [
            Text(index < 3
                ? 'Chọn một đáp án.'
                : 'Chọn theo thông tin có trong bài đọc.'),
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
                  labelStyle: _answers[index] == i
                      ? const TextStyle(color: LearnHub.ink)
                      : null,
                  onSelected: (selected) => setState(() {
                    if (selected) {
                      _answers[index] = i;
                    } else {
                      _answers.remove(index);
                    }
                  }),
                ),
              ),
          ],
        ),
      ],
    );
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
                          : () => setState(() => _question = index - 1),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: PrimaryButton(
                      label: index == total - 1 ? 'Nộp bài' : 'Câu tiếp',
                      onPressed: index == total - 1
                          ? _submit
                          : () => setState(() => _question = index + 1),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

class _ReadingOriginalSummary extends StatelessWidget {
  const _ReadingOriginalSummary({
    required this.answers,
    required this.returnLabel,
    this.ownerLease,
  });

  final Map<int, int> answers;
  final String returnLabel;
  final UserLease? ownerLease;

  @override
  Widget build(BuildContext context) => _PracticeLeaseBoundary(
        lease: ownerLease,
        builder: _buildSummary,
      );

  Widget _buildSummary(BuildContext context) {
    const questions = ReadingOriginalPractice.questions;
    final correct =
        answers.entries.where((a) => questions[a.key].correct == a.value).length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tổng kết bài đọc'),
        leading: const AppBackButton(),
      ),
      body: ResponsiveContent(
        reading: true,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _OriginalPanel(
              children: [
                Text('Đúng $correct/${questions.length} câu',
                    style: Theme.of(context).textTheme.headlineSmall),
                Text('Sai ${answers.length - correct} • '
                    'Bỏ trống ${questions.length - answers.length}'),
                const Text('Kết quả luyện tập, không quy đổi điểm IELTS. '
                    'Lượt này không lưu vào tiến độ.'),
              ],
            ),
            const SizedBox(height: 16),
            for (var i = 0; i < questions.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: _review(context, i, questions[i]),
              ),
            PrimaryButton(
              label: 'Luyện lại',
              onPressed: () {
                if (ownerLease?.isCurrent == false) return;
                Navigator.of(context).pushReplacement<void, void>(
                  MaterialPageRoute(
                    settings: activeStudyRouteSettings,
                    builder: (_) => ReadingOriginalPracticeScreen(
                      returnLabel: returnLabel,
                      ownerLease: ownerLease,
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
            SecondaryButton(
              label: returnLabel,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _review(
      BuildContext context, int index, ReadingOriginalQuestion question) {
    final answer = answers[index];
    final correct = answer == question.correct;
    final status = answer == null ? 'Bỏ trống' : (correct ? 'Đúng' : 'Sai');
    final colors = Theme.of(context).colorScheme;
    return _OriginalPanel(
      children: [
        Chip(
          label: Text('Câu ${index + 1} · $status',
              style: TextStyle(
                  color: answer == null
                      ? colors.onSurface
                      : correct
                          ? LearnHub.ink
                          : colors.onErrorContainer)),
          backgroundColor: answer == null
              ? colors.surface
              : correct
                  ? LearnHub.mint
                  : colors.errorContainer,
        ),
        Text(question.text, style: Theme.of(context).textTheme.titleMedium),
        if (answer != null) Text('Bạn chọn: ${question.options[answer]}'),
        Text('Đáp án: ${question.options[question.correct]}'),
        Text(question.explanation),
      ],
    );
  }
}

/// Direct Home entry is an ephemeral exercise belonging to the lease that
/// opened it. Keep the guard through route replacement and retries. Existing
/// standalone catalog entry is unchanged when no lease is supplied.
class _PracticeLeaseBoundary extends StatelessWidget {
  const _PracticeLeaseBoundary({required this.lease, required this.builder});

  final UserLease? lease;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    final captured = lease;
    if (captured == null) return builder(context);
    return ListenableBuilder(
      listenable: captured.scope,
      builder: (context, _) => captured.isCurrent
          ? builder(context)
          : StudyTimeRoutePhase(
              active: false,
              child: Scaffold(
                appBar: AppBar(
                  leading: const AppBackButton(),
                  title: const Text('Thử thách hôm nay'),
                ),
                body: const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Tài khoản đã thay đổi. Hãy mở lại bài.'),
                  ),
                ),
              ),
            ),
    );
  }
}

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
