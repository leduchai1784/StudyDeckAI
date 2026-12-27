import 'package:flutter/material.dart';

import '../../../../app/theme.dart';
import '../models/writing_model.dart';

/// A zero-based, scaled horizontal bar chart with exact textual labels.
/// The values are illustrative exercise inputs, never usage statistics.
class WritingOriginalChart extends StatelessWidget {
  final WritingOriginalBarChart chart;

  const WritingOriginalChart({super.key, required this.chart});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Đề luyện tập do StudyDeck biên soạn · Số liệu minh họa'),
        const SizedBox(height: 8),
        Text(chart.title, style: text.titleSmall),
        const SizedBox(height: 4),
        Text('Scale: 0–${chart.maximum} ${chart.unit}',
            style: text.bodySmall),
        const SizedBox(height: 12),
        for (final point in chart.points)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Semantics(
              key: ValueKey('writing-chart-point-${point.label}'),
              label: '${point.label}: ${point.value} ${chart.unit}',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(child: Text(point.label)),
                      const SizedBox(width: 8),
                      Text('${point.value}', style: text.labelLarge),
                    ],
                  ),
                  const SizedBox(height: 3),
                  LayoutBuilder(
                    builder: (_, constraints) => Stack(
                      children: [
                        Container(
                          height: 12,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                        Container(
                          key: ValueKey('writing-chart-bar-${point.label}'),
                          width: constraints.maxWidth *
                              point.value / chart.maximum,
                          height: 12,
                          decoration: BoxDecoration(
                            color: colors.primary,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
