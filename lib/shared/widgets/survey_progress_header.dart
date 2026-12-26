import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../app/theme.dart';
import 'studydeck_logo_header.dart';
import 'app_back_button.dart';
import 'onboarding_progress_bar.dart';

class SurveyProgressHeader extends StatelessWidget {
  final int currentStep;
  final int totalSteps;
  final VoidCallback? onBack;
  final bool backEnabled;
  final Set<int>? completedSteps;
  final String? label;
  final VoidCallback? onSkipSurvey;

  const SurveyProgressHeader({
    super.key,
    required this.currentStep,
    this.totalSteps = 4,
    this.onBack,
    this.backEnabled = true,
    this.completedSteps,
    this.label,
    this.onSkipSurvey,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Top Row: Back button + Centered StudyDeck AI Badge
        Row(
          children: [
            AppBackButton(
              enabled: backEnabled,
              onPressed: onBack ??
                  () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go('/onboarding');
                    }
                  },
            ),
            const Expanded(
              child: Center(
                child: StudyDeckHeaderBadge(),
              ),
            ),
            const SizedBox(width: 48),
          ],
        ),
        const SizedBox(height: AppSpace.s8),

        // Step Label & Percentage Row
        SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.chipIndigoBg,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'Bước $currentStep/$totalSteps',
                    style: Theme.of(context).textTheme.labelMedium!.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppTheme.brandPrimary,
                        ),
                  ),
                ),
                if (onSkipSurvey != null)
                  TextButton(
                    onPressed: onSkipSurvey,
                    child: const Text('Bỏ qua khảo sát'),
                  )
                else
                  Text(
                    'Câu hỏi $currentStep trên $totalSteps',
                    style: Theme.of(context).textTheme.labelMedium!.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppColors.of(context).primary,
                        ),
                  ),
              ],
            )),
        const SizedBox(height: 10),

        OnboardingProgressBar(
            currentStep: currentStep,
            totalSteps: totalSteps,
            completedSteps: completedSteps),
      ],
    );
  }
}
