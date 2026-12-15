import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../services/gemini_ai_tutor_service.dart';
import '../services/ai_gateway.dart';
import '../services/ai_error.dart';

class AiCenterOverview extends StatefulWidget {
  const AiCenterOverview({super.key});
  @override
  State<AiCenterOverview> createState() => _AiCenterOverviewState();
}

class _AiCenterOverviewState extends State<AiCenterOverview> {
  final _prompt = TextEditingController();
  final _ai = GeminiAiTutorService();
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

  static const _suggestions = [
    (
      'Giải thích ngữ pháp',
      'Phân biệt Present Perfect và Past Simple giúp tôi.',
      'grammar'
    ),
    (
      'Sửa câu tiếng Anh',
      'Giúp tôi sửa và giải thích lỗi trong câu tiếng Anh.',
      'writing'
    ),
    (
      'Học từ vựng IELTS',
      'Hướng dẫn tôi học từ vựng IELTS theo chủ đề.',
      'general'
    ),
    (
      'Luyện hội thoại',
      'Hãy cùng tôi luyện hội thoại tiếng Anh hằng ngày.',
      'speaking'
    ),
  ];
  @override
  void dispose() {
    _prompt.dispose();
    super.dispose();
  }

  void _openChat(String prompt, [String mode = 'general']) {
    if (!_ai.isAvailable || prompt.trim().isEmpty) return;
    context.push('/ai-tutor/chat',
        extra: {'initialPrompt': prompt.trim(), 'initialMode': mode});
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final available = _ai.isAvailable;
    return LearningPage(title: 'StudyDeck AI', showAppBar: false, children: [
      LearningPageHeader(
        title: 'StudyDeck AI',
        description: 'Hỏi đáp và luyện tập tiếng Anh cùng AI.',
        action: IconButton(
            tooltip: 'Lịch sử hội thoại',
            onPressed: () => context.push('/ai-tutor'),
            icon: Icon(Icons.history_rounded,
                color: AppColors.of(context).primary)),
      ),
      const SizedBox(height: AppSpace.s24),
      Card(
          color: AppColors.of(context).primaryContainer,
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
                  const SizedBox(height: AppSpace.s12),
                  TextField(
                    controller: _prompt,
                    enabled: available,
                    onChanged: (_) => setState(() {}),
                    textInputAction: TextInputAction.send,
                    onSubmitted: available ? (value) => _openChat(value) : null,
                    decoration: InputDecoration(
                      hintText: 'Hỏi StudyDeck AI...',
                      contentPadding: const EdgeInsets.all(AppSpace.s12),
                      suffixIcon: IconButton(
                          tooltip: 'Gửi câu hỏi',
                          onPressed: available && _prompt.text.trim().isNotEmpty
                              ? () => _openChat(_prompt.text)
                              : null,
                          icon: const Icon(Icons.arrow_upward_rounded)),
                    ),
                  ),
                  if (!available) ...[
                    const SizedBox(height: AppSpace.s8),
                    Text(
                        'AI Tutor hiện chưa khả dụng. Bạn vẫn có thể xem lịch sử.',
                        style: type.bodySmall),
                    const SizedBox(height: AppSpace.s8),
                    OutlinedButton.icon(
                      onPressed: _checkingConnection ? null : _checkConnection,
                      icon: const Icon(Icons.wifi_tethering_rounded),
                      label: Text(_checkingConnection
                          ? 'Đang kiểm tra…'
                          : 'Kiểm tra kết nối Gemini'),
                    ),
                    if (_connectionMessage != null)
                      Semantics(
                        liveRegion: true,
                        child: Text(_connectionMessage!, style: type.bodySmall),
                      ),
                  ],
                ]),
          )),
      _heading('Gợi ý câu hỏi'),
      LearningGrid(compact: true, children: [
        for (final item in _suggestions)
          OutlinedButton(
            onPressed: available ? () => _openChat(item.$2, item.$3) : null,
            style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.all(AppSpace.s8)),
            child: Text(item.$1, textAlign: TextAlign.center),
          ),
      ]),
      _heading('Học tập cá nhân hóa'),
      _personalization('AI Learning Agent', 'Lập và điều chỉnh kế hoạch học',
          Icons.auto_awesome_outlined, LearningArea.ai),
      const SizedBox(height: AppSpace.s8),
      _personalization('AI Recommendation', 'Đề xuất học liệu phù hợp với bạn',
          Icons.track_changes_outlined, LearningArea.vocabulary),
      const SizedBox(height: AppSpace.s8),
      Text('Agent và đề xuất cá nhân hóa chưa khả dụng.',
          style: type.bodySmall),
      _heading('AI hỗ trợ luyện tập'),
      LearningGrid(compact: true, children: [
        _practice('AI Writing', 'Mở bài luyện viết', Icons.edit_note_outlined,
            LearningArea.writing, '/writing'),
        _practice('AI Speaking', 'Mở bài luyện nói', Icons.mic_none_outlined,
            LearningArea.speaking, '/speaking'),
      ]),
      const SizedBox(height: AppSpace.s8),
      Text('Đánh giá bài viết và bài nói bằng AI chưa khả dụng.',
          style: type.bodySmall),
    ]);
  }

  Widget _heading(String title) => Padding(
        padding: const EdgeInsets.only(top: AppSpace.s20, bottom: AppSpace.s8),
        child: Semantics(
            header: true,
            child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
      );

  Widget _icon(IconData icon, LearningArea area) => Container(
        width: AppDimensions.iconContainerMedium,
        height: AppDimensions.iconContainerMedium,
        decoration: BoxDecoration(
            color: area.backgroundFor(context),
            borderRadius: BorderRadius.circular(AppRadius.small)),
        child: Icon(icon,
            color: area.foregroundFor(context), size: AppDimensions.iconMedium),
      );

  Widget _personalization(
          String title, String description, IconData icon, LearningArea area) =>
      Semantics(
          enabled: false,
          child: Card(
              child: Padding(
            padding: const EdgeInsets.all(AppSpace.s12),
            child: Row(children: [
              _icon(icon, area),
              const SizedBox(width: AppSpace.s12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(title, style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: AppSpace.s4),
                    Text(description,
                        style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: AppSpace.s4),
                    Text('Chưa khả dụng',
                        style: Theme.of(context).textTheme.labelSmall),
                  ])),
            ]),
          )));

  Widget _practice(String title, String description, IconData icon,
          LearningArea area, String route) =>
      Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => context.push(route),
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
