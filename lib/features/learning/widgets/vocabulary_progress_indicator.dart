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
          // The dark track contrasts >=3:1 with both the primary fill and
          // the card surface. Light theme keeps the existing CEFR/IELTS bar.
          backgroundColor: AppColors.of(context).brightness == Brightness.dark
              ? const Color(0xFF627D91)
              : AppColors.of(context).outlineVariant,
          // Flutter progress range semantics require a numeric value.
          // The indicator derives it from value; keep human-readable counts
          // in the label without replacing the native percentage.
          semanticsLabel: 'Tiến độ từ vựng $label: $reviewed/$total từ đã học',
        ),
      );
}
