import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../app/theme.dart';
import '../../core/storage/user_scope.dart';
import 'confirm_sign_out.dart';
import 'studydeck_logo_header.dart';
import 'app_back_button.dart';

class SurveyProgressHeader extends StatelessWidget {
  final int currentStep;
  final int totalSteps;
  final VoidCallback? onBack;

  const SurveyProgressHeader({
    super.key,
    required this.currentStep,
    this.totalSteps = 4,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Top Row: Back button + Centered StudyDeck AI Badge
        Row(
          children: [
            AppBackButton(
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
            if (UserScope.instance.owner != null)
              IconButton(
                tooltip: 'Đăng xuất',
                icon: const Icon(Icons.logout),
                onPressed: () => confirmSignOut(context),
              )
            else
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
                    '• Bước $currentStep/$totalSteps',
                    style: Theme.of(context).textTheme.labelMedium!.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppTheme.brandPrimary,
                        ),
                  ),
                ),
                Text(
                  'Câu hỏi $currentStep trên $totalSteps',
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.brandPrimary,
                      ),
                ),
              ],
            )),
        const SizedBox(height: 10),

        // 4 Segmented Progress Pills Row
        Row(
          children: List.generate(totalSteps, (index) {
            final isFilled = index < currentStep;
            return Expanded(
              child: Container(
                height: 6,
                margin: EdgeInsets.only(right: index < totalSteps - 1 ? 6 : 0),
                decoration: BoxDecoration(
                  color:
                      isFilled ? AppTheme.brandPrimary : AppTheme.chipIndigoBg,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }
}
