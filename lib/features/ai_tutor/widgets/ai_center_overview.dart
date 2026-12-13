import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/stitch_bento_card.dart';

class AiCenterOverview extends StatelessWidget {
  const AiCenterOverview({super.key});
  @override
  Widget build(BuildContext context) => LearningPage(title: 'AI', children: [
        const LearningHero(
            eyebrow: 'Đang phát triển',
            title: 'AI Learning Agent',
            description:
                'Trợ lý lập kế hoạch học tập theo mục tiêu của bạn. Chức năng này chưa khả dụng.',
            icon: Icons.auto_awesome_outlined),
        const SizedBox(height: AppSpace.s16),
        const LearningStatePanel(kind: LearningStateKind.unavailable),
        const LearningSection('Không gian AI'),
        const StitchBentoCard(
            icon: Icons.recommend_outlined,
            title: 'AI Recommendation',
            description: 'Gợi ý nội dung dựa trên dữ liệu học tập.',
            status: 'Chưa triển khai',
            iconBackgroundColor: AppTheme.tintGreenBg,
            iconColor: AppTheme.tintGreenText),
        const StitchBentoCard(
            icon: Icons.source_outlined,
            title: 'RAG AI Tutor',
            description: 'Giải thích có nguồn từ học liệu được duyệt.',
            status: 'Chưa triển khai',
            iconBackgroundColor: AppTheme.tintPurpleBg,
            iconColor: AppTheme.tintPurpleText),
        StitchBentoCard(
            icon: Icons.chat_bubble_outline,
            title: 'Lịch sử AI Tutor',
            description:
                'Xem hội thoại đã lưu của tài khoản này. Gửi tin nhắn AI hiện chưa khả dụng.',
            iconBackgroundColor: AppTheme.primaryContainer,
            iconColor: AppTheme.primary,
            showArrow: true,
            onTap: () => context.push('/ai-tutor')),
        const LearningSection('Bạn vẫn có thể luyện tập'),
        LearningGrid(children: [
          StitchBentoCard(
              icon: Icons.edit_note_outlined,
              title: 'Writing',
              description: 'Luyện viết; phản hồi AI chưa khả dụng.',
              iconBackgroundColor: AppTheme.primaryContainer,
              iconColor: AppTheme.primary,
              onTap: () => context.push('/writing'),
              showArrow: true),
          StitchBentoCard(
              icon: Icons.mic_none_outlined,
              title: 'Speaking',
              description: 'Luyện ghi âm; đánh giá AI chưa khả dụng.',
              iconBackgroundColor: AppTheme.primaryContainer,
              iconColor: AppTheme.primary,
              onTap: () => context.push('/speaking'),
              showArrow: true),
        ]),
      ]);
}
