import 'package:flutter/material.dart';
import '../../app/theme.dart';

class StudyDeckHeaderBadge extends StatelessWidget {
  final double iconSize;

  const StudyDeckHeaderBadge({
    super.key,
    this.iconSize = AppDimensions.logo,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(
          'assets/icons/app_logo.png',
          filterQuality: FilterQuality.high,
          height: iconSize,
          width: iconSize,
          errorBuilder: (context, error, stackTrace) => Container(
            width: iconSize,
            height: iconSize,
            decoration: BoxDecoration(
              color: AppColors.of(context).primary,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(Icons.style,
                color: AppColors.of(context).onPrimary,
                size: AppDimensions.iconExtraSmall),
          ),
        ),
        const SizedBox(width: AppSpace.s8),
        Flexible(
            child: Text(
          'StudyDeck',
          style: Theme.of(context).textTheme.titleLarge!.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.of(context).onSurface,
                letterSpacing: -0.5,
              ),
        )),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: AppColors.gold,
            border: Border.all(color: AppColors.ink),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            'AI',
            style: Theme.of(context).textTheme.labelMedium!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.text,
                ),
          ),
        ),
      ],
    );
  }
}

class StudyDeckLogoHeader extends StatelessWidget {
  final double? height;
  final double? width;
  final bool showSubtitle;

  const StudyDeckLogoHeader({
    super.key,
    this.height,
    this.width,
    this.showSubtitle = true,
  });

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/images/app_logo_full.png',
      filterQuality: FilterQuality.high,
      height: height,
      width: width,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) {
        // Onboarding intentionally gives the real logo a light backing.
        // If that asset is unavailable, pair the fallback with a surface
        // from the active theme rather than that fixed backing.
        return Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: AppColors.backgroundOf(context),
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
          child: const StudyDeckHeaderBadge(),
        );
      },
    );
  }
}
