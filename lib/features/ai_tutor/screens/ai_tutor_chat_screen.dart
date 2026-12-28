import '../../../core/widgets/custom_loading.dart';
import '../../../shared/responsive/responsive_builder.dart';
import '../widgets/ai_center_overview.dart';
import '../widgets/tutor_citation_tile.dart';
import '../widgets/tutor_local_lookup_sheet.dart';
import '../widgets/shared_catalog_lookup_pane.dart';
import '../services/shared_catalog_lookup_service.dart';
import '../services/ai_error.dart';
import '../services/ai_gateway.dart';
import '../services/tutor_local_lookup.dart';
import '../../../core/storage/user_scope.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../models/chat_message_model.dart';
import '../services/gemini_ai_tutor_service.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/learning_ui.dart';

class AiTutorChatScreen extends StatefulWidget {
  final String? initialPrompt;
  final String? initialMode;
  final bool centerOverview;
  @visibleForTesting
  final Future<bool> Function()? ragAccessCheck;

  @visibleForTesting
  final AiGateway? testGateway;

  @visibleForTesting
  final Future<TutorLocalLookup> Function()? localLookupLoader;

  @visibleForTesting
  final SharedCatalogLookupService? sharedLookup;

  const AiTutorChatScreen({
    super.key,
    this.initialPrompt,
    this.initialMode,
    this.centerOverview = false,
    this.ragAccessCheck,
    this.testGateway,
    this.localLookupLoader,
    this.sharedLookup,
  });

  @override
  State<AiTutorChatScreen> createState() => _AiTutorChatScreenState();
}

class _AiTutorChatScreenState extends State<AiTutorChatScreen> {
  GeminiAiTutorService _createService() => widget.testGateway == null
      ? GeminiAiTutorService()
      : GeminiAiTutorService.forTesting(widget.testGateway!);
  late GeminiAiTutorService _aiService = _createService();
  late final SharedCatalogLookupService? _sharedLookup =
      widget.sharedLookup ?? SharedCatalogLookupService.maybeProduction();
  bool get _sharedMaterials =>
      _sharedLookup != null && _selectedMode == 'studydeck_materials';
  bool _ordinaryHistoryStarted = false;
  String? _sharedInitialPrompt;
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();

  int _requestId = 0;
  bool _localLookupOpening = false;
  bool _suggestionsSheetOpen = false;
  GeminiAiTutorService? _sendingService;
  ChatMessageModel? _pendingMessage;
  bool get _isLoading => _sendingService != null;
  bool _historyLoading = true;
  bool _historyLoadFailed = false;
  bool _initialPromptApplied = false;
  String? _lastError, _failedPrompt, _failedMode;
  String _selectedMode = 'all';
  UserLease? _ragLease;
  bool _ragChecking = false;
  int _ragProbeId = 0;
  late UserLease _draftLease;
  String _inactiveDraft = '';
  bool get _ragAvailable => _ragLease?.isCurrent ?? false;
  bool get _hasOwner => _draftLease.isCurrent && _draftLease.owner != null;
  bool get _canCompose => _hasOwner && _aiService.isAvailable;

  // Danh sách câu hỏi gợi ý chuẩn theo 4 kỹ năng IELTS (Listening, Speaking, Reading, Writing)
  @override
  void initState() {
    super.initState();
    if (widget.centerOverview) return;
    _selectedMode = widget.initialMode ?? 'all';
    _draftLease = UserScope.instance.capture();
    final initialPrompt = widget.initialPrompt?.trim();
    if (_sharedMaterials) {
      _initialPromptApplied = true;
      _sharedInitialPrompt = initialPrompt;
    } else if (initialPrompt != null && initialPrompt.isNotEmpty) {
      // Present the entry draft before async history/capability work, so
      // history completion never replaces an edit made while loading.
      _initialPromptApplied = _selectedMode == 'studydeck_materials';
      _textController.value = TextEditingValue(
        text: initialPrompt,
        selection: TextSelection.collapsed(offset: initialPrompt.length),
      );
    }
    if (!_sharedMaterials) {
      _ordinaryHistoryStarted = true;
      _initChat();
    }
    UserScope.instance.addListener(_onUserChanged);
    _refreshRagAccess();
  }

  Future<void> _refreshRagAccess() async {
    if (!mounted || widget.centerOverview) return;
    final lease = UserScope.instance.capture();
    final probe = ++_ragProbeId;
    final check = _sharedLookup?.isAvailable ?? widget.ragAccessCheck;
    setState(() {
      _ragLease = null;
      _ragChecking = lease.owner != null && check != null;
    });
    // Only the distinct Supabase source-only service is eligible in production.
    // The archived local-note pilot remains restricted to explicit test fixtures.
    if (lease.owner == null || check == null) return;
    var granted = false;
    try {
      granted = await check();
    } catch (_) {
      // A failed access probe is not permission to use the ordinary provider.
    }
    if (mounted && lease.isCurrent && probe == _ragProbeId) {
      setState(() {
        _ragChecking = false;
        _ragLease = granted ? lease : null;
      });
    }
  }

  Future<void> _initChat() async {
    final lease = _draftLease;
    final service = _aiService;
    final request = _requestId;
    if (mounted) {
      setState(() {
        _historyLoading = true;
        _historyLoadFailed = false;
        _lastError = null;
      });
    }
    try {
      await service.loadHistory();
    } catch (error) {
      if (mounted && lease.isCurrent) {
        setState(() {
          // After a failed history load, a retry is a recovery action, not
          // consent to automatically submit the entry prompt.
          _initialPromptApplied = true;
          _historyLoading = false;
          _historyLoadFailed = true;
          _lastError = AiException.messageFor(error);
        });
      }
      return;
    }
    if (mounted && lease.isCurrent) {
      setState(() {
        _historyLoading = false;
      });
      if (request != _requestId) return;
      _scrollToBottom();

      // Nếu có initialPrompt được truyền vào từ màn trước
      if (!_initialPromptApplied &&
          widget.initialPrompt != null &&
          widget.initialPrompt!.trim().isNotEmpty) {
        _initialPromptApplied = true;
        final prompt = widget.initialPrompt!.trim();
        // Preserve ordinary entry's existing one-time auto-send only when
        // its draft was neither edited nor cleared. Materials never auto-send.
        if (_textController.text == prompt &&
            _canCompose &&
            widget.initialMode != 'studydeck_materials' &&
            _selectedMode != 'studydeck_materials') {
          _sendMessage(prompt, mode: widget.initialMode ?? _selectedMode);
        }
      }
    }
  }

  Future<void> _retryHistory() async {
    if (!mounted || !_draftLease.isCurrent || _historyLoading || _isLoading) {
      return;
    }
    // A cached service may already have a successful earlier load. Recovery
    // must read the current owner-scoped storage, not its old in-memory copy.
    _aiService = _createService();
    await _initChat();
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_onUserChanged);
    _sendingService?.cancelCurrentRequest();
    _textController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    final request = _requestId;
    final lease = _draftLease;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !lease.isCurrent || request != _requestId) return;
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage(String text, {String? mode}) async {
    if (_sharedMaterials ||
        !_canCompose ||
        text.trim().isEmpty ||
        aiTutorPromptTooLong(text) ||
        _isLoading ||
        _historyLoading ||
        _historyLoadFailed) {
      return;
    }

    final lease = _draftLease;
    final resolvedMode = mode ?? _selectedMode;
    if (!lease.isCurrent || resolvedMode != _selectedMode) return;
    if (resolvedMode == 'studydeck_materials' && !_ragAvailable) return;

    final request = ++_requestId;
    bool ownsRequest() =>
        mounted &&
        lease.isCurrent &&
        request == _requestId &&
        resolvedMode == _selectedMode;

    final messageText = text.trim();
    // A cancelled service can still be busy until its transport completes.
    final service = _createService();
    // Keep a newer draft when retrying a different failed message.
    if (_textController.text.trim() == messageText) {
      _textController.clear();
    }
    final now = DateTime.now();
    setState(() {
      _sendingService = service;
      _pendingMessage = ChatMessageModel(
        id: 'pending_$request',
        text: messageText,
        isUser: true,
        timestamp: now,
        modeTag: resolvedMode,
      );
      _lastError = _failedPrompt = _failedMode = null;
    });
    _scrollToBottom();

    var readingHistory = true;
    try {
      await service.loadHistory();
      readingHistory = false;
      if (!ownsRequest()) return;
      await service.sendMessage(userText: messageText, modeTag: resolvedMode);
      if (ownsRequest()) _aiService = service;
    } catch (error) {
      if (!ownsRequest()) return;
      if (_textController.text.isEmpty) _textController.text = messageText;
      final refreshMaterialsAccess = !readingHistory &&
          resolvedMode == 'studydeck_materials' &&
          error is AiException &&
          error.code == AiErrorCode.insufficientContext;
      setState(() {
        // A fresh send may discover history corruption after the visible
        // screen loaded successfully. Fail closed until explicit recovery,
        // including if the send snapshot (rather than the first read) fails.
        _historyLoadFailed = readingHistory || error is AiHistoryReadException;
        _lastError = _historyLoadFailed
            ? const AiHistoryReadException().message
            : refreshMaterialsAccess
                ? 'Không gửi được câu hỏi theo học liệu. Bản nháp vẫn được giữ.'
                : AiException.messageFor(error);
        _failedPrompt = messageText;
        _failedMode = resolvedMode;
      });
      if (refreshMaterialsAccess) await _refreshRagAccess();
    } finally {
      if (ownsRequest()) {
        setState(() {
          _sendingService = null;
          _pendingMessage = null;
        });
        _scrollToBottom();
      }
    }
  }

  void _invalidateRequest() {
    ++_requestId;
    _sendingService?.cancelCurrentRequest();
    _sendingService = null;
    _pendingMessage = null;
  }

  void _onUserChanged() {
    if (!mounted || _draftLease.isCurrent) return;
    _invalidateRequest();
    _draftLease = UserScope.instance.capture();
    _aiService = _createService();
    _initialPromptApplied = true;
    _selectedMode = 'all';
    _ordinaryHistoryStarted = true;
    _sharedInitialPrompt = null;
    _inactiveDraft = '';
    _textController.clear();
    _lastError = null;
    _failedPrompt = _failedMode = null;
    _refreshRagAccess();
    _initChat();
  }

  void _selectMode(String mode, {String suggestion = ''}) {
    if (!_draftLease.isCurrent) {
      _onUserChanged();
      return;
    }
    if (!_hasOwner) return;
    const materials = 'studydeck_materials';
    // Suggestions already open before an account switch may outlive access.
    if (mode == materials && !_ragAvailable) return;
    _initialPromptApplied = true;
    if (mode != _selectedMode) _invalidateRequest();
    final switching = (_selectedMode == materials) != (mode == materials);
    if (_sharedLookup != null && switching) {
      // The source-only pane has an independent, ephemeral input/result. Never
      // copy its question or excerpt into ordinary chat or saved history.
      setState(() {
        _selectedMode = mode;
        _sharedInitialPrompt = null;
        _lastError = _failedPrompt = _failedMode = null;
      });
      if (mode != materials && !_ordinaryHistoryStarted) {
        _ordinaryHistoryStarted = true;
        _initChat();
      }
      return;
    }
    var text = suggestion;
    if (switching) {
      if (_inactiveDraft.isNotEmpty) {
        text = _inactiveDraft;
      }
      _inactiveDraft = _textController.text;
    }
    setState(() {
      if (_failedMode != null && _failedMode != mode) {
        _lastError = _failedPrompt = _failedMode = null;
      }
      _selectedMode = mode;
    });
    _textController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void _stopGeneration() {
    // A stopped request has not produced a completed exchange. Keep the
    // learner's question recoverable without replacing a draft typed since.
    final pending = _pendingMessage;
    if (!_draftLease.isCurrent) {
      _onUserChanged();
      return;
    }
    setState(() {
      _invalidateRequest();
      if (pending != null) {
        if (_textController.text.isEmpty) {
          _textController.text = pending.text;
        }
        _lastError = 'Đã dừng trả lời.';
        _failedPrompt = pending.text;
        _failedMode = pending.modeTag;
      }
    });
    _scrollToBottom();
  }

  void _confirmClearHistory() {
    if (!_hasOwner || _historyLoading || _isLoading) return;
    final lease = _draftLease;
    final request = _requestId;
    final service = _aiService;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Wrap(
          runSpacing: AppSpace.s8,
          children: [
            Icon(Icons.delete_outline_rounded,
                color: AppColors.of(context).primary,
                size: AppDimensions.iconMedium),
            const SizedBox(width: AppSpace.s8),
            Text(
              'Bắt đầu lại hội thoại?',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium!
                  .copyWith(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Text(
          'Toàn bộ lịch sử trò chuyện với AI Tutor sẽ được xoá để bắt đầu phiên học mới.',
          style: Theme.of(context).textTheme.bodyMedium!.copyWith(
              color: AppColors.of(context).onSurfaceVariant, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Huỷ',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium!
                    .copyWith(color: AppColors.of(context).onSurfaceVariant)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              if (!lease.isCurrent || request != _requestId) return;
              try {
                await service.clearHistory();
              } catch (_) {
                if (mounted && lease.isCurrent && request == _requestId) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('Chưa xóa được lịch sử. Vui lòng thử lại.'),
                  ));
                }
                return;
              }
              if (mounted && lease.isCurrent && request == _requestId) {
                setState(() {
                  _historyLoadFailed = false;
                  _lastError = _failedPrompt = _failedMode = null;
                });
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.of(ctx).primary,
              foregroundColor: AppColors.of(ctx).onPrimary,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button)),
            ),
            child: Text('Xóa lịch sử',
                style: Theme.of(ctx).textTheme.titleSmall!.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.of(ctx).onPrimary)),
          ),
        ],
      ),
    );
  }

  Future<void> _openLocalLookup() async {
    if (!mounted || _localLookupOpening) return;
    _localLookupOpening = true;
    _focusNode.unfocus();
    try {
      await showTutorLocalLookup(context, loadLookup: widget.localLookupLoader);
    } finally {
      _localLookupOpening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.centerOverview) {
      return AiCenterOverview(sharedLookup: widget.sharedLookup);
    }
    final messages = _sharedMaterials
        ? <ChatMessageModel>[]
        : [
            ..._aiService.messages,
            if (_draftLease.isCurrent && _pendingMessage != null) _pendingMessage!,
          ];
    // The composer must remain reachable when the keyboard consumes almost
    // all of a small/large-text viewport. Restore mode controls on dismissal.
    final compactKeyboard = MediaQuery.viewInsetsOf(context).bottom > 0 &&
        (MediaQuery.sizeOf(context).height < 640 ||
            MediaQuery.textScalerOf(context).scale(16) > 24);

    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: context.canPop()
            ? AppBackButton(onPressed: () => context.pop())
            : null,
        title: Text('AI Tutor', style: Theme.of(context).textTheme.titleMedium),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child:
              Divider(height: 1, color: AppColors.of(context).outlineVariant),
        ),
        actions: [
          if (!_sharedMaterials) ...[
            if (widget.localLookupLoader != null)
              IconButton(
                tooltip: 'Tra cứu học liệu (không gọi AI)',
                onPressed: _openLocalLookup,
                icon: const Icon(Icons.library_books_outlined)),
            IconButton(
                tooltip: 'Lịch sử hội thoại',
                onPressed: !_hasOwner || _historyLoading || _historyLoadFailed
                    ? null
                    : _showHistory,
                icon: const Icon(Icons.history_rounded)),
            IconButton(
                tooltip: 'Hội thoại mới',
                onPressed: !_hasOwner || _isLoading || _historyLoading
                    ? null
                    : messages.isEmpty && !_historyLoadFailed
                        ? () => _textController.clear()
                        : _confirmClearHistory,
                style: IconButton.styleFrom(
                    foregroundColor: AppColors.of(context).primary,
                    disabledForegroundColor:
                        AppColors.of(context).onSurfaceVariant),
                icon: const Icon(Icons.add_comment_outlined)),
          ],
        ],
      ),
      body: ResponsiveContent(
          child: SafeArea(
        child: Column(
          children: [
            if (!compactKeyboard) _buildModeSwitch(),
            if (_sharedMaterials)
              Expanded(
                child: SharedCatalogLookupPane(
                  key: ValueKey('shared-tutor-${_draftLease.generation}'),
                  service: _sharedLookup!,
                  scope: UserScope.instance,
                  accessLease: _ragLease,
                  checking: _ragChecking,
                  onRetryAccess: _refreshRagAccess,
                  initialPrompt: _sharedInitialPrompt,
                ),
              )
            else ...[
              // Chat Messages Area
              Expanded(
                child: _historyLoading
                    ? const Center(child: CustomLoading())
                    : _historyLoadFailed
                        ? SingleChildScrollView(
                            child: LearningStatePanel(
                                kind: LearningStateKind.error,
                                message: _lastError,
                                onRetry: _retryHistory))
                        : messages.isEmpty && !_isLoading
                            ? _buildEmptyState()
                            : ListView.builder(
                                keyboardDismissBehavior:
                                    ScrollViewKeyboardDismissBehavior.onDrag,
                                controller: _scrollController,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 16),
                                itemCount: messages.length + (_isLoading ? 1 : 0),
                                itemBuilder: (context, index) {
                                  if (index == messages.length && _isLoading) {
                                    return _buildLoadingBubble();
                                  }
                                  final message = messages[index];
                                  return _buildMessageBubble(message);
                                },
                              ),
              ),

              // Bottom Input Bar
              _buildInputBar(),
            ],
          ],
        ),
      )),
    );
  }

  void _showHistory() {
    if (!_hasOwner || _historyLoading || _historyLoadFailed) return;
    final lease = _draftLease;
    final messages = _aiService.messages;
    showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (context) => DraggableScrollableSheet(
              expand: false,
              initialChildSize: .6,
              minChildSize: .3,
              maxChildSize: .9,
              builder: (context, controller) => ListenableBuilder(
                listenable: UserScope.instance,
                builder: (context, _) => ListView(
                  controller: controller,
                  padding: const EdgeInsets.all(AppSpace.s20),
                  children: [
                    Text('Lịch sử hội thoại',
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: AppSpace.s16),
                    if (!lease.isCurrent)
                      const Text('Phiên đăng nhập đã thay đổi.')
                    else if (messages.isEmpty)
                      const Text('Chưa có tin nhắn đã lưu.'),
                    for (final message in lease.isCurrent
                        ? messages
                        : const <ChatMessageModel>[])
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpace.s16),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(message.isUser ? 'Bạn' : 'StudyDeck AI',
                                  style:
                                      Theme.of(context).textTheme.titleSmall),
                              const SizedBox(height: AppSpace.s4),
                              SelectableText(message.text,
                                  style: Theme.of(context).textTheme.bodyMedium),
                              ..._buildCitations(message),
                            ]),
                      ),
                  ],
                ),
              ),
            ));
  }

  Widget _buildModeSwitch() {
    final materials = _selectedMode == 'studydeck_materials';
    final colors = AppColors.of(context);
    final type = Theme.of(context).textTheme;
    final ordinaryStatus = _ragChecking
        ? 'Đang kiểm tra quyền học liệu…'
        : 'Theo học liệu chưa khả dụng.';
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    Widget modeButton({
      required String label,
      required Key key,
      required bool selected,
      required VoidCallback? onPressed,
      bool locked = false,
    }) =>
        Semantics(
          selected: selected,
          child: Tooltip(
            message: locked ? ordinaryStatus : label,
            child: OutlinedButton(
              key: key,
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.s8, vertical: AppSpace.s8),
                backgroundColor:
                    selected ? colors.primaryContainer : colors.surface,
                disabledBackgroundColor:
                    selected ? colors.primaryContainer : colors.surface,
                foregroundColor: selected
                    ? colors.onPrimaryContainer
                    : colors.onSurface,
                side: BorderSide(
                    color: selected ? colors.primary : colors.outlineVariant),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (locked) ...[
                    const Icon(Icons.lock_outline_rounded, size: 14),
                    const SizedBox(width: AppSpace.s4),
                  ],
                  Flexible(child: Text(label, textAlign: TextAlign.center)),
                ],
              ),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpace.s16, AppSpace.s8, AppSpace.s16, AppSpace.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: modeButton(
                label: 'Hỏi đáp',
                key: const ValueKey('ai-tutor-mode-chat'),
                selected: !materials,
                onPressed: _hasOwner && !_isLoading
                    ? () {
                        if (materials) _selectMode('all');
                      }
                    : null,
              ),
            ),
            const SizedBox(width: AppSpace.s8),
            Expanded(
              child: modeButton(
                label: 'Theo học liệu',
                key: const ValueKey('ai-tutor-mode-materials'),
                selected: materials,
                locked: !_ragAvailable,
                onPressed: !_isLoading && _ragAvailable
                    ? () {
                        if (!materials) _selectMode('studydeck_materials');
                      }
                    : null,
              ),
            ),
          ]),
          if (!keyboardOpen && !_sharedMaterials && (materials || !_ragAvailable))
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      materials
                          ? _ragAvailable
                              ? _sharedMaterials
                                  ? 'Đang tra cứu học liệu StudyDeck'
                                  : 'Đang hỏi theo học liệu StudyDeck'
                              : _ragChecking
                                  ? 'Đang kiểm tra quyền học liệu…'
                                  : 'Học liệu chưa khả dụng. Bản nháp vẫn được giữ.'
                          : ordinaryStatus,
                      style: type.labelSmall,
                    ),
                  ),
                ),
                if ((widget.ragAccessCheck != null || _sharedLookup != null) &&
                    !_ragAvailable &&
                    !_ragChecking && _hasOwner && !_isLoading)
                  IconButton(
                    tooltip: 'Kiểm tra quyền',
                    onPressed: _refreshRagAccess,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _showSuggestions() async {
    if (_suggestionsSheetOpen ||
        !_canCompose ||
        _historyLoading ||
        _historyLoadFailed ||
        _isLoading) {
      return;
    }
    _focusNode.unfocus();
    final lease = _draftLease;
    final materials = _selectedMode == 'studydeck_materials';
    ModalRoute<void>? route;
    var closing = false;
    bool closeSheet() {
      final current = route;
      // Only this still-current sheet can be dismissed, once.
      if (closing ||
          current == null ||
          !current.isCurrent ||
          current.navigator == null) {
        return false;
      }
      closing = true;
      current.navigator!.pop();
      return true;
    }

    setState(() => _suggestionsSheetOpen = true);
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (sheetContext) {
          route = ModalRoute.of<void>(sheetContext);
          return FractionallySizedBox(
            heightFactor: .8,
            child: _buildEmptyState(
              closeSheet: closeSheet,
              sheetLease: lease,
              sheetMaterials: materials,
            ),
          );
        },
      );
      // The pop future resolves at the start of the exit animation. Keep
      // parent suggestion taps blocked until the overlay is actually gone.
      final dismissed = route;
      if (dismissed != null) await dismissed.completed;
    } finally {
      if (mounted) setState(() => _suggestionsSheetOpen = false);
    }
  }

  Widget _buildEmptyState({
    bool Function()? closeSheet,
    UserLease? sheetLease,
    bool? sheetMaterials,
  }) {
    final lease = sheetLease ?? _draftLease;
    final materials =
        sheetMaterials ?? (_selectedMode == 'studydeck_materials');
    bool canPick() =>
        mounted &&
        (closeSheet != null || !_suggestionsSheetOpen) &&
        lease.isCurrent &&
        lease.owner != null &&
        _canCompose &&
        !_historyLoading &&
        !_historyLoadFailed &&
        !_isLoading &&
        materials == (_selectedMode == 'studydeck_materials') &&
        (!materials || _ragAvailable);
    final type = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    final prompts = [
      (
        'Giải thích ngữ pháp',
        materials
            ? 'Phân biệt Present Perfect và Past Simple.'
            : 'Phân biệt Present Perfect và Past Simple giúp tôi.',
        'grammar',
        Icons.menu_book_outlined,
      ),
      if (!materials)
        (
          'Sửa câu tiếng Anh',
          'Giúp tôi sửa câu này và giải thích lỗi: ',
          'writing',
          Icons.edit_note_outlined,
        ),
      if (materials) ...[
        (
          'Dùng mạo từ a/an',
          'Khi nào dùng mạo từ a và an?',
          'grammar',
          Icons.menu_book_outlined,
        ),
        (
          'Phân biệt borrow/lend',
          'Phân biệt borrow và lend.',
          'general',
          Icons.style_outlined,
        ),
      ] else
        (
          'Từ vựng theo chủ đề',
          'Hướng dẫn tôi học từ vựng IELTS theo chủ đề.',
          'general',
          Icons.style_outlined,
        ),
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpace.s20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpace.s12),
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(AppRadius.card),
            ),
            child: Icon(Icons.auto_awesome_outlined,
                color: colors.primary, size: 24),
          ),
          const SizedBox(height: AppSpace.s12),
          Text('Bạn muốn hỏi gì?', style: type.headlineSmall),
          const SizedBox(height: AppSpace.s8),
          Text('Chọn gợi ý hoặc viết câu hỏi của bạn.',
              style: type.bodyMedium),
          const SizedBox(height: AppSpace.s16),
          Wrap(
            spacing: AppSpace.s8,
            runSpacing: AppSpace.s8,
            children: [
              for (final prompt in prompts)
                ActionChip(
                  avatar: Icon(prompt.$4, size: 16),
                  label: Text(prompt.$1),
                  onPressed: canPick()
                      ? () {
                          // A sheet opened for another account/provider may
                          // still have a live tap callback; never apply it.
                          final allowed = canPick();
                          if (closeSheet != null && !closeSheet()) return;
                          if (!allowed) return;
                          _selectMode(
                              materials ? 'studydeck_materials' : prompt.$3,
                              suggestion: prompt.$2);
                          _focusNode.requestFocus();
                        }
                      : null,
                ),
            ],
          ),
          const SizedBox(height: AppSpace.s12),
          Text('Câu trả lời AI có thể có sai sót.',
              style: type.bodySmall),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(ChatMessageModel message) {
    if (message.isUser) {
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.s20),
        child: LayoutBuilder(
            builder: (context, constraints) => Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    constraints:
                        BoxConstraints(maxWidth: constraints.maxWidth * .86),
                    padding: const EdgeInsets.all(AppSpace.s12),
                    decoration: BoxDecoration(
                        color: AppColors.of(context).primaryContainer,
                        borderRadius: BorderRadius.circular(AppRadius.card)),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Bạn',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium!
                                  .copyWith(
                                      color: AppColors.of(context).primary)),
                          const SizedBox(height: AppSpace.s4),
                          SelectableText(message.text,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyLarge!
                                  .copyWith(
                                      color: AppColors.of(context).onSurface)),
                        ]),
                  ),
                )),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(AppSpace.s8),
            decoration: BoxDecoration(
              color: AppColors.of(context).primaryContainer,
              borderRadius: BorderRadius.circular(AppRadius.input),
            ),
            child: Icon(Icons.auto_awesome_outlined,
                color: AppColors.of(context).onPrimaryContainer,
                size: AppDimensions.iconExtraSmall),
          ),
          const SizedBox(width: AppSpace.s8),
          Flexible(
            child: Text('StudyDeck AI',
                style: Theme.of(context).textTheme.titleSmall),
          ),
        ]),
        const SizedBox(height: AppSpace.s12),
        Container(
          padding: const EdgeInsets.all(AppSpace.s16),
          decoration: BoxDecoration(
            color: AppColors.of(context).surface,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border:
                Border.all(color: AppColors.of(context).outline, width: 1.5),
            boxShadow: const [AppColors.cardShadow],
          ),
          child: SelectionArea(
              child: _buildFormattedText(message.text, isUser: false)),
        ),
        ..._buildCitations(message),
      ]),
    );
  }

  List<Widget> _buildCitations(ChatMessageModel message) => [
        for (final citation in message.citations)
          TutorCitationTile(citation: citation),
      ];

  Widget _buildLoadingBubble() => const Padding(
        padding: EdgeInsets.symmetric(vertical: 14),
        child: CustomLoading(),
      );

  Widget _buildInputBar() {
    final hasOwner = _hasOwner;
    final available = _canCompose;
    final ready = available && !_historyLoading && !_historyLoadFailed;
    final canSend =
        ready && (_selectedMode != 'studydeck_materials' || _ragAvailable);
    // A retry belongs to the failure rendered with this control, not a
    // mutable prompt that may be cleared by a tap or replaced by a new owner.
    final retryLease = _draftLease;
    final retryRequest = _requestId;
    final retryPrompt = _failedPrompt;
    final retryMode = _failedMode;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final compact = keyboardOpen ||
        MediaQuery.sizeOf(context).height < 640 ||
        MediaQuery.textScalerOf(context).scale(16) > 24;
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.s20, vertical: AppSpace.s12),
      decoration: BoxDecoration(
          color: AppColors.of(context).surface,
          border: Border(
              top: BorderSide(color: AppColors.of(context).outlineVariant))),
      child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!hasOwner) ...[
              Semantics(
                liveRegion: true,
                child: Text('Đăng nhập để gửi câu hỏi cho AI Tutor.',
                    style: Theme.of(context).textTheme.bodySmall),
              ),
              const SizedBox(height: AppSpace.s8),
            ] else if (!available) ...[
              Text(
                  'AI Tutor hiện chưa khả dụng. Bạn có thể xem lịch sử đã lưu.',
                  style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: AppSpace.s8),
            ],
            if (_lastError != null && !_historyLoadFailed)
              Row(children: [
                Expanded(
                    child: Semantics(
                        liveRegion: true,
                        child: Text(_lastError!,
                            style: Theme.of(context).textTheme.bodySmall))),
                TextButton(
                    onPressed: canSend &&
                            !_isLoading &&
                            retryPrompt != null &&
                            retryMode != null
                        ? () {
                            if (!mounted ||
                                !retryLease.isCurrent ||
                                retryRequest != _requestId ||
                                retryPrompt != _failedPrompt ||
                                retryMode != _failedMode) {
                              return;
                            }
                            _sendMessage(retryPrompt, mode: retryMode);
                          }
                        : null,
                    child: const Text('Thử lại')),
              ]),
            TextField(
              controller: _textController,
              focusNode: _focusNode,
              enabled: available,
              onChanged: (_) => _initialPromptApplied = true,
              minLines: 1,
              maxLines: compact ? 2 : 4,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              hintLocales: const [Locale('vi'), Locale('en')],
              keyboardAppearance: Theme.of(context).brightness,
              textCapitalization: TextCapitalization.sentences,
              style: Theme.of(context).textTheme.bodyLarge,
              decoration: InputDecoration(
                hintText: _selectedMode == 'studydeck_materials'
                    ? 'Viết câu hỏi theo học liệu…'
                    : 'Viết câu hỏi của bạn…',
                prefixIcon: IconButton(
                  tooltip: 'Gợi ý câu hỏi',
                  onPressed: ready && !_isLoading && !_suggestionsSheetOpen
                      ? _showSuggestions
                      : null,
                  icon: const Icon(Icons.lightbulb_outline_rounded),
                ),
                contentPadding: const EdgeInsets.all(AppSpace.s12),
                suffixIcon: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _textController,
                  builder: (context, value, _) => IconButton(
                    key: const ValueKey('ai-chat-submit'),
                    tooltip: _isLoading ? 'Dừng trả lời' : 'Gửi câu hỏi',
                    onPressed: _isLoading
                        ? _stopGeneration
                        : canSend &&
                                value.text.trim().isNotEmpty &&
                                !aiTutorPromptTooLong(value.text)
                            ? () => _sendMessage(value.text)
                            : null,
                    icon: Icon(_isLoading
                        ? Icons.stop_rounded
                        : Icons.arrow_upward_rounded),
                  ),
                ),
              ),
            ),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _textController,
              builder: (context, value, _) =>
                  aiTutorPromptTooLong(value.text)
                      ? Semantics(
                          liveRegion: true,
                          child: Text(
                            AiChatPromptTooLongException.limitMessage,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        )
                      : const SizedBox.shrink(),
            ),
            if (!compact && available) ...[
              const SizedBox(height: AppSpace.s8),
              Text('AI hỗ trợ học tập, không thay thế đánh giá chính thức.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall),
            ],
          ]),
    );
  }

  Widget _buildFormattedText(String text, {required bool isUser}) {
    final defaultStyle = Theme.of(context).textTheme.bodyLarge!;

    if (isUser) {
      return Text(text, style: defaultStyle);
    }

    // Tách dòng để render danh sách và đoạn văn
    final lines = text.split('\n');
    final List<Widget> widgets = [];

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        widgets.add(const SizedBox(height: 6));
        continue;
      }

      // Loại bỏ hoàn toàn các dòng gạch nối ngang (--- hoặc *** hoặc ___)
      if (RegExp(r'^[-*_]{2,}$').hasMatch(trimmed)) {
        widgets.add(const SizedBox(height: 6));
        continue;
      }

      // Xử lý tiêu đề Markdown (### hoặc ##)
      if (line.startsWith('### ') ||
          line.startsWith('## ') ||
          line.startsWith('# ')) {
        final headingText = line.replaceAll(RegExp(r'^#+\s*'), '');
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Text(
              headingText,
              style: Theme.of(context).textTheme.titleMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).primary,
                  ),
            ),
          ),
        );
        continue;
      }

      // Xử lý gạch đầu dòng (- hoặc *)
      final isBullet =
          line.trimLeft().startsWith('- ') || line.trimLeft().startsWith('* ');
      final content = isBullet ? line.trimLeft().substring(2) : line;

      final spans = _parseMarkdownSpans(content, isUser: isUser);

      if (isBullet) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(left: 6, bottom: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '• ',
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).primary,
                      ),
                ),
                Expanded(
                    child: Text.rich(
                        TextSpan(children: spans, style: defaultStyle))),
              ],
            ),
          ),
        );
      } else {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Text.rich(TextSpan(children: spans, style: defaultStyle)),
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }

  List<TextSpan> _parseMarkdownSpans(String text, {required bool isUser}) {
    final List<TextSpan> spans = [];
    final pattern = RegExp(r'(\*\*.*?\*\*)|(\*.*?\*)|(`.*?`)');
    int lastIndex = 0;

    for (final match in pattern.allMatches(text)) {
      if (match.start > lastIndex) {
        spans.add(TextSpan(text: text.substring(lastIndex, match.start)));
      }

      final matchedText = match.group(0)!;
      if (matchedText.startsWith('**') &&
          matchedText.endsWith('**') &&
          matchedText.length >= 4) {
        spans.add(
          TextSpan(
            text: matchedText.substring(2, matchedText.length - 2),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        );
      } else if (matchedText.startsWith('*') &&
          matchedText.endsWith('*') &&
          matchedText.length >= 2) {
        spans.add(
          TextSpan(
            text: matchedText.substring(1, matchedText.length - 1),
            style: const TextStyle(fontStyle: FontStyle.italic),
          ),
        );
      } else if (matchedText.startsWith('`') &&
          matchedText.endsWith('`') &&
          matchedText.length >= 2) {
        spans.add(
          TextSpan(
            text: matchedText.substring(1, matchedText.length - 1),
            style: TextStyle(
              color: AppColors.of(context).onPrimaryContainer,
              backgroundColor: AppColors.of(context).primaryContainer,
              fontWeight: FontWeight.w500,
            ),
          ),
        );
      } else {
        spans.add(TextSpan(text: matchedText));
      }
      lastIndex = match.end;
    }

    if (lastIndex < text.length) {
      spans.add(TextSpan(text: text.substring(lastIndex)));
    }

    return spans;
  }
}
