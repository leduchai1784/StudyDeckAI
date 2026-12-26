import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../profile/screens/material_roadmap_screen.dart';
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
  final _lease = UserScope.instance.capture();
  bool _switchingToCatalog = false;

  void _switchToCatalog(BuildContext context) {
    if (!mounted ||
        !_lease.isCurrent ||
        _switchingToCatalog ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    // Học tập is a sibling tab in the existing StatefulShellRoute. Pushing
    // another shell duplicates its Navigator page key. Complete the original
    // pushed detail first so its overview navigation reservation releases;
    // a direct detail entry has no route to pop.
    _switchingToCatalog = true;
    final router = GoRouter.of(context);
    if (router.canPop()) router.pop();
    router.go('/learning');
  }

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
    if (selected == AiTool.agent) {
      return const MaterialRoadmapScreen(agentFocused: true);
    }
    if (selected == AiTool.recommendation) {
      return _recommendationDetail(context);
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

  Widget _recommendationDetail(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    return LearningPage(
      title: 'Gợi ý bài học',
      showBackButton: true,
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.s16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(AiTool.recommendation.icon, size: 28, color: colors.primary),
                const SizedBox(height: AppSpace.s12),
                Text('Gợi ý theo tiến độ', style: type.titleLarge),
                const SizedBox(height: AppSpace.s8),
                Text(
                    'Trang chủ ưu tiên việc đang học, lượt ôn và gợi ý bài phù hợp theo quy tắc khi có đủ dữ liệu.',
                    style: type.bodyMedium),
                const SizedBox(height: AppSpace.s8),
                Text(
                    'Danh sách học liệu do AI xếp hạng chưa khả dụng tại đây. Bạn vẫn có thể tự chọn bài trong học liệu.',
                    style: type.bodySmall),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpace.s16),
        FilledButton.icon(
          onPressed: () => _switchToCatalog(context),
          icon: const Icon(Icons.arrow_forward_rounded),
          label: const Text('Tự chọn học liệu', textAlign: TextAlign.center),
        ),
      ],
    );
  }
}
