import 'package:flutter/material.dart';

import '../../app/theme.dart';
import 'foundation_buttons.dart';

/// A consistent, compact action area for questions and survey completion.
class SurveyActionFooter extends StatelessWidget {
  const SurveyActionFooter({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) => Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SafeArea(
          top: false,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: AppSpace.readingWidth),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                    maxHeight: ((MediaQuery.sizeOf(context).height -
                                MediaQuery.viewInsetsOf(context).bottom -
                                MediaQuery.paddingOf(context).vertical) *
                            .55)
                        .clamp(96.0, double.infinity)),
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                      AppSpace.pagePadding(MediaQuery.sizeOf(context).width),
                      AppSpace.s16,
                      AppSpace.pagePadding(MediaQuery.sizeOf(context).width),
                      AppSpace.s12),
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: PrimaryButton(
                              label: label,
                              loading: loading,
                              onPressed: onPressed),
                        ),
                      ]),
                ),
              ),
            ),
          ),
        ),
      );
}
