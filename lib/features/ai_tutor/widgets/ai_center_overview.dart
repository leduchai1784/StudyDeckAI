import '../../../core/widgets/custom_loading.dart';
import 'package:flutter/material.dart';
import '../../../app/theme.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../services/gemini_ai_tutor_service.dart';
import '../services/ai_gateway.dart';
import '../services/ai_error.dart';
import '../screens/ai_tool_detail_screen.dart';
import 'ai_navigation_gate.dart';

class AiCenterOverview extends StatefulWidget {
  const AiCenterOverview({super.key});
  @override
  State<AiCenterOverview> createState() => _AiCenterOverviewState();
}

class _AiCenterOverviewState extends State<AiCenterOverview> {
  final _ai = GeminiAiTutorService();
  final _navigation = AiNavigationGate();
  bool _checkingConnection = false;
  String? _connectionMessage;

  Future<void> _checkConnection() async {
    if (_checkingConnection) return;
    setState(() {
      _checkingConnection = true;
      _connectionMessage = null;
    });
    String message;
    try {
      await AiGateway.checkConnection();
      message = 'Kết nối Gemini thành công.';
    } catch (error) {
      message = AiException.messageFor(error);
    }
    if (!mounted) return;
    setState(() {
      _checkingConnection = false;
      _connectionMessage = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final available = _ai.isAvailable;
    return LearningPage(title: 'StudyDeck AI', showAppBar: false, children: [
      LearningPageHeader(
        title: 'StudyDeck AI',
        description: available
            ? 'Hỏi đáp và luyện tập tiếng Anh cùng AI.'
            : 'Lịch sử hội thoại và công cụ hỗ trợ học.',
        action: IconButton(
            tooltip: 'Lịch sử hội thoại',
            onPressed: () => _navigation.open(context, '/ai/history'),
            icon: Icon(Icons.history_rounded,
                color: AppColors.of(context).onSurfaceVariant)),
      ),
      const SizedBox(height: AppSpace.s24),
      Card(
          margin: EdgeInsets.zero,
          color: AppColors.of(context).surface,
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.s20),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Icon(Icons.auto_awesome_outlined,
                        size: AppDimensions.iconMedium,
                        color: AppColors.of(context).primary),
                    const SizedBox(width: AppSpace.s12),
                    Expanded(child: Text('AI Tutor', style: type.titleMedium)),
                  ]),
                  const SizedBox(height: AppSpace.s12),
                  Text('Bạn muốn hỏi gì hôm nay?', style: type.titleLarge),
                  const SizedBox(height: AppSpace.s4),
                  Text('Giải đáp kiến thức và hỗ trợ học tiếng Anh.',
                      style: type.bodySmall),
                  if (!available) ...[
                    const SizedBox(height: AppSpace.s8),
                    Text(
                        'AI Tutor hiện chưa khả dụng. Bạn vẫn có thể xem lịch sử.',
                        style: type.bodySmall),
                  ],
                  const SizedBox(height: AppSpace.s12),
                  FilledButton.icon(
                    onPressed: () => _navigation.open(context, '/ai-tutor/chat'),
                    icon: const Icon(Icons.chat_bubble_outline_rounded),
                    label: const Text('Mở AI Tutor'),
                  ),
                  if (!available) ...[
                    const SizedBox(height: AppSpace.s8),
                    OutlinedButton.icon(
                      onPressed: _checkingConnection ? null : _checkConnection,
                      icon: _checkingConnection
                          ? const CustomLoading()
                          : const Icon(Icons.wifi_tethering_rounded),
                      label: _checkingConnection
                          ? const SizedBox.shrink()
                          : const Text('Kiểm tra kết nối Gemini'),
                    ),
                    if (_connectionMessage != null)
                      Semantics(
                        liveRegion: true,
                        child: Text(_connectionMessage!, style: type.bodySmall),
                      ),
                  ],
                ]),
          )),
      _heading('Học tập cá nhân hóa'),
      _personalization('AI Learning Agent', 'Xem gợi ý học theo quy tắc',
          Icons.auto_awesome_outlined, LearningArea.ai, AiTool.agent),
      const SizedBox(height: AppSpace.s8),
      _personalization(
          'AI Recommendation',
          'Tìm hiểu đề xuất học liệu',
          Icons.track_changes_outlined,
          LearningArea.vocabulary,
          AiTool.recommendation),
      const SizedBox(height: AppSpace.s8),
      Text('AI Agent tự động và đề xuất bằng AI chưa khả dụng.',
          style: type.bodySmall),
      _heading('Không gian luyện tập'),
      LearningGrid(compact: true, children: [
        _practice('Luyện viết', 'Bài viết và học liệu',
            Icons.edit_note_outlined, LearningArea.writing, AiTool.writing),
        _practice('Luyện nói', 'Chủ đề và câu hỏi', Icons.mic_none_outlined,
            LearningArea.speaking, AiTool.speaking),
      ]),
      const SizedBox(height: AppSpace.s8),
      Text('Đánh giá bài viết và bài nói bằng AI chưa khả dụng.',
          style: type.bodySmall),
    ]);
  }

  Widget _heading(String title) => LearningSection(title);

  Widget _icon(IconData icon, LearningArea area) => Container(
        width: AppDimensions.iconContainerMedium,
        height: AppDimensions.iconContainerMedium,
        decoration: BoxDecoration(
            color: area.backgroundFor(context),
            border:
                Border.all(color: AppColors.of(context).outline, width: 1.5),
            borderRadius: BorderRadius.circular(AppRadius.small)),
        child: Icon(icon,
            color: area.foregroundFor(context), size: AppDimensions.iconMedium),
      );

  Widget _personalization(String title, String description, IconData icon,
          LearningArea area, AiTool tool) =>
      Semantics(
          button: true,
          child: Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                  onTap: () => _navigation.open(context, '/ai/tools/${tool.name}'),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.s12),
                    child: Row(children: [
                      _icon(icon, area),
                      const SizedBox(width: AppSpace.s12),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(title,
                                style: Theme.of(context).textTheme.titleSmall),
                            const SizedBox(height: AppSpace.s4),
                            Text(description,
                                style: Theme.of(context).textTheme.bodySmall),
                            const SizedBox(height: AppSpace.s4),
                            Text(
                                tool == AiTool.agent
                                    ? 'Có gợi ý theo quy tắc'
                                    : 'Chưa khả dụng',
                                style: Theme.of(context).textTheme.labelSmall),
                          ])),
                      const Icon(Icons.chevron_right_rounded),
                    ]),
                  ))));

  Widget _practice(String title, String description, IconData icon,
          LearningArea area, AiTool tool) =>
      Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _navigation.open(context, '/ai/tools/${tool.name}'),
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.s12),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _icon(icon, area),
                    const SizedBox(height: AppSpace.s8),
                    Text(title, style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: AppSpace.s4),
                    Text(description,
                        style: Theme.of(context).textTheme.bodySmall),
                  ]),
            ),
          ));
}
