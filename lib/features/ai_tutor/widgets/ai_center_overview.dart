import '../../../core/widgets/custom_loading.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../../shared/widgets/learning_ui.dart';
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
  bool _checkingConnection = false, _checkingRag = false, _opening = false;
  String? _connectionMessage;
  bool _localLookupOpening = false;
  UserLease? _ragLease;
  int _ragRequest = 0;

  // The archived pilot corpus is app-authored rather than Supabase-backed.
  // Only explicit offline fixtures exercise that contract until a verified
  // Supabase retrieval source exists. A build flag alone cannot unlock it.
  late final SharedCatalogLookupService? _sharedLookup =
      widget.sharedLookup ?? SharedCatalogLookupService.maybeProduction();
  bool get _canCheckRag =>
      _sharedLookup != null || widget.ragAccessCheck != null;

  @override
  void initState() {
    super.initState();
    _scope.addListener(_refreshRagAccess);
    _refreshRagAccess();
  }

  @override
  void dispose() {
    _scope.removeListener(_refreshRagAccess);
    super.dispose();
  }

  Future<void> _refreshRagAccess() async {
    if (!mounted) return;
    final lease = _scope.capture();
    final request = ++_ragRequest;
    final canCheck = lease.owner != null && _canCheckRag;
    setState(() {
      _ragLease = null;
      _checkingRag = canCheck;
    });
    if (!canCheck) return;
    var granted = false;
    try {
      final check = _sharedLookup?.isAvailable ?? widget.ragAccessCheck;
      granted = check != null && await check();
    } catch (_) {
      // A failed capability read never grants access or invokes chat.
    }
    if (!mounted || !lease.isCurrent || request != _ragRequest) return;
    setState(() {
      _checkingRag = false;
      _ragLease = granted ? lease : null;
    });
  }

  Future<void> _retryRagAccess(UserLease lease) async {
    if (!mounted || !lease.isCurrent || lease.owner == null ||
        !_canCheckRag || _checkingRag || _ragLease?.isCurrent == true ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    await _refreshRagAccess();
  }

  Future<void> _open(String path, {UserLease? ragLease}) async {
    if (!mounted || _opening || ragLease?.isCurrent == false ||
        (ragLease != null && !identical(_ragLease, ragLease))) {
      return;
    }
    final lease = ragLease ?? _scope.capture();
    if (!lease.isCurrent) return;
    _opening = true;
    try {
      if (ragLease == null) {
        await _navigation.open(context, path, lease: lease);
      } else {
        // The actual chat route independently rechecks the same capability.
        await context.push<void>(path,
            extra: const {'initialMode': 'studydeck_materials'});
      }
    } finally {
      _opening = false;
      if (ragLease != null && mounted && lease.isCurrent) {
        await _refreshRagAccess();
      }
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
    final ragLease = _ragLease;
    final ragAvailable = ragLease?.isCurrent == true;
    final retryLease = _scope.capture();
    final hasOwner = retryLease.owner != null;
    return LearningPage(title: 'StudyDeck AI', showAppBar: false, children: [
      LearningPageHeader(
        title: 'StudyDeck AI',
        action: IconButton(
            tooltip: 'Lịch sử hội thoại',
            onPressed: () => _open('/ai/history'),
            icon: Icon(Icons.history_rounded,
                color: AppColors.of(context).onSurfaceVariant)),
      ),
      const SizedBox(height: AppSpace.s16),
      Card(
          key: const ValueKey('ai-overview-hero'),
          margin: EdgeInsets.zero,
          color: AppColors.of(context).surface,
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.s20),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    _icon(Icons.auto_awesome_outlined, LearningArea.ai),
                    const SizedBox(width: AppSpace.s12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('AI Tutor', style: type.titleLarge),
                          const SizedBox(height: AppSpace.s4),
                          Text('Hỏi đáp tiếng Anh', style: type.bodySmall),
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
                    onPressed: () => _open('/ai-tutor/chat'),
                    icon: const Icon(Icons.chat_bubble_outline_rounded),
                    label: const Text('Mở hội thoại'),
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
                  const SizedBox(height: AppSpace.s12),
                  const Divider(),
                  Semantics(
        key: const ValueKey('ai-overview-rag'),
        container: true,
        button: true,
        enabled: ragAvailable,
        child: InkWell(
            onTap: ragAvailable
                ? () => _open('/ai-tutor/chat', ragLease: ragLease)
                : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.s8),
              child: Row(children: [
                _icon(Icons.menu_book_outlined, LearningArea.ai),
                const SizedBox(width: AppSpace.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Hỏi theo học liệu', style: type.titleMedium),
                      const SizedBox(height: AppSpace.s4),
                      if (_sharedLookup == null) ...[
                        Text('RAG Tutor', style: type.bodySmall),
                        const SizedBox(height: AppSpace.s4),
                      ],
                      Text(
                        ragAvailable
                            ? 'Có quyền truy cập'
                            : _checkingRag
                                ? 'Đang kiểm tra…'
                                : 'Chưa khả dụng',
                        style: type.labelSmall,
                      ),
                    ],
                  ),
                ),
                if (ragAvailable) const Icon(Icons.chevron_right_rounded),
              ]),
            ),
          ),
      ),
                  if (_canCheckRag && retryLease.owner != null &&
                      !ragAvailable && !_checkingRag)
                    TextButton.icon(
                      onPressed: () => _retryRagAccess(retryLease),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Kiểm tra lại quyền học liệu',
                          textAlign: TextAlign.center),
                    ),
                ]),
          )),
      const LearningSection('Học tập cá nhân hóa'),
      IntrinsicHeight(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _personalization(
                  'Lộ trình học', 'AI Learning Agent', 'Theo quy tắc',
                  Icons.auto_awesome_outlined, LearningArea.ai, AiTool.agent),
            ),
            const SizedBox(height: AppSpace.s12),
            Expanded(
              child: _personalization(
                  'Gợi ý bài học', 'AI Recommendation',
                  'Chưa xếp hạng cá nhân', Icons.track_changes_outlined,
                  LearningArea.vocabulary, AiTool.recommendation),
            ),
          ],
        ),
      ),
    ]);
  }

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

  Widget _personalization(String title, String model, String status,
          IconData icon, LearningArea area, AiTool tool) =>
      Semantics(
          container: true,
          excludeSemantics: true,
          label: '$title\n$model\n$status',
          button: true,
          enabled: true,
          onTap: () => _open('/ai/tools/${tool.name}'),
          child: Card(
              key: ValueKey('ai-overview-${tool.name}'),
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                  excludeFromSemantics: true,
                  onTap: () => _open('/ai/tools/${tool.name}'),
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
                                style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: AppSpace.s4),
                            Text(model,
                                style: Theme.of(context).textTheme.bodySmall),
                            const SizedBox(height: AppSpace.s4),
                            Text(status,
                                style: Theme.of(context).textTheme.labelSmall),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded),
                    ]),
                  ))));
}
