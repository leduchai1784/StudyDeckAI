import 'package:flutter/material.dart';
import '../../app/theme.dart';

/// Shared leading icon treatment for onboarding and consent screens.
class AppIconBadge extends StatelessWidget {
  const AppIconBadge(
      {super.key,
      required this.icon,
      this.label,
      this.foreground,
      this.background});
  final IconData icon;
  final String? label;
  final Color? foreground, background;
  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final accent = foreground ?? colors.primary;
    return ExcludeSemantics(
        child: Container(
      width: AppDimensions.iconContainerLarge,
      height: AppDimensions.iconContainerLarge,
      alignment: Alignment.center,
      decoration: BoxDecoration(
          color: background ?? colors.primaryContainer,
          border: Border.all(color: colors.onSurface, width: 1.6),
          borderRadius: BorderRadius.circular(AppRadius.input)),
      child: label == null
          ? Icon(icon, color: accent, size: AppDimensions.iconMedium)
          : Text(label!,
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .labelMedium
                  ?.copyWith(color: accent)),
    ));
  }
}
