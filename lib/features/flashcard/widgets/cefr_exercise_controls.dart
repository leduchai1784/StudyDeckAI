import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../shared/widgets/learn_hub.dart';

/// Display labels start with an uppercase letter without changing answer data.
String cefrDisplayInitial(String value, {required bool enabled}) {
  if (!enabled || value.isEmpty) return value;
  final first = value.characters.first;
  return first.toUpperCase() + value.substring(first.length);
}

/// Teal for editable typing slots and their translucent focused fill.
Color flashcardTypingInk(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? const Color(0xff5EEAD4)
        : const Color(0xff0F766E);

/// A button label should inherit the foreground resolved by the button's
/// actual enabled/disabled state, not a surface-specific TextTheme color.
TextStyle flashcardActionLabelStyle({bool small = false}) => TextStyle(
      fontSize: small ? 15 : 16,
      fontWeight: FontWeight.bold,
      height: small ? 1.25 : 1.5,
    );

/// Palette and states for actions used by CEFR exercise cards.
ButtonStyle cefrHubButtonStyle(
  BuildContext context, {
  Color tint = LearnHub.green,
  bool compact = false,
}) {
  final colors = AppColors.of(context);
  return ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(compact ? 48 : 0, 48)),
    padding: WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: compact ? 0 : 8, vertical: 8),
    ),
    backgroundColor: WidgetStateProperty.resolveWith((states) =>
        states.contains(WidgetState.disabled) ? colors.surface : tint),
    foregroundColor: WidgetStateProperty.resolveWith((states) =>
        states.contains(WidgetState.disabled)
            ? colors.onSurfaceVariant
            : LearnHub.ink),
    side: WidgetStateProperty.resolveWith((states) =>
        states.contains(WidgetState.disabled)
            ? BorderSide(color: colors.outlineVariant)
            : const BorderSide(color: LearnHub.ink, width: 2)),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button)),
    ),
    textStyle: WidgetStatePropertyAll(Theme.of(context).textTheme.titleSmall),
    overlayColor: WidgetStateProperty.resolveWith((states) => states.any({
          WidgetState.pressed,
          WidgetState.focused,
          WidgetState.hovered
        }.contains)
            ? LearnHub.ink.withValues(alpha: .10)
            : null),
    elevation: const WidgetStatePropertyAll(0),
  );
}

/// CEFR cards use the same aligned header on both faces.
class CefrExerciseHeader extends StatelessWidget {
  const CefrExerciseHeader({
    super.key,
    required this.enabled,
    required this.children,
  });

  final bool enabled;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => enabled
      ? Row(
          children: [
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: children[0],
              ),
            ),
            const SizedBox(width: AppSpace.s8),
            children[1],
          ],
        )
      : Wrap(
          runSpacing: AppSpace.s8,
          alignment: WrapAlignment.spaceBetween,
          children: children,
        );
}

class CefrSpeakerButton extends StatelessWidget {
  const CefrSpeakerButton({
    super.key,
    required this.onPressed,
    this.tooltip = 'Phát âm',
  });

  final VoidCallback onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) => IconButton(
        style: cefrHubButtonStyle(context, tint: LearnHub.sky, compact: true),
        icon:
            const Icon(Icons.volume_up_rounded, size: AppDimensions.iconMedium),
        constraints: const BoxConstraints.tightFor(width: 48, height: 48),
        onPressed: onPressed,
        tooltip: tooltip,
      );
}

class CefrHintButton extends StatelessWidget {
  const CefrHintButton({
    super.key,
    required this.active,
    required this.onPressed,
  });

  final bool active;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: 'Gợi ý',
        child: OutlinedButton(
          onPressed: onPressed,
          style:
              cefrHubButtonStyle(context, tint: LearnHub.gold, compact: true),
          child: Icon(
            active ? Icons.lightbulb_rounded : Icons.lightbulb_outline_rounded,
            size: AppDimensions.iconSmall,
          ),
        ),
      );
}
