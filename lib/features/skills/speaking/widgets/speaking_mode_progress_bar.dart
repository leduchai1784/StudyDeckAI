import 'package:flutter/material.dart';

import '../../../../app/theme.dart';
import '../../../../shared/widgets/learn_hub.dart';

/// Completion-only, matching the stable progress footprint in Part 1/2/3.
class SpeakingModeProgressBar extends StatelessWidget {
  const SpeakingModeProgressBar({
    super.key,
    required this.label,
    required this.completed,
    required this.total,
  });

  final String label;
  final int? completed;
  final int total;

  @override
  Widget build(BuildContext context) {
    if (total <= 0) return const SizedBox.shrink();
    final colors = AppColors.of(context);
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(
        color: colors.onSurfaceVariant);
    final count = completed;
    final measured = count != null && count >= 0 && count <= total
        ? count
        : null;
    return Semantics(
      container: true,
      label: label,
      value: measured == null ? 'Chưa xác định' : '$measured trên $total',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(child: Text(label, style: style)),
              const SizedBox(width: AppSpace.s8),
              Text(measured == null ? '—/$total' : '$measured/$total',
                  style: style?.copyWith(fontWeight: FontWeight.w600)),
            ]),
            const SizedBox(height: 4),
            if (measured == null)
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
                  minHeight: 6,
                  value: measured / total,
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
