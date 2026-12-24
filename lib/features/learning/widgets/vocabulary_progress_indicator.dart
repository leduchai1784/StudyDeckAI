import 'package:flutter/material.dart';

import '../../../app/theme.dart';

/// Progress from the intersection of reviewed card IDs and the current deck.
/// Loading, unavailable progress and preview-only content omit this widget.
class VocabularyProgressIndicator extends StatelessWidget {
  const VocabularyProgressIndicator({
    super.key,
    required this.reviewed,
    required this.total,
    required this.label,
  })  : assert(total > 0),
        assert(reviewed >= 0 && reviewed <= total);

  final int reviewed;
  final int total;
  final String label;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
          value: reviewed / total,
          minHeight: 6,
          color: AppColors.of(context).primary,
          backgroundColor: AppColors.of(context).outlineVariant,
          semanticsLabel: 'Tiến độ từ vựng $label',
          semanticsValue: '$reviewed/$total từ đã học',
        ),
      );
}
