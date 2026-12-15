import 'package:flutter/material.dart';
import '../../app/theme.dart';

class StitchBentoCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final Color iconBackgroundColor;
  final Color iconColor;
  final bool showArrow;
  final VoidCallback? onTap;
  final String? status;
  final EdgeInsetsGeometry margin;
  final bool showSurface;

  const StitchBentoCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.iconBackgroundColor,
    required this.iconColor,
    this.showArrow = false,
    this.onTap,
    this.status,
    this.margin = const EdgeInsets.only(bottom: AppSpace.s12),
    this.showSurface = true,
  });

  @override
  Widget build(BuildContext context) {
    final childContent = Padding(
      padding: showSurface
          ? const EdgeInsets.all(AppDimensions.cardPadding)
          : const EdgeInsets.symmetric(vertical: AppSpace.s12),
      child: Row(
        children: [
          Container(
            width: showSurface
                ? AppDimensions.iconContainerLarge
                : AppDimensions.iconContainerMedium,
            height: showSurface
                ? AppDimensions.iconContainerLarge
                : AppDimensions.iconContainerMedium,
            decoration: BoxDecoration(
              color: iconBackgroundColor,
              borderRadius: BorderRadius.circular(AppRadius.small),
            ),
            child: Icon(icon, color: iconColor, size: AppDimensions.iconMedium),
          ),
          const SizedBox(width: AppSpace.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpace.s4),
                Text(
                  description,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                if (status != null) ...[
                  const SizedBox(height: AppSpace.s8),
                  Text(status!, style: Theme.of(context).textTheme.labelMedium),
                ],
              ],
            ),
          ),
          if (showArrow)
            Icon(
              Icons.arrow_forward_ios,
              size: AppDimensions.iconExtraSmall,
              color: AppColors.of(context).onSurfaceVariant,
            ),
        ],
      ),
    );

    return Semantics(
        button: onTap != null,
        container: true,
        child: Container(
          margin: margin,
          decoration: showSurface
              ? BoxDecoration(
                  color: AppColors.of(context).surface,
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  border:
                      Border.all(color: AppColors.of(context).outlineVariant),
                )
              : null,
          child: onTap != null
              ? Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    onTap: onTap,
                    child: childContent,
                  ),
                )
              : childContent,
        ));
  }
}
