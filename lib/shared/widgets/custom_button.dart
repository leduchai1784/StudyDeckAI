import 'package:flutter/material.dart';
import '../../app/theme.dart';

class CustomButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final bool secondary;
  final bool destructive;
  final IconData? icon;

  const CustomButton(
      {super.key,
      required this.label,
      required this.onPressed,
      this.loading = false,
      this.secondary = false,
      this.destructive = false,
      this.icon});

  @override
  Widget build(BuildContext context) {
    final child = Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          if (loading)
            const SizedBox.square(
                dimension: AppDimensions.iconSmall,
                child: CircularProgressIndicator(strokeWidth: 2))
          else if (icon != null)
            Icon(icon, size: AppDimensions.iconSmall),
          Text(label, textAlign: TextAlign.center),
        ]);
    final callback = loading ? null : onPressed;
    return Semantics(
        button: true,
        enabled: callback != null,
        liveRegion: loading,
        child: secondary || destructive
            ? OutlinedButton(
                onPressed: callback,
                style: destructive
                    ? OutlinedButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.error)
                    : null,
                child: child)
            : FilledButton(onPressed: callback, child: child));
  }
}
