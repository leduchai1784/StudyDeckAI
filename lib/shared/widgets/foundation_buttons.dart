import '../../core/widgets/custom_loading.dart';
import 'package:flutter/material.dart';
import '../../app/theme.dart';

class PrimaryButton extends StatelessWidget {
  const PrimaryButton(
      {super.key,
      required this.label,
      required this.onPressed,
      this.loading = false,
      this.icon});
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => _ActionButton(
      label: label, onPressed: onPressed, loading: loading, icon: icon);
}

class SecondaryButton extends StatelessWidget {
  const SecondaryButton(
      {super.key,
      required this.label,
      required this.onPressed,
      this.loading = false,
      this.icon,
      this.destructive = false});
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;
  final bool destructive;

  @override
  Widget build(BuildContext context) => _ActionButton(
      label: label,
      onPressed: onPressed,
      loading: loading,
      icon: icon,
      outlined: true,
      destructive: destructive);
}

class _ActionButton extends StatelessWidget {
  const _ActionButton(
      {required this.label,
      required this.onPressed,
      required this.loading,
      this.icon,
      this.outlined = false,
      this.destructive = false});
  final String label;
  final VoidCallback? onPressed;
  final bool loading, outlined, destructive;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final child = Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.s8,
      children: [
        if (loading)
          Semantics(
            liveRegion: true,
            child: SizedBox.square(
              dimension: AppDimensions.iconSmall,
              child: CustomLoading(
                strokeWidth: 2,
                color: colors.onSurfaceVariant,
                semanticsLabel: '$label. Đang tải',
              ),
            ),
          )
        else if (icon != null)
          Icon(icon, size: AppDimensions.iconSmall),
        if (!loading) Text(label, textAlign: TextAlign.center),
      ],
    );
    // Material buttons already expose a native button container, label,
    // enabled state and action. An outer button role creates a second inert
    // accessibility action on Web and duplicate focus for assistive tools.
    return outlined
        ? OutlinedButton(
            onPressed: loading ? null : onPressed,
            style: destructive
                ? OutlinedButton.styleFrom(
                    backgroundColor: colors.errorContainer,
                    foregroundColor: colors.onErrorContainer,
                    disabledBackgroundColor: colors.surfaceContainerHighest,
                    disabledForegroundColor: colors.onSurfaceVariant)
                : null,
            child: child)
        : FilledButton(onPressed: loading ? null : onPressed, child: child);
  }
}

/// Presentation only: OAuth remains owned by the existing authentication service.
class GoogleSignInButton extends StatelessWidget {
  const GoogleSignInButton(
      {super.key,
      required this.onPressed,
      this.loading = false,
      this.emphasized = false});
  final VoidCallback? onPressed;
  final bool loading;
  final bool emphasized;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: loading,
        child: OutlinedButton.icon(
          onPressed: loading ? null : onPressed,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(double.infinity, 56),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.button)),
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s12, vertical: AppSpacing.s12),
            backgroundColor:
                emphasized ? AppColors.green : AppColors.of(context).surface,
            foregroundColor:
                emphasized ? AppColors.ink : AppColors.of(context).onSurface,
            side: emphasized
                ? const BorderSide(color: AppColors.ink, width: 2)
                : null,
          ),
          icon: loading
              ? const SizedBox.square(
                  dimension: AppDimensions.iconSmall,
                  child: CustomLoading(strokeWidth: 2))
              : Image.asset('assets/icons/google_g.png',
                  width: AppDimensions.iconSmall,
                  height: AppDimensions.iconSmall),
          label: loading
              ? const SizedBox.shrink()
              : const Text('Tiếp tục với Google'),
        ),
      );
}
