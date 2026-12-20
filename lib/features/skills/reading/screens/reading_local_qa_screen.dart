import 'package:flutter/material.dart';

import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/foundation_buttons.dart';
import '../../../../shared/widgets/learn_hub.dart';

enum _Choice {
  yes('Đúng'),
  no('Sai'),
  unknown('Không có thông tin');

  const _Choice(this.label);
  final String label;
}

typedef _Question = ({String statement, _Choice answer, String evidence});

/// Original StudyDeck sample. This route is intentionally not registered in the
/// public catalog. Attempts exist only while this widget is mounted.
class ReadingLocalQaScreen extends StatefulWidget {
  const ReadingLocalQaScreen({super.key});

  @override
  State<ReadingLocalQaScreen> createState() => _ReadingLocalQaScreenState();
}

class _ReadingLocalQaScreenState extends State<ReadingLocalQaScreen> {
  static const _questions = <_Question>[
    (
      statement: 'The repair table opens once a week.',
      answer: _Choice.yes,
      evidence: 'Bài đọc ghi rõ bàn sửa đồ mở vào mỗi thứ Tư.'
    ),
    (
      statement: 'Visitors may bring two objects at one time.',
      answer: _Choice.no,
      evidence: 'Mỗi khách chỉ được mang một món: “one object per visit”.'
    ),
    (
      statement: 'The volunteers receive free bus tickets.',
      answer: _Choice.unknown,
      evidence: 'Bài đọc có nhắc tình nguyện viên nhưng không nói về vé xe.'
    ),
  ];

  final _answers = <int, _Choice>{};
  bool _submitted = false;

  void _reset() => setState(() {
        _answers.clear();
        _submitted = false;
      });

  @override
  Widget build(BuildContext context) {
    final correct = _answers.entries
        .where((entry) => _questions[entry.key].answer == entry.value)
        .length;
    final blank = _questions.length - _answers.length;
    final wrong = _answers.length - correct;
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(_submitted ? 'Tổng kết bài đọc' : 'Luyện đọc thử'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              key: ValueKey(_submitted),
              padding: const EdgeInsets.all(16),
              children: [
                if (_submitted) ...[
                  _panel(
                    context,
                    [
                      Text('Đúng $correct/${_questions.length} câu',
                          style: Theme.of(context).textTheme.headlineSmall),
                      Text('Sai $wrong • Bỏ trống $blank'),
                      const Text('Kết quả chỉ dùng trong lượt này.'),
                    ],
                  ),
                  for (var i = 0; i < _questions.length; i++)
                    _review(context, i),
                  SecondaryButton(label: 'Làm lại', onPressed: _reset),
                ] else ...[
                  _panel(context, [
                    Text('A repair table at the market',
                        style: Theme.of(context).textTheme.titleLarge),
                    const Text(
                        'Bài luyện StudyDeck • Không phải đề thi hay điểm IELTS.'),
                    const Text(
                      'Every Wednesday, a volunteer repair table opens at '
                      'Brook Market from 4 to 6 p.m. Visitors can bring one '
                      'object per visit. The volunteers help with loose buttons '
                      'and small tears, but they do not repair electrical items.',
                    ),
                  ]),
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text(
                        'Chọn Đúng, Sai hoặc Không có thông tin theo bài đọc.'),
                  ),
                  for (var i = 0; i < _questions.length; i++)
                    _question(context, i),
                  Text('Đã trả lời ${_answers.length}/${_questions.length} câu'),
                  const SizedBox(height: 8),
                  PrimaryButton(
                    label: 'Nộp bài',
                    onPressed: () => setState(() => _submitted = true),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _panel(BuildContext context, List<Widget> children) => Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(14),
        decoration: LearnHub.surface(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: children,
        ),
      );

  Widget _heading(BuildContext context, int index) => Text(
        '${index + 1}. ${_questions[index].statement}',
        style: Theme.of(context).textTheme.titleMedium,
      );

  Widget _question(BuildContext context, int index) => _panel(context, [
        _heading(context, index),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final option in _Choice.values)
              ChoiceChip(
                key: ValueKey('reading-local-qa-$index-${option.name}'),
                label: Text(option.label),
                selected: _answers[index] == option,
                selectedColor: LearnHub.sky,
                labelStyle: _answers[index] == option
                    ? const TextStyle(color: LearnHub.ink)
                    : null,
                onSelected: (selected) => setState(() {
                  if (selected) {
                    _answers[index] = option;
                  } else {
                    _answers.remove(index);
                  }
                }),
              ),
          ],
        ),
      ]);

  Widget _review(BuildContext context, int index) {
    final question = _questions[index];
    final answer = _answers[index];
    final colors = Theme.of(context).colorScheme;
    final status = answer == null
        ? 'Bỏ trống'
        : answer == question.answer
            ? 'Đúng'
            : 'Sai';
    return _panel(context, [
      _heading(context, index),
      Text(
        'Câu ${index + 1}: $status',
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: answer == null
                  ? colors.onSurfaceVariant
                  : answer == question.answer
                      ? colors.primary
                      : colors.error,
            ),
      ),
      Text('Bạn chọn: ${answer?.label ?? '—'}'),
      Text('Đáp án: ${question.answer.label}'),
      Text(question.evidence),
    ]);
  }
}
