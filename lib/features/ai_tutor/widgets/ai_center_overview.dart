import '../../../core/widgets/custom_loading.dart';
import 'package:flutter/material.dart';
import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/learn_hub.dart';
import '../services/gemini_ai_tutor_service.dart';
import '../services/ai_gateway.dart';
import '../services/ai_error.dart';
import '../services/shared_catalog_lookup_service.dart';
import '../services/tutor_local_lookup.dart';
import '../screens/ai_tool_detail_screen.dart';
import 'ai_navigation_gate.dart';
import 'tutor_local_lookup_sheet.dart';

class AiCenterOverview extends StatefulWidget {
  const AiCenterOverview({
    super.key,
    this.ragAccessCheck,
    this.localLookupLoader,
    this.sharedLookup,
  });

  @visibleForTesting
  final SharedCatalogLookupService? sharedLookup;

  final Future<bool> Function()? ragAccessCheck;

  @visibleForTesting
  final Future<TutorLocalLookup> Function()? localLookupLoader;

  @override
  State<AiCenterOverview> createState() => _AiCenterOverviewState();
}

class _AiCenterOverviewState extends State<AiCenterOverview> {
  final _ai = GeminiAiTutorService();
  final _navigation = AiNavigationGate();
  final _scope = UserScope.instance;
  bool _checkingConnection = false, _opening = false;
  String? _connectionMessage;
  bool _localLookupOpening = false;
  @override
  void initState() {
    super.initState();
    _scope.addListener(_ownerChanged);
  }

  void _ownerChanged() {
    if (mounted) setState(() => _connectionMessage = null);
  }

  @override
  void dispose() {
    _scope.removeListener(_ownerChanged);
    super.dispose();
  }

  Future<void> _open(String path, UserLease lease) async {
    if (!mounted || _opening || !lease.isCurrent) return;
    _opening = true;
    try {
      await _navigation.open(context, path, lease: lease);
    } finally {
      _opening = false;
    }
  }

  Future<void> _checkConnection() async {
    if (_checkingConnection) return;
    final lease = _scope.capture();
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
      _connectionMessage = lease.isCurrent ? message : null;
    });
  }

  Future<void> _openLocalLookup() async {
    if (!mounted || _localLookupOpening) return;
    _localLookupOpening = true;
    try {
      await showTutorLocalLookup(context, loadLookup: widget.localLookupLoader);
    } finally {
      _localLookupOpening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final available = _ai.isAvailable;
    final lease = _scope.capture();
    final hasOwner = lease.owner != null;
    return LearningPage(title: 'Trợ lý học tập', showAppBar: false, children: [
      const LearningPageHeader(title: 'Trợ lý học tập'),
      const SizedBox(height: AppSpace.s16),
      DecoratedBox(
        decoration: LearnHub.surface(context, radius: AppRadius.card),
        child: Card(
          key: const ValueKey('ai-overview-hero'),
          margin: EdgeInsets.zero,
          color: AppColors.of(context).surface,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 224),
            child: Padding(
            padding: const EdgeInsets.all(AppSpace.s20),
            child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    _icon(Icons.auto_awesome_outlined, LearningArea.ai, size: 56),
                    const SizedBox(width: AppSpace.s12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('AI Tutor', style: type.headlineMedium),
                          const SizedBox(height: AppSpace.s4),
                          Text('Hỏi đáp tiếng Anh và học liệu', style: type.bodyMedium),
                        ],
                      ),
                    ),
                  ]),
                  const SizedBox(height: AppSpace.s16),
                  if (!hasOwner) ...[
                    Text('Đăng nhập để hỏi AI Tutor.',
                        style: type.bodySmall),
                    const SizedBox(height: AppSpace.s8),
                  ] else if (!available) ...[
                    Text('Chưa khả dụng · Vẫn xem được lịch sử.',
                        style: type.bodySmall),
                    const SizedBox(height: AppSpace.s8),
                  ],
                  FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
                    onPressed: () => _open('/ai-tutor/chat', lease),
                    icon: const Icon(Icons.chat_bubble_outline_rounded),
                    label: Text('Mở hội thoại', style: type.titleMedium),
                  ),
                  if (widget.localLookupLoader != null)
                    TextButton(
                    key: const ValueKey('ai-overview-local-lookup'),
                    onPressed: _openLocalLookup,
                    child: const Text('Tra cứu học liệu (không gọi AI)',
                        textAlign: TextAlign.center),
                  ),
                  if (hasOwner && !available) ...[
                    TextButton.icon(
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
          )))),
      const LearningSection('Học tập cá nhân hóa'),
      IntrinsicHeight(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _personalization(
                  'Lộ trình học', 'Theo thời gian học mỗi ngày',
                  Icons.auto_awesome_outlined, LearningArea.ai, AiTool.agent, lease),
            ),
            const SizedBox(height: AppSpace.s12),
            Expanded(
              child: _personalization(
                  'Gợi ý bài học', 'Theo mục tiêu và tiến độ học', Icons.track_changes_outlined,
                  LearningArea.vocabulary, AiTool.recommendation, lease),
            ),
          ],
        ),
      ),
    ]);
  }

  Widget _icon(IconData icon, LearningArea area, {double size = 52}) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
            color: area.backgroundFor(context),
            border:
                Border.all(color: AppColors.of(context).outline, width: 1.5),
            borderRadius: BorderRadius.circular(AppRadius.small)),
        child: Icon(icon,
            color: area.foregroundFor(context), size: AppDimensions.iconMedium),
      );

  Widget _personalization(String title, String status,
          IconData icon, LearningArea area, AiTool tool, UserLease lease) =>
      Semantics(
          container: true,
          excludeSemantics: true,
          label: '$title\n$status',
          button: true,
          enabled: true,
          onTap: () => _open('/ai/tools/${tool.name}', lease),
          child: DecoratedBox(
            decoration: LearnHub.surface(context, radius: AppRadius.card, depth: 2),
            child: Card(
              key: ValueKey('ai-overview-${tool.name}'),
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                  excludeFromSemantics: true,
                  onTap: () => _open('/ai/tools/${tool.name}', lease),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 128),
                    child: Padding(
                    padding: const EdgeInsets.all(AppSpace.s12),
                    child: Row(children: [
                      _icon(icon, area),
                      const SizedBox(width: AppSpace.s12),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title,
                                style: Theme.of(context).textTheme.titleLarge),
                            const SizedBox(height: AppSpace.s4),
                            Text(status,
                                style: Theme.of(context).textTheme.bodyMedium),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded),
                    ]),
                  ))))));
}
