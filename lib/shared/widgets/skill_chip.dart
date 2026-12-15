import 'package:flutter/material.dart';
import '../../app/theme.dart';

class SkillChip extends StatelessWidget {
  const SkillChip(
      {super.key,
      required this.area,
      required this.label,
      this.selected = false,
      this.onSelected});
  final LearningArea area;
  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;

  @override
  Widget build(BuildContext context) => FilterChip(
        label: Text(label),
        selected: selected,
        onSelected: onSelected,
        selectedColor: area.backgroundFor(context),
        checkmarkColor: area.foregroundFor(context),
        labelStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: selected
                ? area.foregroundFor(context)
                : AppColors.of(context).onSurface),
        side: BorderSide(
            color: selected
                ? area.foregroundFor(context)
                : AppColors.of(context).outlineVariant),
        materialTapTargetSize: MaterialTapTargetSize.padded,
      );
}
