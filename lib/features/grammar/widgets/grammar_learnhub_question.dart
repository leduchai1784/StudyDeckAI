import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../shared/widgets/learn_hub.dart';
import 'grammar_answer_option.dart';
import 'grammar_learnhub_lesson.dart';

class GrammarQuestionCard extends StatelessWidget {
  const GrammarQuestionCard(
      {super.key,
      required this.prompt,
      this.hint,
      this.hintVisible = false,
      this.onToggleHint});
  final String prompt;

  /// Only pass a learner-safe suggestion. Never pass the answer explanation.
  final String? hint;
  final bool hintVisible;
  final VoidCallback? onToggleHint;

  @override
  Widget build(BuildContext context) {
    final suggestion = hint?.trim() ?? '';
    final text = Theme.of(context).textTheme;
    return GrammarLessonSection(
      title: 'Chọn đáp án đúng nhất để hoàn thành câu:',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(prompt, style: text.titleMedium?.copyWith(height: 1.45)),
        if (suggestion.isNotEmpty && onToggleHint != null) ...[
          const SizedBox(height: AppSpace.s8),
          Align(
              alignment: Alignment.centerLeft,
              child: Semantics(
                expanded: hintVisible,
                child: TextButton.icon(
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: onToggleHint,
                  icon: const Icon(Icons.lightbulb_outline_rounded),
                  label: Text(hintVisible ? 'Ẩn gợi ý' : 'Gợi ý'),
                ),
              )),
          if (hintVisible)
            Semantics(
                liveRegion: true,
                child: Container(
                  decoration:
                      LearnHub.surface(context, color: LearnHub.gold, depth: 0),
                  padding: const EdgeInsets.all(AppSpace.s12),
                  child: Text(suggestion,
                      style: text.bodyMedium?.copyWith(color: LearnHub.ink)),
                )),
        ],
      ]),
    );
  }
}

/// The owner supplies the result for each option only after grading.
enum GrammarOptionState {
  idle,
  selected,
  correct,
  selectedCorrect,
  selectedWrong
}

class GrammarOptionTile extends StatelessWidget {
  const GrammarOptionTile(
      {super.key,
      required this.label,
      required this.answer,
      required this.state,
      required this.onTap});
  final String label, answer;
  final GrammarOptionState state;

  /// Pass null for inactive distractors and whenever the attempt is locked.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GrammarAnswerOption(
        label: label, answer: answer,
        // Reuse the existing sky selection treatment for both practice surfaces.
        reviewPractice: true,
        selected: switch (state) {
          GrammarOptionState.selected ||
          GrammarOptionState.selectedCorrect ||
          GrammarOptionState.selectedWrong =>
            true,
          _ => false,
        },
        answered: state != GrammarOptionState.idle &&
            state != GrammarOptionState.selected,
        correct: state == GrammarOptionState.correct ||
            state == GrammarOptionState.selectedCorrect,
        onTap: onTap,
      );
}
