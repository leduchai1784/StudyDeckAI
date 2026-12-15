import 'package:flutter/material.dart';
import 'foundation_buttons.dart';

/// Legacy call sites delegate to the shared design-system buttons.
class CustomButton extends StatelessWidget {
  const CustomButton(
      {super.key,
      required this.label,
      required this.onPressed,
      this.loading = false,
      this.secondary = false,
      this.destructive = false,
      this.icon});
  final String label;
  final VoidCallback? onPressed;
  final bool loading, secondary, destructive;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => secondary || destructive
      ? SecondaryButton(
          label: label,
          onPressed: onPressed,
          loading: loading,
          icon: icon,
          destructive: destructive)
      : PrimaryButton(
          label: label, onPressed: onPressed, loading: loading, icon: icon);
}
