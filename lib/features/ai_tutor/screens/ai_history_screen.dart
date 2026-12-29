import 'package:flutter/material.dart';
import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../models/chat_message_model.dart';
import '../services/gemini_ai_tutor_service.dart';
import '../widgets/tutor_citation_tile.dart';
import '../widgets/tutor_message_text.dart';
import '../widgets/ai_navigation_gate.dart';

class AiHistoryScreen extends StatefulWidget {
  const AiHistoryScreen({super.key});

  @override
  State<AiHistoryScreen> createState() => _AiHistoryScreenState();
}

class _AiHistoryScreenState extends State<AiHistoryScreen> {
  var _lease = UserScope.instance.capture();
  final _navigation = AiNavigationGate();
  List<ChatMessageModel> _messages = const [];
  bool _loading = true;
  bool _error = false;
  int _limit = 50;

  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_scopeChanged);
    _load();
  }

  void _scopeChanged() {
    if (!mounted || _lease.isCurrent) return;
    setState(() {
      _lease = UserScope.instance.capture();
      _messages = const [];
      _limit = 50;
    });
    _load();
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_scopeChanged);
    super.dispose();
  }

  Future<void> _load() async {
    final lease = _lease;
    if (!lease.isCurrent) return;
    if (lease.owner == null) {
      setState(() {
        _messages = const [];
        _loading = false;
        _error = false;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final service = GeminiAiTutorService();
      await service.loadHistory();
      if (mounted && lease.isCurrent) {
        setState(() => _messages = service.messages.reversed.toList());
      }
    } catch (_) {
      if (mounted && lease.isCurrent) setState(() => _error = true);
    } finally {
      if (mounted && lease.isCurrent) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final type = Theme.of(context).textTheme;
    final lease = _lease;
    final active = lease.isCurrent;
    final messages = active ? _messages : <ChatMessageModel>[];
    return LearningPage(
        title: 'Lịch sử hội thoại',
        showBackButton: true,
        children: [
          const LearningPageHeader(
            title: 'Tin nhắn đã lưu',
            description:
                'Hội thoại của tài khoản này trên thiết bị. Tin mới nhất hiển thị trước.',
          ),
          const SizedBox(height: AppSpace.s16),
          if (!active || lease.owner == null)
            const LearningStatePanel(
              kind: LearningStateKind.unauthorized,
              message: 'Đăng nhập để xem lịch sử hội thoại của bạn.',
            )
          else if (_loading)
            const LearningStatePanel(kind: LearningStateKind.loading)
          else if (_error)
            LearningStatePanel(kind: LearningStateKind.error, onRetry: _load)
          else ...[
            if (messages.isEmpty)
              const LearningStatePanel(
                kind: LearningStateKind.empty,
                title: 'Chưa có tin nhắn đã lưu',
                message:
                    'Những trao đổi thành công với AI Tutor sẽ xuất hiện ở đây.',
              ),
            if (active)
              FilledButton.icon(
                onPressed: () => _navigation.open(
                  context,
                  '/ai-tutor/chat',
                  lease: lease,
                  onReturn: _load,
                ),
                icon: const Icon(Icons.chat_bubble_outline_rounded),
                label: const Text('Tiếp tục hội thoại'),
              ),
            const SizedBox(height: AppSpace.s16),
            for (final message in messages.take(_limit)) ...[
              Card(
                margin: const EdgeInsets.only(bottom: AppSpace.s12),
                color:
                    message.isUser ? colors.primaryContainer : colors.surface,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.s16),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(message.isUser ? 'Bạn' : 'AI Tutor',
                            style: type.titleSmall),
                        const SizedBox(height: AppSpace.s4),
                        Text(_date(message.timestamp), style: type.bodySmall),
                        const SizedBox(height: AppSpace.s8),
                        TutorHistoryMessageText(
                            message: message, style: type.bodyLarge),
                        for (final citation in message.citations)
                          TutorCitationTile(citation: citation),
                      ]),
                ),
              ),
            ],
            if (messages.length > _limit)
              OutlinedButton(
                  onPressed: () => setState(() => _limit += 50),
                  child: const Text('Xem tin nhắn cũ hơn')),
          ],
        ]);
  }

  String _date(DateTime? time) {
    if (time == null) return 'Chưa rõ thời gian';
    final local = time.toLocal();
    String pad(int value) => value.toString().padLeft(2, '0');
    return '${pad(local.day)}/${pad(local.month)}/${local.year} · ${pad(local.hour)}:${pad(local.minute)}';
  }
}
