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
  });

  final String label, answer;
  final bool answered, selected, correct;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pendingSelection = selected && !answered;
    final highlighted = answered && (correct || selected);
    final foreground = highlighted
        ? (correct ? AppTheme.success : AppColors.of(context).error)
        : Theme.of(context).colorScheme.onSurface;
    final background = highlighted
        ? (correct
            ? AppTheme.successContainer
            : AppColors.of(context).errorContainer)
        : Theme.of(context).colorScheme.surface;
    final answerText = Text(answer,
        style: Theme.of(context)
            .textTheme
            .bodyLarge!
            .copyWith(color: foreground));
    final selectionColor = Theme.of(context).colorScheme.primary;
    var description = '$label. $answer';
    if (pendingSelection) {
      description += '. Đã chọn';
    } else if (highlighted) {
      description += correct ? '. Đáp án đúng' : '. Đáp án đã chọn chưa đúng';
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s12),
      child: Semantics(
        button: true,
        selected: selected,
        enabled: !answered,
        label: description,
        onTap: answered ? null : onTap,
        excludeSemantics: true,
        child: Material(
          color: background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.input),
            side: BorderSide(
                color: highlighted
                    ? foreground
                    : AppColors.of(context).outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: answered ? null : onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.s16),
                child: Row(children: [
                  Text(label,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium!
                          .copyWith(color: foreground)),
                  const SizedBox(width: AppSpace.s16),
                  Expanded(
                    child: pendingSelection
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              answerText,
                              const SizedBox(height: AppSpace.s4),
                              Row(children: [
                                Icon(Icons.radio_button_checked,
                                    size: 18, color: selectionColor),
                                const SizedBox(width: AppSpace.s8),
                                Flexible(
                                  child: Text('Đã chọn',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelLarge!
                                          .copyWith(color: selectionColor)),
                                ),
                              ]),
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
                        color: foreground),
                  ],
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
