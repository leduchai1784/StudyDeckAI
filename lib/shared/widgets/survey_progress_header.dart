import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../app/theme.dart';
import '../../core/storage/user_scope.dart';
import 'confirm_sign_out.dart';
import 'app_back_button.dart';
import 'onboarding_progress_bar.dart';

class SurveyProgressHeader extends StatelessWidget {
  const SurveyProgressHeader(
      {super.key,
      required this.currentStep,
      this.totalSteps = 4,
      this.onBack,
      this.completedSteps,
      this.label});
  final int currentStep, totalSteps;
  final VoidCallback? onBack;
  final String? label;
  final Set<int>? completedSteps;

  @override
  Widget build(BuildContext context) => Row(children: [
        AppBackButton(
            onPressed: onBack ??
                () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/onboarding');
                  }
                }),
        const SizedBox(width: AppSpace.s8),
        Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
              Row(children: [
                Expanded(
                    child: Text('Thiết lập lộ trình',
                        style: Theme.of(context).textTheme.bodySmall)),
                const SizedBox(width: AppSpace.s8),
                Text('Bước $currentStep/$totalSteps',
                    style: Theme.of(context).textTheme.labelSmall),
              ]),
              const SizedBox(height: AppSpace.s4),
              OnboardingProgressBar(
                  currentStep: currentStep,
                  totalSteps: totalSteps,
                  completedSteps: completedSteps),
            ])),
        if (UserScope.instance.owner != null)
          IconButton(
              tooltip: 'Đăng xuất',
              icon: const Icon(Icons.logout),
              onPressed: () => confirmSignOut(context)),
      ]);
}
