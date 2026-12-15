import 'package:flutter/material.dart';
import '../../app/theme.dart';

class OnboardingProgressBar extends StatelessWidget {
  const OnboardingProgressBar(
      {super.key,
      required this.currentStep,
      required this.totalSteps,
      this.completedSteps})
      : assert(totalSteps > 0),
        assert(currentStep >= 0 && currentStep <= totalSteps);
  final int currentStep;
  final int totalSteps;

  /// One-based steps with valid, persisted answers. Null keeps legacy behavior.
  final Set<int>? completedSteps;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Tiến độ khảo sát',
        value: completedSteps == null
            ? 'Bước $currentStep trên $totalSteps'
            : 'Đã trả lời ${completedSteps!.where((step) => step > 0 && step <= totalSteps).length} trên $totalSteps câu hỏi. Bước $currentStep trên $totalSteps',
        child: Row(
            children: List.generate(
                totalSteps,
                (index) => Expanded(
                      child: AnimatedContainer(
                        key: ValueKey('survey-progress-step-${index + 1}'),
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 180),
                        height: 6,
                        margin: EdgeInsets.only(
                            right: index < totalSteps - 1 ? 6 : 0),
                        decoration: BoxDecoration(
                            color: (completedSteps?.contains(index + 1) ??
                                    (index < currentStep))
                                ? AppColors.of(context).primary
                                : AppColors.of(context).primaryContainer,
                            border: index + 1 == currentStep
                                ? Border.all(
                                    color: AppColors.of(context).primary)
                                : null,
                            borderRadius:
                                BorderRadius.circular(AppRadius.small)),
                      ),
                    ))),
      );
}
