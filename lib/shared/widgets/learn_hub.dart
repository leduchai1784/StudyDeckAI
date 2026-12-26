import 'package:flutter/material.dart';
import '../../app/theme.dart';

abstract final class LearnHub {
  static const ink = AppColors.ink;
  static const green = AppColors.green;
  static const mint = AppColors.mint;
  static const sky = AppColors.sky;
  static const peach = AppColors.peach;
  static const gold = AppColors.gold;
  static BoxDecoration surface(BuildContext context,
      {Color? color, double radius = 16, double depth = 3}) {
    final colors = AppColors.of(context);
    final dark = colors.brightness == Brightness.dark;
    return BoxDecoration(
        color: color ?? colors.surface,
        border: Border.all(
            color: dark && color == null ? colors.outline : ink, width: 2),
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          if (depth > 0)
            BoxShadow(
                color: dark ? Colors.black : ink, offset: Offset(depth, depth))
        ]);
  }
}

class HubAction extends StatelessWidget {
  const HubAction(
    this.label, {
    super.key,
    required this.onPressed,
    this.secondary = false,
  });
  final String label;
  final VoidCallback onPressed;
  final bool secondary;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: LearnHub.surface(
          context,
          radius: AppRadius.button,
          color: secondary ? LearnHub.sky : LearnHub.green,
        ),
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.transparent,
            side: BorderSide.none,
            foregroundColor: LearnHub.ink,
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button)),
            textStyle: Theme.of(context).textTheme.titleSmall,
          ),
          onPressed: onPressed,
          icon: Icon(
            secondary ? Icons.grid_view_rounded : Icons.arrow_forward_rounded,
          ),
          label: Text(label, textAlign: TextAlign.center),
        ),
      );
}

class HubTile extends StatelessWidget {
  const HubTile({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.tint,
    this.onTap,
    this.stacked = false,
    this.badgeLabel,
    this.prominent = false,
    this.footer,
    this.descriptionLayoutSamples = const [],
  });
  final bool stacked;
  final String? badgeLabel;
  final bool prominent;
  final Widget? footer;
  /// Optional status samples used only to reserve text layout across updates.
  /// They are never painted or exposed to accessibility.
  final List<String> descriptionLayoutSamples;
  final IconData icon;
  final String title, description;
  final Color tint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final badgeSize = prominent ? 54.0 : 40.0;
    final badge = Container(
      width: badgeSize,
      height: badgeSize,
      decoration: LearnHub.surface(
        context,
        color: tint,
        radius: 11,
        depth: 0,
      ),
      child: badgeLabel == null
          ? Icon(icon, color: LearnHub.ink, size: 22)
          : Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Text(badgeLabel!,
                      style: text.titleSmall?.copyWith(
                          color: LearnHub.ink,
                          fontSize: prominent ? 20 : null)),
                ),
              ),
            ),
    );
    final descriptionStyle = prominent
        ? text.bodySmall?.copyWith(fontSize: 14)
        : text.bodySmall;
    final descriptionText = Text(description, style: descriptionStyle);
    final stableDescription = descriptionLayoutSamples.isEmpty
        ? descriptionText
        : LayoutBuilder(builder: (context, constraints) {
            if (!constraints.hasBoundedWidth) return descriptionText;
            final defaults = DefaultTextStyle.of(context);
            var style = defaults.style.merge(descriptionStyle);
            if (MediaQuery.boldTextOf(context)) {
              style = style.merge(const TextStyle(fontWeight: FontWeight.bold));
            }
            final painter = TextPainter(
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
              locale: Localizations.maybeLocaleOf(context),
              textHeightBehavior: defaults.textHeightBehavior,
              textWidthBasis: defaults.textWidthBasis,
            );
            var height = 0.0;
            for (final sample in descriptionLayoutSamples) {
              painter.text = TextSpan(text: sample, style: style);
              painter.layout(maxWidth: constraints.maxWidth);
              if (painter.height > height) height = painter.height;
            }
            painter.dispose();
            return ConstrainedBox(
              constraints: BoxConstraints(minHeight: height),
              child: descriptionText,
            );
          });
    final labels = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: prominent
                ? text.titleSmall?.copyWith(fontSize: 18)
                : text.titleSmall),
        const SizedBox(height: 4),
        stableDescription,
      ],
    );
    final arrow = Icon(Icons.chevron_right_rounded,
        color: AppColors.of(context).onSurface, size: prominent ? 26.0 : null);
    final tile = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    badge,
                    const Spacer(),
                    if (onTap != null) arrow
                  ]),
                  const SizedBox(height: 8),
                  labels,
                ],
              )
            : Row(children: [
                badge,
                const SizedBox(width: 12),
                Expanded(child: labels),
                if (onTap != null) arrow
              ]),
      ),
    );
    return DecoratedBox(
      decoration: LearnHub.surface(context),
      child: Material(
        color: Colors.transparent,
        child: footer == null
            ? tile
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  tile,
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: footer!,
                  ),
                ],
              ),
      ),
    );
  }
}
