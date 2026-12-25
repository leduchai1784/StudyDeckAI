import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/stitch_bento_card.dart';
import '../widgets/ai_navigation_gate.dart';

enum AiTool {
  agent,
  recommendation,
  writing,
  speaking;

  static AiTool? fromPath(String? value) {
    for (final tool in values) {
      if (tool.name == value) return tool;
    }
    return null;
  }

  String get title => switch (this) {
        agent => 'AI Learning Agent',
        recommendation => 'AI Recommendation',
        writing => 'Luyện viết',
        speaking => 'Luyện nói',
      };

  IconData get icon => switch (this) {
        agent => Icons.auto_awesome_outlined,
        recommendation => Icons.track_changes_outlined,
        writing => Icons.edit_note_outlined,
        speaking => Icons.mic_none_outlined,
      };
}

/// Presentation of actual capabilities; does not invoke AI or create a plan.
class AiToolDetailScreen extends StatefulWidget {
  const AiToolDetailScreen({super.key, required this.tool});
  final AiTool? tool;

  @override
  State<AiToolDetailScreen> createState() => _AiToolDetailScreenState();
}

class _AiToolDetailScreenState extends State<AiToolDetailScreen> {
  final _navigation = AiNavigationGate();

  @override
  Widget build(BuildContext context) {
    final selected = widget.tool;
    if (selected == null) {
      return LearningPage(title: 'Công cụ AI', showBackButton: true, children: [
        LearningStatePanel(
          kind: LearningStateKind.empty,
          title: 'Không tìm thấy công cụ',
          message: 'Trở về không gian AI để chọn chức năng.',
          onRetry: () => context.go('/ai'),
        ),
      ]);
    }
    final colors = AppColors.of(context);
    final type = Theme.of(context).textTheme;
    final practice = selected == AiTool.writing || selected == AiTool.speaking;
    final description = switch (selected) {
      AiTool.agent =>
        'Xem gợi ý học theo mục tiêu và quỹ thời gian của bạn.',
      AiTool.recommendation =>
        'Tìm học liệu phù hợp với trình độ và lịch sử học.',
      AiTool.writing => 'Chọn đề bài, tham khảo học liệu và luyện viết.',
      AiTool.speaking => 'Chọn chủ đề, xem câu hỏi và luyện nói.',
    };
    final unavailable = switch (selected) {
      AiTool.agent =>
        'AI Agent tự động chưa khả dụng. Bạn có thể xem gợi ý theo quy tắc: chọn “Xem gợi ý hôm nay” trong lộ trình. Đây không phải kế hoạch do AI sinh hoặc tự lưu.',
      AiTool.recommendation =>
        'Đề xuất cá nhân hóa chưa khả dụng. Hiện chưa có danh sách học liệu được AI xếp hạng cho tài khoản của bạn.',
      AiTool.writing =>
        'Chấm điểm và phản hồi bài viết bằng AI chưa khả dụng. Bài luyện tập không cung cấp điểm IELTS từ AI.',
      AiTool.speaking =>
        'Chấm điểm và phản hồi bài nói bằng AI chưa khả dụng. Bài luyện tập không cung cấp điểm IELTS từ AI.',
    };
    return LearningPage(title: selected.title, showBackButton: true, children: [
      Container(
        padding: const EdgeInsets.all(AppSpace.s24),
        decoration: BoxDecoration(
          color: colors.primaryContainer,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(selected.icon, size: 32, color: colors.primary),
          const SizedBox(height: AppSpace.s16),
          Text(selected.title, style: type.headlineSmall),
          const SizedBox(height: AppSpace.s8),
          Text(description, style: type.bodyLarge),
        ]),
      ),
      LearningSection(practice
          ? 'Luyện tập hiện có'
          : selected == AiTool.agent
              ? 'Gợi ý hiện có'
              : 'Trạng thái chức năng'),
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
                practice
                    ? 'Luyện tập với học liệu'
                    : selected == AiTool.agent
                        ? 'Gợi ý theo quy tắc'
                        : 'Chưa khả dụng',
                style: type.titleMedium),
            const SizedBox(height: AppSpace.s8),
            Text(unavailable, style: type.bodyMedium),
          ]),
        ),
      ),
      const SizedBox(height: AppSpace.s16),
      FilledButton.icon(
        onPressed: () => _navigation.open(context, switch (selected) {
          AiTool.agent => '/profile/roadmap',
          AiTool.writing => '/writing',
          AiTool.speaking => '/speaking',
          _ => '/learning',
        }),
        icon: const Icon(Icons.arrow_forward_rounded),
        label: Text(
            switch (selected) {
              AiTool.agent => 'Mở lộ trình gợi ý',
              AiTool.writing => 'Chọn bài luyện viết',
              AiTool.speaking => 'Chọn chủ đề luyện nói',
              _ => 'Khám phá học liệu',
            },
            textAlign: TextAlign.center),
      ),
      if (!practice) ...[
        const LearningSection('Bạn có thể học ngay'),
        StitchBentoCard(
          margin: EdgeInsets.zero,
          icon: Icons.chat_bubble_outline_rounded,
          title: 'Hỏi AI Tutor',
          description:
              'Mở hội thoại để hỏi kiến thức tiếng Anh. Tutor không tự tạo hoặc lưu kế hoạch học.',
          iconBackgroundColor: colors.primaryContainer,
          iconColor: colors.primary,
          onTap: () => _navigation.open(context, '/ai-tutor/chat'),
          showArrow: true,
        ),
      ],
    ]);
  }
}
