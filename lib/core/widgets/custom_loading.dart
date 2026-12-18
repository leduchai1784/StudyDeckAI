import 'package:flutter/material.dart';

class CustomLoading extends StatelessWidget {
  const CustomLoading({
    super.key,
    this.strokeWidth = 3,
    this.color,
    this.valueColor,
    this.semanticsLabel = 'Đang tải',
  });

  final double strokeWidth;
  final Color? color;
  final Animation<Color?>? valueColor;
  final String semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox.square(
        dimension: 32,
        child: CircularProgressIndicator(
          strokeWidth: strokeWidth,
          color: color,
          valueColor: valueColor,
          semanticsLabel: semanticsLabel,
        ),
      ),
    );
  }
}
