import '../../../core/widgets/custom_loading.dart';
import '../../../shared/responsive/responsive_builder.dart';
import '../widgets/ai_center_overview.dart';
import '../widgets/tutor_citation_tile.dart';
import '../widgets/tutor_message_text.dart';
import '../widgets/tutor_local_lookup_sheet.dart';
import '../widgets/shared_catalog_lookup_pane.dart';
import '../services/shared_catalog_lookup_service.dart';
import '../services/shared_catalog_synthesis_service.dart';
import '../services/ai_error.dart';
import '../services/ai_gateway.dart';
import '../services/tutor_local_lookup.dart';
import '../../../core/storage/user_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../services/private_document_lookup.dart';
import '../services/private_document_ai_service.dart';
import '../services/tutor_request_session.dart';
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
  final bool unifiedComposer;
  @visibleForTesting
  final PrivateDocumentPicker? privateDocumentPicker;
  @visibleForTesting
  final PrivateDocumentAiService? documentAiService;
  @visibleForTesting
  final TutorRequestSession? requestSession;
  @visibleForTesting
  final Future<PrivateDocument> Function(PrivateDocumentInput)? privateDocumentParser;
  @visibleForTesting
  final Future<bool> Function()? ragAccessCheck;

  @visibleForTesting
  final AiGateway? testGateway;

  @visibleForTesting
  final Future<TutorLocalLookup> Function()? localLookupLoader;

  @visibleForTesting
  final SharedCatalogLookupService? sharedLookup;
  @visibleForTesting
  final SharedCatalogSynthesisService? sharedSynthesis;

  const AiTutorChatScreen({
    super.key,
    this.initialPrompt,
    this.initialMode,
    this.centerOverview = false,
    this.unifiedComposer = false,
    this.privateDocumentPicker,
    this.documentAiService,
    this.requestSession,
    this.privateDocumentParser,
    this.ragAccessCheck,
    this.testGateway,
    this.localLookupLoader,
    this.sharedLookup,
    this.sharedSynthesis,
  });

  @override
  State<AiTutorChatScreen> createState() => _AiTutorChatScreenState();
}

class _InlineSourceExchange {
  const _InlineSourceExchange({
    required this.question,
    required this.timestamp,
    required this.local,
    required this.message,
    this.filename,
    this.aiText,
    this.aiTruncated = false,
    this.localCitations = const [],
    this.catalogCitations = const [],
  });
  final String question;
  final DateTime timestamp;
  final bool local;
  final String message;
  final String? filename;
  final String? aiText;
  final bool aiTruncated;
  final List<PrivateDocumentCitation> localCitations;
  final List<SharedCatalogCitation> catalogCitations;
}

class _AiTutorChatScreenState extends State<AiTutorChatScreen> {
  GeminiAiTutorService _createService() => widget.testGateway == null
      ? GeminiAiTutorService()
      : GeminiAiTutorService.forTesting(widget.testGateway!);
  late GeminiAiTutorService _aiService = _createService();
  late final _background = widget.requestSession ?? TutorRequestSession.shared;
  late final _documentAi = widget.documentAiService ?? PrivateDocumentAiService.supabase();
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
  PrivateDocument? _privateDocument;
  PrivateDocumentInput? _providerDocument;
  bool get _hasAttachedDocument => _privateDocument != null || _providerDocument != null;
  final _inlineSources = <_InlineSourceExchange>[];
  final _unavailableCitations = <String>{};
  bool _sourceBusy = false, _pickingDocument = false, _forcedSource = false;
  int _sourceEpoch = 0;
  String _ordinaryDraft = '';
  String? _sourceNotice;
  bool get _canPickDocument => supportsPrivateDocumentPicker || widget.privateDocumentPicker != null;
  bool get _unified => widget.unifiedComposer;
  bool get _inlineBusy => _sourceBusy || _pickingDocument;
  bool _catalogIntent(String text) => _forcedSource || RegExp(
      r'\bhọc liệu StudyDeck\b', caseSensitive: false).hasMatch(text);
  bool _sourceIntent(String text) => _hasAttachedDocument || _catalogIntent(text);

  // Danh sách câu hỏi gợi ý chuẩn theo 4 kỹ năng IELTS (Listening, Speaking, Reading, Writing)
  @override
  void initState() {
    super.initState();
    if (widget.centerOverview) return;
    _forcedSource = _unified && widget.initialMode == 'studydeck_materials';
    _selectedMode = _forcedSource ? 'all' : widget.initialMode ?? 'all';
    _draftLease = UserScope.instance.capture();
    final initialPrompt = widget.initialPrompt?.trim();
    if (_sharedMaterials) {
      _initialPromptApplied = true;
      _sharedInitialPrompt = initialPrompt;
    } else if (initialPrompt != null && initialPrompt.isNotEmpty) {
      // Present the entry draft before async history/capability work, so
      // history completion never replaces an edit made while loading.
      _initialPromptApplied = _forcedSource || _selectedMode == 'studydeck_materials';
      _textController.value = TextEditingValue(
        text: initialPrompt,
        selection: TextSelection.collapsed(offset: initialPrompt.length),
      );
    }
    _restoreBackgroundState();
    _background.addListener(_onBackgroundChanged);
    if (!_sharedMaterials) {
      _ordinaryHistoryStarted = true;
      _initChat();
    }
    UserScope.instance.addListener(_onUserChanged);
    if (!_unified) _refreshRagAccess();
  }

  void _onBackgroundChanged() {
    if (!mounted || !_draftLease.isCurrent) return;
    setState(_restoreBackgroundState);
    _scrollToBottom();
  }

  void _restoreBackgroundState() {
    if (!_draftLease.isCurrent || widget.centerOverview) return;
    final job = _background.job;
    if (job?.file != null && job!.historySaved) {
      _aiService = job.documentHistory!;
    }
    if (job?.chat != null && !_sharedMaterials) {
      final wasSending = _sendingService;
      _sendingService = job!.running ? job.chat : null;
      _pendingMessage = job.running ? ChatMessageModel(
        id: 'pending_background', text: job.question, isUser: true,
        timestamp: job.timestamp, modeTag: job.mode) : null;
      if (job.running) { _selectedMode = job.mode; _initialPromptApplied = true; }
      if (job.question == widget.initialPrompt?.trim()) _initialPromptApplied = true;
      if (!job.running && job.error == null && identical(wasSending, job.chat)) {
        _aiService = job.chat!;
      }
      if (job.error != null) {
        _historyLoadFailed = job.historyFailed;
        _lastError = AiException.messageFor(job.error!);
        _failedPrompt = job.question; _failedMode = job.mode;
      }
    }
    if (_unified && (_background.file != null || _background.picking ||
        _background.documentError != null || _providerDocument != null)) {
      _providerDocument = _background.file;
      _pickingDocument = _background.picking;
      _sourceBusy = job?.file != null && job!.running;
      _ordinaryDraft = _background.ordinaryDraft;
      _initialPromptApplied = true;
      if (_providerDocument != null) {
        _forcedSource = false;
        _textController.text = _background.documentDraft;
      }
      _inlineSources.removeWhere((entry) => entry.aiText != null);
      for (final completed in _background.documents) {
        if (completed.historySaved) continue;
        final answer = completed.reply!;
        _inlineSources.add(_InlineSourceExchange(question: completed.question,
          timestamp: completed.timestamp, local: true, filename: completed.file!.filename,
          message: 'DeepSeek · Trả lời theo tài liệu', aiText: answer.text,
          aiTruncated: answer.truncated));
      }
      if (_inlineSources.length > 30) _inlineSources.removeRange(0, _inlineSources.length - 30);
      final error = _background.documentError;
      _sourceNotice = job?.historyError != null
          ? 'Đã nhận câu trả lời nhưng chưa lưu được lịch sử trên thiết bị.'
          : error is PrivateDocumentAiException ? error.message
          : error is AiHistoryReadException ? error.message
          : error != null ? 'Không đọc được tệp. Chọn .txt UTF-8 hoặc .docx, tối đa 5 MB.'
          : _background.documents.any((entry) => entry.reply!.cleanupPending)
              ? 'Bản sao trên DeepSeek sẽ tự hết hạn trong tối đa 1 giờ.' : null;
    } else if (_textController.text.isEmpty && widget.initialPrompt == null) {
      _textController.text = _background.chatDraft;
    }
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
        _restoreBackgroundState();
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
            _selectedMode != 'studydeck_materials' &&
            (!_unified || !_sourceIntent(prompt))) {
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
    _background.cancelChat();
    _aiService = _createService();
    await _initChat();
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_onUserChanged);
    if (!widget.centerOverview) _background.removeListener(_onBackgroundChanged);
    if (!widget.centerOverview && _draftLease.isCurrent) {
      if (_providerDocument != null) {
        _background.documentDraft = _textController.text;
      } else {
        _background.chatDraft = _textController.text;
      }
    }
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
    if ((_unified && (_sourceIntent(text) || _inlineBusy)) ||
        _sharedMaterials ||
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

    TutorRequestJob? job;
    try {
      _background.chatDraft = _textController.text;
      job = _background.sendChat(service, messageText, resolvedMode);
      await job.done;
      if (job.error != null) throw job.error!;
      if (ownsRequest()) _aiService = service;
    } catch (error) {
      if (!ownsRequest()) return;
      if (_textController.text.isEmpty) _textController.text = messageText;
      final refreshMaterialsAccess = job != null && !job.historyFailed &&
          resolvedMode == 'studydeck_materials' &&
          error is AiException &&
          error.code == AiErrorCode.insufficientContext;
      setState(() {
        // A fresh send may discover history corruption after the visible
        // screen loaded successfully. Fail closed until explicit recovery,
        // including if the send snapshot (rather than the first read) fails.
        _historyLoadFailed = (job?.historyFailed ?? true) || error is AiHistoryReadException;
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
    _background.cancelChat();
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
    ++_sourceEpoch;
    _privateDocument = null;
    _providerDocument = null;
    _inlineSources.clear();
    _unavailableCitations.clear();
    _sourceBusy = _pickingDocument = _forcedSource = false;
    _ordinaryDraft = '';
    _sourceNotice = null;
    _textController.clear();
    _lastError = null;
    _failedPrompt = _failedMode = null;
    if (!_unified) _refreshRagAccess();
    _initChat();
  }

  void _selectMode(String mode, {String suggestion = ''}) {
    if (!_draftLease.isCurrent) {
      _onUserChanged();
      return;
    }
    if (!_hasOwner || (_unified && (_hasAttachedDocument || _inlineBusy || _forcedSource))) return;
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
    if (!_hasOwner || _historyLoading || _isLoading || _inlineBusy) return;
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
              'Xóa toàn bộ lịch sử hội thoại?',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium!
                  .copyWith(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Text(
          'Toàn bộ lịch sử AI Tutor đã lưu sẽ bị xóa. Không thể hoàn tác.',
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
                _background.cancelChat();
                await service.clearHistory();
                if (!lease.isCurrent || !mounted) return;
                _background.clearCompletedDocuments();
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

  Future<void> _pickDocument(UserLease lease) async {
    if (!mounted || !lease.isCurrent || !_hasOwner || !_canPickDocument ||
        _isLoading || _inlineBusy) {
      return;
    }
    if (_documentAi.enabled) {
      if (!_hasAttachedDocument) _background.ordinaryDraft = _forcedSource ? '' : _textController.text;
      await _background.pick(widget.privateDocumentPicker ?? pickPrivateDocument);
      return;
    }
    final epoch = ++_sourceEpoch;
    setState(() { _pickingDocument = true; _sourceNotice = null; });
    try {
      final input = await (widget.privateDocumentPicker ?? pickPrivateDocument)();
      if (!mounted || !lease.isCurrent || epoch != _sourceEpoch || input == null) return;
      final PrivateDocument? parsed;
      if (_documentAi.enabled) {
        validatePrivateDocumentFile(input);
        if (input.bytes.isEmpty) throw const PrivateDocumentException(PrivateDocumentError.empty);
        parsed = null;
      } else {
        parsed = await (widget.privateDocumentParser ?? PrivateDocument.parseAsync)(input);
      }
      if (!mounted || !lease.isCurrent || epoch != _sourceEpoch) return;
      setState(() {
        if (!_hasAttachedDocument) {
          _ordinaryDraft = _forcedSource ? '' : _textController.text;
        }
        _privateDocument = parsed;
        _providerDocument = _documentAi.enabled ? input : null;
        _forcedSource = false;
        _inlineSources.removeWhere((entry) => entry.local);
        _textController.clear();
        _initialPromptApplied = true;
        _sourceNotice = null;
        _lastError = _failedPrompt = _failedMode = null;
      });
    } catch (error) {
      if (mounted && lease.isCurrent && epoch == _sourceEpoch) {
        final kind = error is PrivateDocumentException ? error.kind : null;
        setState(() => _sourceNotice = switch (kind) {
          PrivateDocumentError.noText => 'PDF không có văn bản đọc được.',
          PrivateDocumentError.encrypted => 'Không đọc được PDF có mật khẩu.',
          PrivateDocumentError.oversized => 'Tệp vượt quá $privateDocumentMaxSizeLabel.',
          PrivateDocumentError.tooComplex => 'Nội dung quá dài hoặc phức tạp. Hãy chia nhỏ tài liệu.',
          PrivateDocumentError.invalidText => 'TXT không phải văn bản UTF-8 hợp lệ. Hãy lưu lại tệp dưới dạng UTF-8.',
          PrivateDocumentError.invalidDocument => 'Tài liệu không hợp lệ hoặc có thành phần chưa được hỗ trợ. Với DOCX, hãy thử xuất thành .txt UTF-8.',
          PrivateDocumentError.empty => 'Tệp không có nội dung văn bản để tra cứu.',
          _ => kIsWeb
              ? 'Không đọc được tệp. Chọn .txt UTF-8, .docx hoặc PDF có văn bản, tối đa $privateDocumentMaxSizeLabel.'
              : 'Không đọc được tệp. Chọn .txt UTF-8 hoặc .docx, tối đa $privateDocumentMaxSizeLabel.',
        });
      }
    } finally {
      if (mounted && lease.isCurrent && epoch == _sourceEpoch) {
        setState(() => _pickingDocument = false);
      }
    }
  }

  void _detachDocument(UserLease lease) {
    if (!mounted || !lease.isCurrent || !_hasOwner || _inlineBusy) return;
    ++_sourceEpoch;
    if (_providerDocument != null) _background.removeDocument();
    setState(() {
      _privateDocument = null;
      _providerDocument = null;
      _inlineSources.removeWhere((entry) => entry.local);
      _sourceNotice = null;
      _textController.text = _ordinaryDraft;
      _ordinaryDraft = '';
    });
  }

  void _clearSourceContext(UserLease lease) {
    if (!mounted || !lease.isCurrent || _inlineBusy) return;
    setState(() {
      _forcedSource = false;
      _textController.clear();
      _sourceNotice = null;
    });
  }

  Future<void> _submitUnified(String raw, UserLease lease, int sourceEpoch) async {
    if (!mounted || !lease.isCurrent || !_hasOwner || _inlineBusy || _isLoading ||
        sourceEpoch != _sourceEpoch || raw != _textController.text) {
      return;
    }
    final question = raw.trim();
    if (question.isEmpty) return;
    if (!_sourceIntent(question)) {
      await _sendMessage(question);
      return;
    }
    final providerFile = _providerDocument;
    if (providerFile != null) {
      await _askPrivateDocumentAi(lease, providerFile, question);
      return;
    }
    if (question.length > privateDocumentMaxQuery) {
      setState(() => _sourceNotice = 'Câu hỏi học liệu tối đa 300 ký tự.');
      return;
    }
    final doc = _privateDocument;
    final epoch = ++_sourceEpoch;
    final now = DateTime.now();
    setState(() {
      _sourceBusy = true;
      _sourceNotice = null;
      _initialPromptApplied = true;
      _lastError = _failedPrompt = _failedMode = null;
    });
    _InlineSourceExchange result;
    var retainDraft = false;
    if (doc != null) {
      final hits = doc.search(question);
      result = _InlineSourceExchange(
        question: question, timestamp: now, local: true, filename: doc.filename,
        message: hits.isEmpty ? 'Không tìm thấy đoạn phù hợp trong tệp.'
            : 'Đoạn trích từ tệp của bạn',
        localCitations: hits,
      );
    } else {
      final service = _sharedLookup;
      final query = question.replaceFirst(
          RegExp(r'^(?:theo |trong )?học liệu StudyDeck\s*[:，,]?\s*',
              caseSensitive: false), '').trim();
      try {
        if (service == null || query.isEmpty) {
          retainDraft = true;
          result = _InlineSourceExchange(
            question: question, timestamp: now, local: false,
            message: service == null ? 'Học liệu StudyDeck chưa khả dụng.'
                : 'Hãy nhập nội dung cần tra cứu trong học liệu StudyDeck.',
          );
        } else {
          final available = await service.isAvailable();
          if (!mounted || !lease.isCurrent || epoch != _sourceEpoch) return;
          if (!available) {
            retainDraft = true;
            result = _InlineSourceExchange(
              question: question, timestamp: now, local: false,
              message: 'Học liệu StudyDeck chưa khả dụng. Hãy thử lại.',
            );
          } else {
            final reply = await service.lookup(query);
            result = _InlineSourceExchange(
              question: question, timestamp: now, local: false,
              message: reply.hasEvidence ? 'Đoạn trích từ học liệu StudyDeck'
                  : 'Chưa tìm thấy học liệu phù hợp.',
              catalogCitations: reply.citations,
            );
          }
        }
      } catch (_) {
        retainDraft = true;
        result = _InlineSourceExchange(
          question: question, timestamp: now, local: false,
          message: 'Không tra cứu được học liệu. Hãy thử lại.',
        );
      }
    }
    if (!mounted || !lease.isCurrent || epoch != _sourceEpoch ||
        !identical(doc, _privateDocument)) {
      return;
    }
    setState(() {
      _sourceBusy = false;
      _inlineSources.add(result);
      if (_inlineSources.length > 30) _inlineSources.removeAt(0);
      if (!retainDraft && _textController.text.trim() == question) _textController.clear();
    });
    _scrollToBottom();
  }

  Future<void> _askPrivateDocumentAi(
      UserLease lease, PrivateDocumentInput file, String question) async {
    if (_inlineBusy || !lease.isCurrent || !identical(file, _providerDocument)) return;
    if (question.length > 2000) {
      setState(() => _sourceNotice = 'Câu hỏi tối đa 2.000 ký tự.');
      return;
    }
    ++_sourceEpoch;
    _background.documentDraft = question;
    final job = _background.sendDocument(_documentAi, question);
    await job.done;
  }

  Future<void> _recheckInlineCitation(_InlineSourceExchange entry,
      SharedCatalogCitation citation, UserLease lease) async {
    final service = _sharedLookup;
    if (!mounted || !lease.isCurrent || service == null || _inlineBusy ||
        _isLoading || !_inlineSources.contains(entry)) {
      return;
    }
    final epoch = ++_sourceEpoch;
    setState(() { _sourceBusy = true; _sourceNotice = null; });
    SharedCatalogCitation? current;
    try {
      current = await service.openCitation(citation.reference);
    } catch (_) {
      // The original excerpt is not shown as available after a failed check.
    }
    if (!mounted || !lease.isCurrent || epoch != _sourceEpoch ||
        !_inlineSources.contains(entry)) {
      return;
    }
    final checked = current;
    setState(() {
      _sourceBusy = false;
      final id = citation.reference.chunkId;
      if (checked == null || !checked.reference.sameAs(citation.reference)) {
        _unavailableCitations.add(id);
        _sourceNotice = 'Nguồn không còn khả dụng.';
      } else {
        _unavailableCitations.remove(id);
        _sourceNotice = 'Đã kiểm tra lại nguồn.';
      }
    });
  }

  Widget _inlineSourceBubble(_InlineSourceExchange entry) {
    final colors = AppColors.of(context);
    final type = Theme.of(context).textTheme;
    final lease = _draftLease;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              padding: const EdgeInsets.all(AppSpace.s12),
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(AppRadius.card),
              ),
              child: Column(mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (entry.filename != null)
                    Text(entry.filename!, style: type.labelSmall),
                  Text(entry.question, style: type.bodyMedium),
                ]),
            ),
          ),
          const SizedBox(height: AppSpace.s8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.s12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(entry.message, style: type.titleSmall),
                  if (entry.aiText != null) ...[
                    const SizedBox(height: AppSpace.s8),
                    Text(entry.aiText!, style: type.bodyMedium),
                    if (entry.aiTruncated) ...[
                      const SizedBox(height: AppSpace.s8),
                      Text('Câu trả lời chưa đầy đủ do đạt giới hạn độ dài.',
                          style: type.labelSmall),
                    ],
                  ],
                  for (final citation in entry.localCitations) ...[
                    const SizedBox(height: AppSpace.s8),
                    SelectableText(citation.excerpt, style: type.bodyMedium),
                    Text('${citation.filename} · ${citation.locator}',
                        style: type.labelSmall),
                  ],
                  for (final citation in entry.catalogCitations) ...[
                    const SizedBox(height: AppSpace.s8),
                    Text(citation.title, style: type.titleSmall),
                    if (_unavailableCitations.contains(citation.reference.chunkId))
                      const Text('Nguồn không còn khả dụng.')
                    else ...[
                      SelectableText(citation.excerpt, style: type.bodyMedium),
                      Text('${citation.attribution} · ${citation.licenseId}', style: type.labelSmall),
                      SelectableText(citation.sourceUrl.toString(), style: type.labelSmall),
                    ],
                    TextButton(onPressed: _inlineBusy || _isLoading ? null :
                        () => _recheckInlineCitation(entry, citation, lease),
                        child: const Text('Kiểm tra lại nguồn')),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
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
    final timeline = <Object>[...messages];
    if (_unified && _draftLease.isCurrent) {
      // Preserve the original order of legacy messages without a timestamp.
      for (final entry in _inlineSources) {
        final next = timeline.indexWhere((item) => item is ChatMessageModel &&
            item.timestamp?.isAfter(entry.timestamp) == true);
        timeline.insert(next < 0 ? timeline.length : next, entry);
      }
    }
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
        shape: _unified ? const Border() : null,
        bottom: _unified ? null : PreferredSize(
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
                tooltip: 'Xóa lịch sử hội thoại',
                onPressed: !_hasOwner || _isLoading || _historyLoading ||
                        _inlineBusy ||
                        (messages.isEmpty && !_historyLoadFailed)
                    ? null
                    : _confirmClearHistory,
                style: IconButton.styleFrom(
                    foregroundColor: AppColors.of(context).primary,
                    disabledForegroundColor:
                        AppColors.of(context).onSurfaceVariant),
                icon: const Icon(Icons.delete_outline_rounded)),
          ],
        ],
      ),
      body: ResponsiveContent(
          child: SafeArea(
        child: Column(
          children: [
            if (!_unified && !compactKeyboard) _buildModeSwitch(),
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
                  synthesisService: widget.sharedSynthesis,
                ),
              )
            else ...[
              // Chat Messages Area
              Expanded(
                child: _historyLoading && (!_unified || timeline.isEmpty)
                    ? const Center(child: CustomLoading())
                    : _historyLoadFailed && (!_unified || timeline.isEmpty)
                        ? SingleChildScrollView(
                            child: LearningStatePanel(
                                kind: LearningStateKind.error,
                                message: _lastError,
                                onRetry: _retryHistory))
                        : timeline.isEmpty && !_isLoading && !_sourceBusy
                            ? _buildEmptyState()
                            : ListView.builder(
                                keyboardDismissBehavior:
                                    ScrollViewKeyboardDismissBehavior.onDrag,
                                controller: _scrollController,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 16),
                                itemCount: timeline.length + ((_isLoading || _sourceBusy) ? 1 : 0),
                                itemBuilder: (context, index) {
                                  if (index == timeline.length && (_isLoading || _sourceBusy)) {
                                    return _buildLoadingBubble();
                                  }
                                  final item = timeline[index];
                                  return item is ChatMessageModel
                                      ? _buildMessageBubble(item)
                                      : _inlineSourceBubble(item as _InlineSourceExchange);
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
                              TutorHistoryMessageText(
                                  message: message,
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
    if (_unified && (_hasAttachedDocument || _forcedSource)) {
      return Center(child: Text(_hasAttachedDocument
          ? 'Nhập câu hỏi về tệp đã chọn.'
          : 'Nhập câu hỏi cần tra học liệu StudyDeck.'));
    }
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
          Text(_unified ? 'Đính kèm tệp hoặc nhập “Học liệu StudyDeck: …” để tra nguồn.'
              : 'Chọn gợi ý hoặc viết câu hỏi của bạn.', style: type.bodyMedium),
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
                          TutorHistoryMessageText(message: message,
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
            child: Text(message.modeTag == 'private_document'
                ? 'DeepSeek · Trả lời theo tài liệu' : 'StudyDeck AI',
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
              child: message.modeTag == 'private_document'
                  ? TutorHistoryMessageText(message: message,
                      style: Theme.of(context).textTheme.bodyLarge)
                  : TutorFormattedText(message.text)),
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
    final lease = _draftLease;
    final sourceEpoch = _sourceEpoch;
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
            if (_unified && (_hasAttachedDocument || _forcedSource))
              Row(children: [
                Expanded(child: Text(
                  _providerDocument?.filename ?? _privateDocument?.filename ?? 'Học liệu StudyDeck',
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge,
                )),
                IconButton(
                  tooltip: 'Bỏ học liệu',
                  onPressed: _inlineBusy ? null : () {
                    if (_hasAttachedDocument) {
                      _detachDocument(lease);
                    } else {
                      _clearSourceContext(lease);
                    }
                  },
                  icon: const Icon(Icons.close_rounded),
                ),
              ]),
            if (_unified && _sourceNotice != null)
              Text(_sourceNotice!, style: Theme.of(context).textTheme.bodySmall),
            if (_unified && _background.job?.historyError != null)
              TextButton(
                  onPressed: _inlineBusy ? null : () async {
                    if (!mounted || !lease.isCurrent) return;
                    await _background.retryDocumentHistory();
                  },
                  child: const Text('Thử lưu lịch sử lại')),
            if (_unified && _privateDocument != null)
              Text('Chỉ tra cứu trong tệp · Không gửi đến AI',
                  style: Theme.of(context).textTheme.labelSmall),
            if (_unified && _providerDocument != null)
              Text('Bấm Gửi để gửi tệp và câu hỏi đến DeepSeek',
                  style: Theme.of(context).textTheme.labelSmall),
            TextField(
              controller: _textController,
              focusNode: _focusNode,
              enabled: _unified ? hasOwner && !_inlineBusy : available,
              onChanged: (text) {
                _initialPromptApplied = true;
                if (_providerDocument != null) {
                  _background.documentDraft = text;
                } else {
                  _background.chatDraft = text;
                }
              },
              minLines: 1,
              maxLines: compact ? 2 : 4,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              hintLocales: const [Locale('vi'), Locale('en')],
              keyboardAppearance: Theme.of(context).brightness,
              textCapitalization: TextCapitalization.sentences,
              style: Theme.of(context).textTheme.bodyLarge,
              decoration: InputDecoration(
                hintText: _unified ? 'Viết câu hỏi của bạn…' : _selectedMode == 'studydeck_materials'
                    ? 'Viết câu hỏi theo học liệu…'
                    : 'Viết câu hỏi của bạn…',
                prefixIcon: IconButton(
                  key: _unified ? const ValueKey('ai-tutor-attachment') : null,
                  tooltip: _unified
                      ? (_canPickDocument ? (kIsWeb ? 'Tải tài liệu .txt/.docx/.pdf' : 'Tải tài liệu .txt/.docx') : 'Tải tài liệu chưa hỗ trợ trên thiết bị này')
                      : 'Gợi ý câu hỏi',
                  onPressed: _unified
                      ? (_canPickDocument && hasOwner && !_isLoading && !_inlineBusy
                          ? () => _pickDocument(lease) : null)
                      : ready && !_isLoading && !_suggestionsSheetOpen
                          ? _showSuggestions : null,
                  icon: Icon(_unified ? Icons.attach_file_rounded : Icons.lightbulb_outline_rounded),
                ),
                contentPadding: const EdgeInsets.all(AppSpace.s12),
                suffixIcon: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _textController,
                  builder: (context, value, _) => IconButton(
                    key: const ValueKey('ai-chat-submit'),
                    tooltip: _isLoading ? 'Dừng trả lời' : 'Gửi câu hỏi',
                    onPressed: _unified && _inlineBusy
                        ? null
                        : _isLoading
                            ? _stopGeneration
                            : (_unified
                                ? hasOwner && (_sourceIntent(value.text) || ready)
                                : canSend) &&
                                value.text.trim().isNotEmpty &&
                                !aiTutorPromptTooLong(value.text)
                            ? () => _unified
                                ? _submitUnified(value.text, lease, sourceEpoch)
                                : _sendMessage(value.text)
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
            if (!_unified && !compact && available) ...[
              const SizedBox(height: AppSpace.s8),
              Text('AI hỗ trợ học tập, không thay thế đánh giá chính thức.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall),
            ],
          ]),
    );
  }
}
