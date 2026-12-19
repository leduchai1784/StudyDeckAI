import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../shared/widgets/learn_hub.dart';
import 'grammar_learnhub_lesson.dart';
import 'grammar_learnhub_question.dart';

/// Body only. The full-screen summary route owns navigation and result actions.
class GrammarSummaryCard extends StatelessWidget {
  const GrammarSummaryCard(
      {super.key,
      required this.title,
      required this.correct,
      required this.total,
      required this.wrongCount});
  final String title;
  final int correct, total, wrongCount;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (total <= 0 ||
        correct < 0 ||
        wrongCount < 0 ||
        correct + wrongCount != total) {
      return GrammarLessonSection(
          title: title, child: const Text('Chưa có kết quả đầy đủ.'));
    }
    final perfect = correct == total && wrongCount == 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(
          header: true,
          child: Text('Kết quả của mục', style: text.headlineSmall)),
      const SizedBox(height: AppSpace.s4),
      Text(title, style: text.bodyLarge),
      const SizedBox(height: AppSpace.s16),
      Container(
        padding: const EdgeInsets.all(AppSpace.s16),
        decoration: LearnHub.surface(context,
            color: perfect ? LearnHub.mint : LearnHub.sky),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(perfect ? Icons.verified_rounded : Icons.fact_check_outlined,
              color: LearnHub.ink, size: 28),
          const SizedBox(height: AppSpace.s12),
          Text('Đúng $correct/$total câu',
              style: text.headlineMedium
                  ?.copyWith(color: LearnHub.ink, fontWeight: FontWeight.bold)),
          const SizedBox(height: AppSpace.s8),
          LinearProgressIndicator(
              value: correct / total,
              minHeight: 6,
              color: LearnHub.ink,
              backgroundColor: Colors.white70,
              semanticsLabel: 'Câu trả lời đúng'),
        ]),
      ),
      const SizedBox(height: AppSpace.s16),
      GrammarLessonSection(
        title: perfect ? 'Bạn đã làm đúng tất cả' : '$wrongCount câu chưa đúng',
        child: Text(
            perfect
                ? 'Không có câu nào cần làm lại.'
                : 'Bạn có thể làm lại các câu sai. Kết quả lần nộp này sẽ không thay đổi.',
            style: text.bodyMedium),
      ),
    ]);
  }
}

/// Insert into the review route's scroll view. Keep its controls in the route.
class GrammarWrongReview extends StatelessWidget {
  const GrammarWrongReview(
      {super.key,
      required this.position,
      required this.total,
      required this.question,
      required this.options,
      this.feedback});
  final int position, total;
  final GrammarQuestionCard question;
  final List<GrammarOptionTile> options;
  final Widget? feedback;

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('CÂU $position / $total',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: AppSpace.s8),
        const Text('Luyện lại không thay đổi kết quả đã ghi nhận.'),
        const SizedBox(height: AppSpace.s16),
        question,
        const SizedBox(height: AppSpace.s16),
        ...options,
        if (feedback != null) feedback!,
      ]);
}
