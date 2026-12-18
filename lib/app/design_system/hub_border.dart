import 'package:flutter/material.dart';
import 'app_colors.dart';

/// Paint the offset outside the fill so a transparent Material stays readable.
class HubBorder extends RoundedRectangleBorder {
  const HubBorder({required super.side, required super.borderRadius});
  @override
  HubBorder copyWith({BorderSide? side, BorderRadiusGeometry? borderRadius}) =>
      HubBorder(
          side: side ?? this.side,
          borderRadius: borderRadius ?? this.borderRadius);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style != BorderStyle.none && side.width > 0) {
      final path = getOuterPath(rect, textDirection: textDirection);
      canvas.drawPath(
          Path.combine(
              PathOperation.difference, path.shift(const Offset(2, 3)), path),
          Paint()..color = AppColors.ink);
    }
    super.paint(canvas, rect, textDirection: textDirection);
  }
}
