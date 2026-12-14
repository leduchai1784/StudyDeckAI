import 'package:flutter/material.dart';
import 'breakpoints.dart';
import '../../app/theme.dart';

/// The same page-width rule used by LearningPage, for retained legacy Scaffolds.
/// This bounds layout; it does not scale text, icons or the viewport.
class ResponsiveContent extends StatelessWidget {
  const ResponsiveContent(
      {super.key, required this.child, this.reading = false});
  final Widget child;
  final bool reading;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
                maxWidth: reading ? AppSpace.readingWidth : AppSpace.pageWidth),
            child: SizedBox(width: double.infinity, child: child),
          ),
        ),
      );
}

class ResponsiveBuilder extends StatelessWidget {
  final Widget Function(BuildContext context) mobile;
  final Widget Function(BuildContext context)? tablet;
  final Widget Function(BuildContext context) desktop;

  const ResponsiveBuilder({
    super.key,
    required this.mobile,
    this.tablet,
    required this.desktop,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < Breakpoints.mobileMax) {
          return mobile(context);
        } else if (constraints.maxWidth < Breakpoints.tabletMax) {
          return (tablet ?? desktop)(context);
        } else {
          return desktop(context);
        }
      },
    );
  }
}
