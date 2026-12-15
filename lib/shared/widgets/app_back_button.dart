import 'package:flutter/material.dart';
import '../../app/theme.dart';

/// Clean, borderless back button showing only the chevron icon,
/// synchronized across the StudyDeck AI application.
class AppBackButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final Color? color;
  final double iconSize;
  final String tooltip;
  final bool enabled;

  const AppBackButton({
    super.key,
    this.onPressed,
    this.color,
    this.iconSize = AppDimensions.navigationIcon,
    this.tooltip = 'Quay lại',
    this.enabled = true,
    // Kept for backward compatibility
    Color? backgroundColor,
    Color? borderColor,
    double? size,
    double? borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(
        AppIcons.back,
        size: iconSize,
      ),
      style: IconButton.styleFrom(
          foregroundColor: color ?? AppColors.of(context).onSurface,
          disabledForegroundColor: (color ?? AppColors.of(context).onSurface)
              .withValues(alpha: .38)),
      tooltip: tooltip,
      constraints: const BoxConstraints(
          minWidth: AppDimensions.touchTarget,
          minHeight: AppDimensions.touchTarget),
      padding: const EdgeInsets.all(AppSpace.s8),
      splashRadius: 22,
      onPressed:
          enabled ? onPressed ?? () => Navigator.maybePop(context) : null,
    );
  }
}
