import 'package:flutter/material.dart';

import '../../../../app/theme.dart';
import '../../../../shared/widgets/learn_hub.dart';
import '../models/speaking_model.dart';
import '../services/speaking_completion_store.dart';

/// Same reserved row/track footprint for verified zero, measured completion
/// and unavailable source/owner data; never substitutes zero for unknown.
class SpeakingTopicProgressBars extends StatelessWidget {
  const SpeakingTopicProgressBars({
    super.key,
    required this.topic,
    required this.completion,
    this.parts = SpeakingPart.values,
  });

  final SpeakingTopic topic;
  final SpeakingTopicCompletion? completion;
  final List<SpeakingPart> parts;

  @override
  Widget build(BuildContext context) {
    final actualParts = [
      for (final part in parts)
        if (topic.questions.any((question) => question.part == part)) part,
    ];
    if (actualParts.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < actualParts.length; index++) ...[
          if (index > 0) const SizedBox(height: AppSpace.s8),
          _SpeakingProgressLine(
            key: ValueKey('speaking-topic-progress-${topic.id}-${actualParts[index].name}'),
            part: actualParts[index],
            total: topic.questions
                .where((question) => question.part == actualParts[index])
                .length,
            coverage: completion?.byPart[actualParts[index]],
          ),
        ],
      ],
    );
  }
}

class _SpeakingProgressLine extends StatelessWidget {
  const _SpeakingProgressLine({
    super.key,
    required this.part,
    required this.total,
    required this.coverage,
  });
  final SpeakingPart part;
  final int total;
  final SpeakingCompletionCoverage? coverage;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(
        color: colors.onSurfaceVariant);
    final measured = coverage;
    final completed = measured != null && measured.total == total &&
        measured.completed >= 0 && measured.completed <= total
        ? measured.completed
        : null;
    final label = switch (part) {
      SpeakingPart.part1 => 'Đã xác nhận',
      SpeakingPart.part2 => 'Cue Card',
      SpeakingPart.part3 => 'Part 3',
    };
    final value = completed == null ? '—/$total' : '$completed/$total';
    return Semantics(
      container: true,
      label: 'Tiến độ câu trả lời đã xác nhận ${part.label}',
      value: completed == null
          ? 'Chưa xác định'
          : '$completed trên $total câu',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(label, style: style)),
                const SizedBox(width: AppSpace.s8),
                Text(value, style: style?.copyWith(fontWeight: FontWeight.w600)),
              ],
            ),
            const SizedBox(height: 4),
            if (completed == null)
              Container(
                height: 6,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(4),
                ),
              )
            else
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: completed / total,
                  minHeight: 6,
                  color: colors.brightness == Brightness.dark
                      ? LearnHub.green
                      : AppTheme.tintGreenText,
                  backgroundColor: colors.surfaceContainerHighest,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
