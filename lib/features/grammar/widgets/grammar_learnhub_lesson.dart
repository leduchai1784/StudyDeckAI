import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../shared/widgets/learn_hub.dart';

class GrammarLessonHeader extends StatelessWidget {
  const GrammarLessonHeader(
      {super.key, required this.title, required this.subtitle});
  final String title, subtitle;

  @override
  Widget build(BuildContext context) => HubTile(
        icon: Icons.menu_book_rounded,
        title: title,
        description: subtitle,
        tint: LearnHub.mint,
        prominent: true,
        stacked: MediaQuery.textScalerOf(context).scale(16) >= 24,
      );
}

/// A reading block for theory, examples or a practice prompt.
class GrammarLessonSection extends StatelessWidget {
  const GrammarLessonSection(
      {super.key, required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(AppSpace.s16),
        decoration: LearnHub.surface(context),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Semantics(
              header: true,
              child:
                  Text(title, style: Theme.of(context).textTheme.titleSmall)),
          const SizedBox(height: AppSpace.s12),
          child,
        ]),
      );
}
