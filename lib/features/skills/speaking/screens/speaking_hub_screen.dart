import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../shared/widgets/stitch_bento_card.dart';
import '../../../../shared/widgets/learn_hub.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/theme.dart';
import 'speaking_shadowing_library_screen.dart';
import 'speaking_part1_compulsory_screen.dart';
import 'speaking_part1_topics_screen.dart';
import 'speaking_part2_3_screen.dart';
import 'speaking_roulette_screen.dart';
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
          'Luyện nói IELTS',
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
              'LUYỆN THEO PHẦN',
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
              iconBgColor: LearnHub.peach,
              iconColor: AppTheme.tintAmberText,
              title: 'Part 1 · Chủ đề cơ bản',
              subtitle: 'Nơi ở, công việc và học tập',
              tagText: 'Khởi động',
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
              iconBgColor: LearnHub.sky,
              iconColor: AppColors.of(context).primary,
              title: 'Part 1 · Luyện theo chủ đề',
              subtitle: 'Tập trả lời câu hỏi ngắn theo chủ đề',
              tagText: 'Câu hỏi ngắn',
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
              iconBgColor: AppColors.of(context).primaryContainer,
              iconColor: AppTheme.tintPurpleText,
              title: 'Part 2–3 · Cue Card và thảo luận',
              subtitle: 'Luyện nói theo đề và trả lời câu hỏi mở rộng',
              tagText: 'Luyện nói dài',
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
              title: 'Vòng quay chủ đề',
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
              title: 'Phản hồi Speaking AI',
              subtitle: 'Chưa mở từ màn này · Có thể luyện các chủ đề bên trên',
              tagText: 'Chưa mở',
              onTap: () {
                context.push('/ai/tools/speaking');
              },
            ),
            const SizedBox(height: AppSpace.s12),

            _buildActionTile(
              icon: Icons.graphic_eq_rounded,
              iconBgColor: AppTheme.tintAmberBg,
              iconColor: AppTheme.tintAmberText,
              title: 'Luyện Shadowing',
              subtitle: 'Nghe mẫu rồi nói theo để luyện nhịp và ngữ điệu',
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
