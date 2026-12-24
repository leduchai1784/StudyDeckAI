import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../shared/widgets/stitch_bento_card.dart';
import 'package:flutter/material.dart';
import '../../../../app/theme.dart';
import 'writing_tests_list_screen.dart';
import 'writing_translation_hub_screen.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../ai_tutor/services/ai_gateway.dart';

class WritingHubScreen extends StatelessWidget {
  const WritingHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final pilot = AiGateway.writingPilotEnabled;
    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0,
        leading: const AppBackButton(),
        title: Text(
          'IELTS Writing Lab',
          style: Theme.of(context).textTheme.titleLarge!.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.of(context).onSurface,
              ),
        ),
      ),
      body: ResponsiveContent(
          child: SingleChildScrollView(
        padding: EdgeInsets.all(
            AppSpace.pagePadding(MediaQuery.sizeOf(context).width)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Section Title
            Text(
              'CHẾ ĐỘ LUYỆN TẬP',
              style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurfaceVariant,
                    letterSpacing: 0.8,
                  ),
            ),
            const SizedBox(height: AppSpace.s12),

            // Card 1: Luyện Viết IELTS
            _buildBentoCard(
              icon: Icons.edit_note_rounded,
              iconBgColor: AppColors.of(context).errorContainer,
              iconColor: AppColors.of(context).error,
              badgeText: 'TASK 1 & TASK 2',
              title: 'Luyện Viết IELTS',
              subtitle: pilot
                  ? 'Luyện đề Task 1 & 2. Thử chấm AI Task 2 nếu tài khoản được cấp quyền.'
                  : 'Luyện đề Task 1 & 2 trong ứng dụng. Chấm chữa bằng AI hiện chưa khả dụng.',
              footerInfo: pilot ? 'Task 2 · Pilot giới hạn' : 'AI chưa khả dụng',
              buttonLabel: 'Luyện viết',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (context) => const WritingTestsListScreen()),
                );
              },
            ),
            const SizedBox(height: 14),

            // Card 2: Luyện Dịch IELTS
            _buildBentoCard(
              icon: Icons.translate_rounded,
              iconBgColor: AppTheme.successContainer,
              iconColor: AppTheme.tintGreenText,
              badgeText: 'DỊCH VIỆT - ANH',
              title: 'Luyện Dịch IELTS',
              subtitle:
                  'Lộ trình 5 bước rèn tư duy câu và từ vựng học thuật từ câu đến bài hoàn chỉnh.',
              footerInfo: '51 Chủ đề • 1.700+ câu',
              buttonLabel: 'Luyện dịch',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (context) =>
                          const WritingTranslationHubScreen()),
                );
              },
            ),
          ],
        ),
      )),
    );
  }

  Widget _buildBentoCard({
    required IconData icon,
    required Color iconBgColor,
    required Color iconColor,
    required String badgeText,
    required String title,
    required String subtitle,
    required String footerInfo,
    required String buttonLabel,
    required VoidCallback onTap,
  }) {
    return StitchBentoCard(
      icon: icon,
      title: title,
      description: '$subtitle\n$footerInfo',
      iconBackgroundColor: iconBgColor,
      iconColor: iconColor,
      status: '$badgeText · $buttonLabel',
      showArrow: true,
      onTap: onTap,
    );
  }
}
