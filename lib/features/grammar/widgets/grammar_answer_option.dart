import 'package:flutter/material.dart';

import '../../../app/theme.dart';

/// Presentation only: the lesson owns answer locking, scoring and progress.
class GrammarAnswerOption extends StatelessWidget {
  const GrammarAnswerOption({
    super.key,
    required this.label,
    required this.answer,
    required this.answered,
    required this.selected,
    required this.correct,
    required this.onTap,
    this.reviewPractice = false,
  });

  final bool reviewPractice;
  final String label, answer;
  final bool answered, selected, correct;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pendingSelection = selected && !answered;
    final highlighted = answered && (correct || selected);
    final skySelected = pendingSelection && reviewPractice;
    final foreground = highlighted
        ? (correct ? AppTheme.success : AppTheme.tintAmberText)
        : skySelected
        ? AppColors.ink
        : Theme.of(context).colorScheme.onSurface;
    final background = highlighted
        ? (correct ? AppTheme.successContainer : AppTheme.tintAmberBg)
        : skySelected
        ? AppColors.sky
        : Theme.of(context).colorScheme.surface;
    final answerText = Text(
      answer,
      style: Theme.of(context).textTheme.bodyLarge!.copyWith(color: foreground),
    );
    var description = '$label. $answer';
    if (highlighted) {
      description += correct ? '. Đáp án đúng' : '. Đáp án đã chọn chưa đúng';
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s12),
      child: Semantics(
        button: true,
        selected: selected,
        enabled: !answered && onTap != null,
        label: description,
        onTap: answered ? null : onTap,
        excludeSemantics: true,
        child: Material(
          color: background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.input),
            side: BorderSide(
              width: pendingSelection ? 2.5 : 1,
              strokeAlign: BorderSide.strokeAlignInside,
              color: pendingSelection
                  ? (skySelected
                        ? AppColors.ink
                        : AppColors.of(context).primary)
                  : highlighted
                  ? foreground
                  : AppColors.of(context).outlineVariant,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: answered ? null : onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.s16),
                child: Row(
                  children: [
                    Text(
                      label,
                      style: Theme.of(context).textTheme.titleMedium!
                          .copyWith(color: foreground),
                    ),
                    const SizedBox(width: AppSpace.s16),
                    Expanded(
                      child: highlighted
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                answerText,
                                Text(
                                  correct ? 'Đáp án đúng' : 'Chưa đúng',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium!
                                      .copyWith(color: foreground),
                                ),
                              ],
                            )
                          : answerText,
                    ),
                    if (highlighted) ...[
                      const SizedBox(width: AppSpace.s8),
                      Icon(
                        correct
                            ? Icons.check_circle_outline
                            : Icons.cancel_outlined,
                        color: foreground,
                      ),
                    ],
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
