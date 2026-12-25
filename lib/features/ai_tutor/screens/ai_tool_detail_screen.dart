import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../shared/widgets/learning_ui.dart';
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
    if (selected == AiTool.agent || selected == AiTool.recommendation) {
      return _planningDetail(context, selected);
    }
    final colors = AppColors.of(context);
    final type = Theme.of(context).textTheme;
    final writing = selected == AiTool.writing;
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
          Text(
              writing
                  ? 'Chọn đề bài, tham khảo học liệu và luyện viết.'
                  : 'Chọn chủ đề, xem câu hỏi và luyện nói.',
              style: type.bodyLarge),
        ]),
      ),
      const LearningSection('Luyện tập hiện có'),
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Luyện tập với học liệu', style: type.titleMedium),
            const SizedBox(height: AppSpace.s8),
            Text(
                writing
                    ? 'Chấm điểm và phản hồi bài viết bằng AI chưa khả dụng. Bài luyện tập không cung cấp điểm IELTS từ AI.'
                    : 'Chấm điểm và phản hồi bài nói bằng AI chưa khả dụng. Bài luyện tập không cung cấp điểm IELTS từ AI.',
                style: type.bodyMedium),
          ]),
        ),
      ),
      const SizedBox(height: AppSpace.s16),
      FilledButton.icon(
        onPressed: () =>
            _navigation.open(context, writing ? '/writing' : '/speaking'),
        icon: const Icon(Icons.arrow_forward_rounded),
        label: Text(
            writing ? 'Chọn bài luyện viết' : 'Chọn chủ đề luyện nói',
            textAlign: TextAlign.center),
      ),
    ]);
  }

  Widget _planningDetail(BuildContext context, AiTool selected) {
    final agent = selected == AiTool.agent;
    final type = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    return LearningPage(
      title: agent ? 'Lộ trình học' : 'Gợi ý bài học',
      showBackButton: true,
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.s16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(selected.icon, size: 28, color: colors.primary),
                const SizedBox(height: AppSpace.s12),
                Text(
                    agent ? 'Gợi ý theo quy tắc' : 'Gợi ý theo tiến độ',
                    style: type.titleLarge),
                const SizedBox(height: AppSpace.s8),
                Text(
                    agent
                        ? 'Mở lộ trình để xem mục tiêu đã lưu và chọn “Xem gợi ý hôm nay” theo quỹ thời gian của bạn.'
                        : 'Trang chủ ưu tiên việc đang học, lượt ôn và gợi ý bài phù hợp theo quy tắc khi có đủ dữ liệu.',
                    style: type.bodyMedium),
                const SizedBox(height: AppSpace.s8),
                Text(
                    agent
                        ? 'AI Agent tự động chưa khả dụng. Đây không phải kế hoạch do AI sinh hoặc tự lưu.'
                        : 'Danh sách học liệu do AI xếp hạng chưa khả dụng tại đây. Bạn vẫn có thể tự chọn bài trong học liệu.',
                    style: type.bodySmall),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpace.s16),
        FilledButton.icon(
          onPressed: () =>
              _navigation.open(context, agent ? '/profile/roadmap' : '/learning'),
          icon: const Icon(Icons.arrow_forward_rounded),
          label: Text(
              agent ? 'Mở lộ trình gợi ý' : 'Tự chọn học liệu',
              textAlign: TextAlign.center),
        ),
        if (!agent)
          TextButton(
            onPressed: () => _navigation.open(context, '/'),
            child: const Text('Xem gợi ý trên Trang chủ',
                textAlign: TextAlign.center),
          ),
      ],
    );
  }
}
