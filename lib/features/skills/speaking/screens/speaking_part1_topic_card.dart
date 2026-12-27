import 'package:flutter/material.dart';
import '../../../../app/theme.dart';
import '../../../../shared/widgets/learn_hub.dart';
import '../models/speaking_model.dart';
import '../services/speaking_completion_store.dart';
import '../widgets/speaking_topic_progress_bars.dart';

/// Compact, shared Part 1 card: only verified current-source confirmation
/// receipts count toward progress; unknown is displayed separately from zero.
class SpeakingPart1TopicCard extends StatelessWidget {
  const SpeakingPart1TopicCard({
    super.key,
    required this.topic,
    required this.expanded,
    required this.onToggle,
    required this.onPractice,
    this.completion,
  });

  final SpeakingTopic topic;
  final bool expanded;
  final VoidCallback onToggle;
  final ValueChanged<int> onPractice;
  final SpeakingTopicCompletion? completion;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    final radius = BorderRadius.circular(AppRadius.card);
    return DecoratedBox(
      decoration: LearnHub.surface(context, radius: AppRadius.card),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: onToggle,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            topic.title,
                            style: text.titleMedium?.copyWith(
                              color: colors.onSurface,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpace.s8),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            child: Text(
                              '${topic.questions.length} câu',
                              style: text.labelMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      topic.titleVi,
                      style: text.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant),
                    ),
                    const SizedBox(height: AppSpace.s8),
                    SpeakingTopicProgressBars(
                      topic: topic,
                      completion: completion,
                      parts: const [SpeakingPart.part1],
                    ),
                    const SizedBox(height: AppSpace.s8),
                    Wrap(
                      spacing: AppSpace.s8,
                      runSpacing: AppSpace.s8,
                      children: [
                        ElevatedButton.icon(
                          onPressed: topic.questions.isEmpty
                              ? null
                              : () => onPractice(0),
                          icon: const Icon(Icons.play_arrow_rounded,
                              size: AppDimensions.iconExtraSmall),
                          label: Text(
                            'Luyện tập',
                            style: text.labelMedium?.copyWith(
                              color: colors.onPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: colors.primary,
                            foregroundColor: colors.onPrimary,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 10,
                                vertical: 7),
                            minimumSize: const Size(AppDimensions.touchTarget,
                                AppDimensions.buttonMinHeight),
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppRadius.button),
                            ),
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: onToggle,
                          icon: Icon(
                            expanded ? Icons.keyboard_arrow_up_rounded
                                : Icons.keyboard_arrow_down_rounded,
                            size: AppDimensions.iconSmall,
                          ),
                          label: Text(expanded ? 'Thu gọn' : 'Xem câu hỏi'),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: LearnHub.sky,
                            foregroundColor: LearnHub.ink,
                            side: const BorderSide(color: LearnHub.ink),
                            padding: const EdgeInsets.symmetric(horizontal: 10,
                                vertical: 7),
                            minimumSize: const Size(AppDimensions.touchTarget,
                                AppDimensions.buttonMinHeight),
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppRadius.button),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (expanded) ...[
              Divider(height: 1, color: colors.outlineVariant),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Text('Câu hỏi trong chủ đề', style: text.labelMedium),
              ),
              for (final entry in topic.questions.asMap().entries) ...[
                InkWell(
                  onTap: () => onPractice(entry.key),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 4),
                            child: Text('${entry.key + 1}',
                              style: text.labelMedium?.copyWith(
                                color: colors.onSurface,
                                fontWeight: FontWeight.bold,
                              )),
                          ),
                        ),
                        const SizedBox(width: AppSpace.s8),
                        Expanded(
                          child: Text(entry.value.questionText,
                              style: text.bodyMedium?.copyWith(
                                  color: colors.onSurface)),
                        ),
                        const SizedBox(width: 6),
                        Icon(Icons.chevron_right_rounded,
                            size: AppDimensions.iconExtraSmall,
                            color: colors.onSurfaceVariant),
                      ],
                    ),
                  ),
                ),
                if (entry.key + 1 < topic.questions.length)
                  Divider(height: 1, color: colors.outlineVariant),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
