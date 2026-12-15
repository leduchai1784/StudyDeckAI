import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../shared/widgets/stitch_bento_card.dart';
import 'package:flutter/material.dart';
import '../../../../app/theme.dart';
import 'speaking_shadowing_library_screen.dart';
import 'speaking_part1_compulsory_screen.dart';
import 'speaking_part1_topics_screen.dart';
import 'speaking_part2_3_screen.dart';
import 'speaking_roulette_screen.dart';
import 'speaking_practice_screen.dart';
import '../data/speaking_mock_data.dart';
import '../../../../shared/widgets/app_back_button.dart';

class SpeakingHubScreen extends StatelessWidget {
  const SpeakingHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0,
        leading: const AppBackButton(),
        title: Text(
          'IELTS Speaking Lab',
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
            // 1. Section Title: Kho Đề Thi IELTS
            Text(
              'KHO ĐỀ THI IELTS (3 PHẦN THI)',
              style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurfaceVariant,
                    letterSpacing: 0.8,
                  ),
            ),
            const SizedBox(height: AppSpace.s12),

            // 1. Part 1 Bắt Buộc Tile
            _buildActionTile(
              icon: Icons.push_pin_rounded,
              iconBgColor: AppTheme.tintAmberBg,
              iconColor: AppTheme.tintAmberText,
              title: 'Part 1: Bắt Buộc',
              subtitle: 'Where you live & Work/Study (21 câu)',
              tagText: '2 đề',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (context) =>
                          const SpeakingPart1CompulsoryScreen()),
                );
              },
            ),
            const SizedBox(height: AppSpace.s12),

            // 2. Part 2 Chủ Đề Tile
            _buildActionTile(
              icon: Icons.record_voice_over_rounded,
              iconBgColor: AppTheme.tintIndigoBg,
              iconColor: const Color(0xFF2563EB),
              title: 'Part 2: Dự Đoán',
              subtitle: 'Chủ đề thi thật mới nhất (196 câu)',
              tagText: '44 đề',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (context) => const SpeakingPart1TopicsScreen()),
                );
              },
            ),
            const SizedBox(height: AppSpace.s12),

            // 3. Part 3 Tile
            _buildActionTile(
              icon: Icons.timer_outlined,
              iconBgColor: const Color(0xFFEDE9FE),
              iconColor: AppTheme.tintPurpleText,
              title: 'Part 3: Thảo Luận',
              subtitle: 'Cue Card 2 phút & câu hỏi thảo luận',
              tagText: '66 đề',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (context) => const SpeakingPart23Screen()),
                );
              },
            ),
            const SizedBox(height: AppSpace.s24),

            // 2. Section Title: Chế độ luyện tập
            Text(
              'CHẾ ĐỘ LUYỆN TẬP',
              style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurfaceVariant,
                    letterSpacing: 0.8,
                  ),
            ),
            const SizedBox(height: AppSpace.s12),

            // Action Tiles List
            _buildActionTile(
              icon: Icons.casino_rounded,
              iconBgColor: AppColors.of(context).primaryContainer,
              iconColor: AppColors.of(context).primary,
              title: 'Vòng Quay Bốc Bài',
              subtitle: 'Rút thẻ ngẫu nhiên, phản xạ tức thì',
              tagText: 'Phản xạ',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (context) => const SpeakingRouletteScreen()),
                );
              },
            ),
            const SizedBox(height: AppSpace.s12),

            _buildActionTile(
              icon: Icons.psychology_rounded,
              iconBgColor: const Color(0xFFECFDF5),
              iconColor: AppTheme.tintGreenText,
              title: 'Giám Khảo AI',
              subtitle: 'Phỏng vấn 1-1 và chấm 4 tiêu chí',
              tagText: 'Chấm thi',
              onTap: () {
                final sampleTopic = SpeakingMockData.forecastTopics.first;
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => SpeakingPracticeScreen(
                      topic: sampleTopic,
                      initialQuestionIndex: 0,
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: AppSpace.s12),

            _buildActionTile(
              icon: Icons.graphic_eq_rounded,
              iconBgColor: AppTheme.tintAmberBg,
              iconColor: AppTheme.tintAmberText,
              title: 'Luyện Shadowing',
              subtitle: 'Nhại giọng theo audio người bản xứ',
              tagText: 'Ngữ điệu',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (context) =>
                          const SpeakingShadowingLibraryScreen()),
                );
              },
            ),
            const SizedBox(height: 36),
          ],
        ),
      )),
    );
  }

  Widget _buildActionTile({
    required IconData icon,
    required Color iconBgColor,
    required Color iconColor,
    required String title,
    required String subtitle,
    required String tagText,
    required VoidCallback onTap,
  }) {
    return StitchBentoCard(
      icon: icon,
      title: title,
      description: subtitle,
      iconBackgroundColor: iconBgColor,
      iconColor: iconColor,
      status: tagText,
      showArrow: true,
      onTap: onTap,
    );
  }
}
