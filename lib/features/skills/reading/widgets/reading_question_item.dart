import 'package:flutter/material.dart';
import '../../../../app/theme.dart';
import '../models/reading_test_model.dart';

class ReadingQuestionItem extends StatelessWidget {
  final ReadingQuestion question;
  final String currentAnswer;
  final ValueChanged<String> onAnswerChanged;

  const ReadingQuestionItem({
    super.key,
    required this.question,
    required this.currentAnswer,
    required this.onAnswerChanged,
  });

  @override
  Widget build(BuildContext context) {
    final bool isAnswered = currentAnswer.trim().isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isAnswered
              ? AppColors.of(context).primary.withValues(alpha: 0.4)
              : AppColors.of(context).outlineVariant,
          width: isAnswered ? 1.4 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Question Header: Number + Prompt
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isAnswered
                      ? AppColors.of(context).primary
                      : AppColors.of(context).surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Câu ${question.number}',
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: isAnswered
                            ? Colors.white
                            : AppColors.of(context).onSurfaceVariant,
                      ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  question.prompt,
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.of(context).onSurface,
                        height: 1.4,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s12),

          // Render Question Inputs
          _buildInputWidget(context),
        ],
      ),
    );
  }

  Widget _buildInputWidget(BuildContext context) {
    switch (question.type) {
      case ReadingQuestionType.trueFalseNotGiven:
        return _buildChoiceRow(context, ['TRUE', 'FALSE', 'NOT GIVEN']);
      case ReadingQuestionType.yesNoNotGiven:
        return _buildChoiceRow(context, ['YES', 'NO', 'NOT GIVEN']);
      case ReadingQuestionType.multipleChoice:
        return _buildMultipleChoiceList(context);
      case ReadingQuestionType.matchingHeadings:
      case ReadingQuestionType.sentenceCompletion:
        if (question.options != null && question.options!.isNotEmpty) {
          return _buildMultipleChoiceList(context);
        }
        return _buildTextInput(context);
      case ReadingQuestionType.noteCompletion:
        return _buildTextInput(context);
    }
  }

  // Row of Chips for TRUE/FALSE/NOT GIVEN
  Widget _buildChoiceRow(BuildContext context, List<String> options) {
    return Row(
      children: options.map((opt) {
        final isSelected = currentAnswer.toUpperCase() == opt.toUpperCase();
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: InkWell(
              onTap: () => onAnswerChanged(opt),
              borderRadius: BorderRadius.circular(8),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(vertical: 9),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppColors.of(context).primary
                      : AppColors.of(context).surfaceContainerLow,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isSelected
                        ? AppColors.of(context).primary
                        : AppColors.of(context).outlineVariant,
                    width: isSelected ? 1.5 : 1.0,
                  ),
                ),
                child: Text(
                  opt,
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: isSelected
                            ? Colors.white
                            : AppColors.of(context).onSurfaceVariant,
                      ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  // Vertical list of Multiple Choice options (A, B, C, D)
  Widget _buildMultipleChoiceList(BuildContext context) {
    final opts = question.options ?? [];
    return Column(
      children: opts.map((opt) {
        // Extract letter prefix if present (e.g. "A. It has already...")
        final letter =
            opt.isNotEmpty ? opt.split('.').first.trim().toUpperCase() : '';
        final isSelected = currentAnswer.toUpperCase() == letter ||
            currentAnswer.toUpperCase() == opt.toUpperCase();

        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: InkWell(
            onTap: () => onAnswerChanged(letter.isNotEmpty ? letter : opt),
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: isSelected
                    ? AppColors.of(context).primaryContainer
                    : AppColors.of(context).surfaceContainerLow,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isSelected
                      ? AppColors.of(context).primary
                      : AppColors.of(context).outlineVariant,
                  width: isSelected ? 1.5 : 1.0,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isSelected
                          ? AppColors.of(context).primary
                          : Colors.white,
                      border: Border.all(
                        color: isSelected
                            ? AppColors.of(context).primary
                            : AppColors.of(context).onSurfaceVariant,
                      ),
                    ),
                    child: Text(
                      letter,
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                            fontWeight: FontWeight.bold,
                            color: isSelected
                                ? Colors.white
                                : AppColors.of(context).onSurfaceVariant,
                          ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      opt,
                      style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                            color: isSelected
                                ? AppColors.of(context).primary
                                : AppColors.of(context).onSurface,
                            fontWeight: isSelected
                                ? FontWeight.w600
                                : FontWeight.normal,
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  // Text Input for Fill in the Blanks / Note Completion
  Widget _buildTextInput(BuildContext context) {
    return TextFormField(
      initialValue: currentAnswer,
      onChanged: onAnswerChanged,
      decoration: InputDecoration(
        hintText: 'Nhập câu trả lời...',
        hintStyle: Theme.of(context)
            .textTheme
            .bodyMedium!
            .copyWith(color: AppColors.of(context).onSurfaceVariant),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        filled: true,
        fillColor: AppColors.of(context).surfaceContainerLow,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.input),
          borderSide: BorderSide(color: AppColors.of(context).outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.input),
          borderSide: BorderSide(color: AppColors.of(context).outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.input),
          borderSide: BorderSide(color: AppColors.of(context).primary),
        ),
        suffixIcon: currentAnswer.isNotEmpty
            ? const Icon(Icons.check_circle_rounded,
                color: Color(0xFF10B981), size: AppDimensions.iconSmall)
            : null,
      ),
      style: Theme.of(context)
          .textTheme
          .titleSmall!
          .copyWith(fontWeight: FontWeight.w600),
    );
  }
}
