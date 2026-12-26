import 'package:flutter/material.dart';

import '../../../app/theme.dart';

/// Paint-only helpers. Never change a deck's persisted accent.
Color deckTint(Color accent, Color surface, double opacity) =>
    Color.alphaBlend(accent.withValues(alpha: opacity), surface);

double _ratio(Color a, Color b) {
  final first = a.computeLuminance();
  final second = b.computeLuminance();
  return first >= second
      ? (first + .05) / (second + .05)
      : (second + .05) / (first + .05);
}

/// Preserve the accent when legible; otherwise keep it in the tint and use
/// a readable mark or text on the actual, composited background.
Color readableDeckForeground(Color accent, Color background,
    {double minimum = 4.5}) {
  final opaque = Color.alphaBlend(accent, background);
  if (_ratio(opaque, background) >= minimum) return opaque;
  if (_ratio(AppColors.ink, background) >= minimum) return AppColors.ink;
  return _ratio(Colors.black, background) >= _ratio(Colors.white, background)
      ? Colors.black
      : Colors.white;
}
