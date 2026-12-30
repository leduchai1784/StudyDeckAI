import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../../services/learning_choice_service.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../profile/screens/material_roadmap_screen.dart';
import '../widgets/ai_navigation_gate.dart';
import '../widgets/ai_rule_suggestion_panel.dart';
import '../services/ai_rule_suggestion.dart';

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
  const AiToolDetailScreen({super.key, required this.tool, this.ruleSuggestionLoader});
  final AiTool? tool;
  final Future<AiRuleSuggestion> Function(UserLease)? ruleSuggestionLoader;

  @override
  State<AiToolDetailScreen> createState() => _AiToolDetailScreenState();
}

class _AiToolDetailScreenState extends State<AiToolDetailScreen> {
  final _navigation = AiNavigationGate();
  final _lease = UserScope.instance.capture();
  bool _switchingToCatalog = false;

  void _switchToTab(BuildContext context, String path) {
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
    router.go(path);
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
        Text('Học gì tiếp theo?', style: type.headlineSmall),
        const SizedBox(height: AppSpace.s8),
        Text('Tìm một bài để tiếp tục, dựa trên thiết lập và tiến độ của bạn.',
            style: type.bodyMedium?.copyWith(color: colors.onSurfaceVariant)),
        const SizedBox(height: AppSpace.s24),
        AiRuleSuggestionPanel(
          loader: widget.ruleSuggestionLoader,
          onCatalog: () => _switchToTab(context, '/learning'),
          onHome: () => _switchToTab(context, '/'),
        ),
        const SizedBox(height: AppSpace.s24),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: AppSpace.s16),
          title: Text('Cách chọn bài gợi ý', style: type.titleSmall),
          leading: const Icon(Icons.info_outline_rounded),
          children: [
            Text(
                'Ưu tiên học tiếp hoặc ôn đến hạn; sau đó chọn bài theo thiết lập, bài đầu vào và tiến độ.',
                style: type.bodyMedium),
            const SizedBox(height: AppSpace.s8),
            Text(
                LearningChoiceService.releaseEnabled
                    ? 'Nếu bạn bật AI, ứng dụng có thể chọn trong các bài cùng ưu tiên. Khi AI không khả dụng, thuật toán vẫn gợi ý.'
                    : 'Hybrid cục bộ chọn giữa các bài ôn hiện có khi đủ dữ liệu; nếu chưa đủ, ứng dụng dùng quy tắc.',
                style: type.bodySmall),
          ],
        ),
        if (!LearningChoiceService.releaseEnabled)
          Text('Xếp hạng do AI chưa khả dụng.',
              style: type.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
      ],
    );
  }
}
