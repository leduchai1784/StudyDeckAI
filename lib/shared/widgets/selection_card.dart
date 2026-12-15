import 'package:flutter/material.dart';
import '../../app/theme.dart';
import 'app_icon_badge.dart';

/// A controlled choice: selection and persistence belong to its caller.
class SelectionCard extends StatelessWidget {
  const SelectionCard(
      {super.key,
      required this.title,
      required this.icon,
      required this.selected,
      required this.onPressed,
      this.subtitle,
      this.iconLabel,
      this.area,
      this.multiple = false});
  final String title;
  final String? subtitle;
  final String? iconLabel;
  final IconData icon;
  final bool selected;
  final bool multiple;
  final LearningArea? area;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final type = Theme.of(context).textTheme;
    final accent = area?.foregroundFor(context) ?? colors.primary;
    final tint = area?.backgroundFor(context) ?? colors.primaryContainer;
    return Semantics(
      selected: selected,
      enabled: onPressed != null,
      inMutuallyExclusiveGroup: !multiple,
      button: true,
      child: Material(
        animationDuration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        color: selected ? tint : colors.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
            side: BorderSide(
                color: selected ? accent : colors.outlineVariant,
                width: selected ? 1.5 : 1)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 72),
            child: Padding(
                padding: const EdgeInsets.all(AppSpace.s12),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      AppIconBadge(
                          icon: icon,
                          label: iconLabel,
                          foreground: accent,
                          background: tint),
                      const SizedBox(width: AppSpace.s12),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(title, style: type.titleSmall),
                            if (subtitle != null) ...[
                              const SizedBox(height: AppSpace.s4),
                              Text(subtitle!, style: type.bodySmall)
                            ],
                          ])),
                      const SizedBox(width: AppSpace.s12),
                      ExcludeSemantics(
                          child: Icon(
                              multiple
                                  ? (selected
                                      ? Icons.check_box
                                      : Icons.check_box_outline_blank)
                                  : (selected
                                      ? Icons.radio_button_checked
                                      : Icons.radio_button_off),
                              size: AppDimensions.iconSmall,
                              color:
                                  selected ? accent : colors.onSurfaceVariant)),
                    ])),
          ),
        ),
      ),
    );
  }
}
