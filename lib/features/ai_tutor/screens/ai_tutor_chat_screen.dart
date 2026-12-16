import '../../../shared/responsive/responsive_builder.dart';
import '../widgets/ai_center_overview.dart';
import '../services/ai_error.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../services/tts_service.dart';
import '../models/chat_message_model.dart';
import '../services/gemini_ai_tutor_service.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/learning_ui.dart';

class AiTutorChatScreen extends StatefulWidget {
  final String? initialPrompt;
  final String? initialMode;
  final bool centerOverview;

  const AiTutorChatScreen({
    super.key,
    this.initialPrompt,
    this.initialMode,
    this.centerOverview = false,
  });

  @override
  State<AiTutorChatScreen> createState() => _AiTutorChatScreenState();
}

class _AiTutorChatScreenState extends State<AiTutorChatScreen> {
  final GeminiAiTutorService _aiService = GeminiAiTutorService();
  final TtsService _ttsService = TtsService();
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();

  bool _isLoading = false;
  bool _historyLoading = true;
  bool _historyLoadFailed = false;
  bool _initialPromptApplied = false;
  String? _lastError, _failedPrompt, _failedMode;
  String? _currentlySpeakingId;
  String _selectedMode = 'all';

  // Danh sách câu hỏi gợi ý chuẩn theo 4 kỹ năng IELTS (Listening, Speaking, Reading, Writing)
  @override
  void initState() {
    super.initState();
    if (widget.centerOverview) return;
    _selectedMode = widget.initialMode ?? 'all';
    _ttsService.init();
    _ttsService.isSpeakingNotifier.addListener(_onTtsStateChanged);
    _initChat();
  }

  Future<void> _initChat() async {
    if (mounted) {
      setState(() {
        _historyLoading = true;
        _historyLoadFailed = false;
      });
    }
    try {
      await _aiService.loadHistory();
    } catch (error) {
      if (mounted) {
        setState(() {
          _historyLoading = false;
          _historyLoadFailed = true;
          _lastError = AiException.messageFor(error);
        });
      }
      return;
    }
    if (mounted) {
      setState(() {
        _historyLoading = false;
      });
      _scrollToBottom();

      // Nếu có initialPrompt được truyền vào từ màn trước
      if (!_initialPromptApplied &&
          widget.initialPrompt != null &&
          widget.initialPrompt!.trim().isNotEmpty) {
        _initialPromptApplied = true;
        final prompt = widget.initialPrompt!.trim();
        _textController.text = prompt;
        if (_aiService.isAvailable) {
          _sendMessage(prompt, mode: widget.initialMode ?? _selectedMode);
        }
      }
    }
  }

  @override
  void dispose() {
    _aiService.cancelCurrentRequest();
    _ttsService.isSpeakingNotifier.removeListener(_onTtsStateChanged);
    _ttsService.stop();
    _textController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onTtsStateChanged() {
    if (!_ttsService.isSpeaking && _currentlySpeakingId != null && mounted) {
      setState(() {
        _currentlySpeakingId = null;
      });
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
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
    if (!_aiService.isAvailable || text.trim().isEmpty || _isLoading) return;

    final messageText = text.trim();
    _textController.clear();

    setState(() {
      _isLoading = true;
      _lastError = null;
    });
    _scrollToBottom();

    try {
      await _aiService.sendMessage(
        userText: messageText,
        modeTag: mode ?? _selectedMode,
      );
    } catch (error) {
      if (mounted) {
        if (_textController.text.isEmpty) _textController.text = messageText;
        setState(() {
          _lastError = AiException.messageFor(error);
          _failedPrompt = messageText;
          _failedMode = mode ?? _selectedMode;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        _scrollToBottom();
      }
    }
  }

  void _stopGeneration() {
    _aiService.cancelCurrentRequest();
    if (mounted) {
      setState(() {
        _isLoading = false;
      });
      _scrollToBottom();
    }
  }

  Future<void> _toggleTts(String messageId, String text) async {
    if (_currentlySpeakingId == messageId) {
      // Đang phát âm câu này -> Dừng phát âm ngay lập tức
      await _ttsService.stop();
      if (mounted) {
        setState(() {
          _currentlySpeakingId = null;
        });
      }
    } else {
      // Dừng câu trước nếu đang phát
      await _ttsService.stop();
      if (!mounted) return;

      setState(() {
        _currentlySpeakingId = messageId;
      });

      // Loại bỏ các ký tự markdown và dấu gạch để giọng đọc tự nhiên
      final cleanedText = text
          .replaceAll(RegExp(r'\*\*|\*|#+|`'), '')
          .replaceAll(RegExp(r'\[.*?\]\(.*?\)'), '')
          .replaceAll(RegExp(r'^[-*_]{3,}$', multiLine: true), '')
          .trim();

      await _ttsService.speak(cleanedText);
    }
  }

  void _confirmClearHistory() {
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
              await _ttsService.stop();
              await _aiService.clearHistory();
              if (mounted) {
                setState(() {
                  _currentlySpeakingId = null;
                });
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.of(context).primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button)),
            ),
            child: Text('Xóa lịch sử',
                style: Theme.of(context)
                    .textTheme
                    .titleSmall!
                    .copyWith(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.centerOverview) return const AiCenterOverview();
    final messages = _aiService.messages;

    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: context.canPop()
            ? AppBackButton(onPressed: () {
                _ttsService.stop();
                context.pop();
              })
            : null,
        title: Text('AI Tutor', style: Theme.of(context).textTheme.titleMedium),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child:
              Divider(height: 1, color: AppColors.of(context).outlineVariant),
        ),
        actions: [
          IconButton(
              tooltip: 'Lịch sử hội thoại',
              onPressed: _showHistory,
              icon: const Icon(Icons.history_rounded)),
          IconButton(
              tooltip: 'Hội thoại mới',
              onPressed: _isLoading
                  ? null
                  : messages.isEmpty
                      ? () => _textController.clear()
                      : _confirmClearHistory,
              icon: Icon(Icons.add_comment_outlined,
                  color: AppColors.of(context).primary)),
        ],
      ),
      body: ResponsiveContent(
          child: SafeArea(
        child: Column(
          children: [
            // Chat Messages Area
            Expanded(
              child: _historyLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _historyLoadFailed
                      ? LearningStatePanel(
                          kind: LearningStateKind.error,
                          message: _lastError,
                          onRetry: _initChat)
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
        ),
      )),
    );
  }

  void _showHistory() {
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
              builder: (context, controller) => ListView(
                controller: controller,
                padding: const EdgeInsets.all(AppSpace.s20),
                children: [
                  Text('Lịch sử hội thoại',
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: AppSpace.s16),
                  if (messages.isEmpty) const Text('Chưa có tin nhắn đã lưu.'),
                  for (final message in messages)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpace.s16),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(message.isUser ? 'Bạn' : 'StudyDeck AI',
                                style: Theme.of(context).textTheme.titleSmall),
                            const SizedBox(height: AppSpace.s4),
                            SelectableText(message.text,
                                style: Theme.of(context).textTheme.bodyMedium),
                          ]),
                    ),
                ],
              ),
            ));
  }

  void _showSuggestions() {
    _focusNode.unfocus();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: .8,
        child: _buildEmptyState(fromSheet: true),
      ),
    );
  }

  Widget _buildEmptyState({bool fromSheet = false}) => SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpace.s20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.all(AppSpace.s16),
            decoration: BoxDecoration(
              color: AppColors.of(context).primaryContainer,
              borderRadius: BorderRadius.circular(AppRadius.card),
            ),
            child: Icon(Icons.auto_awesome_outlined,
                color: AppColors.of(context).primary, size: 32),
          ),
          const SizedBox(height: AppSpace.s16),
          Text('Bạn muốn luyện gì hôm nay?',
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: AppSpace.s8),
          Text(
              'Chọn một gợi ý hoặc viết câu hỏi của bạn. Bạn có thể sửa nội dung trước khi gửi.',
              style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: AppSpace.s24),
          for (final item in const [
            (
              'Giải thích ngữ pháp',
              'Phân biệt Present Perfect và Past Simple giúp tôi.',
              'grammar',
              Icons.menu_book_outlined
            ),
            (
              'Sửa câu tiếng Anh',
              'Giúp tôi sửa câu này và giải thích lỗi: ',
              'writing',
              Icons.edit_note_outlined
            ),
            (
              'Luyện hội thoại',
              'Hãy cùng tôi luyện hội thoại về một ngày đi học.',
              'speaking',
              Icons.forum_outlined
            ),
            (
              'Học từ vựng IELTS',
              'Hướng dẫn tôi học từ vựng IELTS theo chủ đề.',
              'general',
              Icons.style_outlined
            ),
          ]) ...[
            Card(
              margin: const EdgeInsets.only(bottom: AppSpace.s12),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: _aiService.isAvailable
                    ? () {
                        if (fromSheet) Navigator.of(context).pop();
                        setState(() => _selectedMode = item.$3);
                        _textController.text = item.$2;
                        _textController.selection =
                            TextSelection.collapsed(offset: item.$2.length);
                        _focusNode.requestFocus();
                      }
                    : null,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.s16),
                  child: Row(children: [
                    Icon(item.$4, color: AppColors.of(context).primary),
                    const SizedBox(width: AppSpace.s12),
                    Expanded(
                        child: Text(item.$1,
                            style: Theme.of(context).textTheme.titleSmall)),
                    const SizedBox(width: AppSpace.s8),
                    Icon(Icons.north_west_rounded,
                        size: 18,
                        color: AppColors.of(context).onSurfaceVariant),
                  ]),
                ),
              ),
            ),
          ],
          Text(
              'Câu trả lời AI có thể có sai sót. Hãy kiểm tra thông tin quan trọng.',
              style: Theme.of(context).textTheme.bodySmall),
        ]),
      );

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
          Icon(Icons.auto_awesome_outlined,
              color: AppColors.of(context).primary,
              size: AppDimensions.iconMedium),
          const SizedBox(width: AppSpace.s8),
          Text('StudyDeck AI', style: Theme.of(context).textTheme.titleSmall),
        ]),
        const SizedBox(height: AppSpace.s12),
        Container(
          padding: const EdgeInsets.all(AppSpace.s16),
          decoration: BoxDecoration(
            color: AppColors.of(context).surface,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: AppColors.of(context).outlineVariant),
          ),
          child: SelectionArea(
              child: _buildFormattedText(message.text, isUser: false)),
        ),
        const SizedBox(height: AppSpace.s8),
        Wrap(spacing: AppSpace.s8, children: [
          TextButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: message.text));
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Đã sao chép câu trả lời')));
              },
              icon: const Icon(Icons.copy_outlined,
                  size: AppDimensions.iconExtraSmall),
              label: const Text('Sao chép')),
          TextButton.icon(
              onPressed: () => _toggleTts(message.id, message.text),
              icon: Icon(
                  _currentlySpeakingId == message.id
                      ? Icons.stop_rounded
                      : Icons.volume_up_outlined,
                  size: AppDimensions.iconExtraSmall),
              label: Text(_currentlySpeakingId == message.id
                  ? 'Dừng phát âm'
                  : 'Phát âm')),
        ]),
      ]),
    );
  }

  Widget _buildLoadingBubble() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Wrap(
        runSpacing: AppSpace.s8,
        crossAxisAlignment: WrapCrossAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(right: 8, top: 2),
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: AppColors.of(context).primaryContainer,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(Icons.auto_awesome_rounded,
                color: AppColors.of(context).primary,
                size: AppDimensions.iconExtraSmall),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.of(context).surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.of(context).outlineVariant),
            ),
            child: Wrap(
              runSpacing: AppSpace.s8,
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(
                        AppColors.of(context).primary),
                  ),
                ),
                const SizedBox(width: AppSpace.s8),
                Text(
                  'AI Tutor đang soạn câu trả lời...',
                  style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                        color: AppColors.of(context).onSurfaceVariant,
                        fontStyle: FontStyle.italic,
                      ),
                ),
                const SizedBox(width: 10),
                InkWell(
                  onTap: _stopGeneration,
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Wrap(
                      runSpacing: AppSpace.s8,
                      children: [
                        const Icon(Icons.stop_rounded,
                            size: AppDimensions.iconExtraSmall,
                            color: Color(0xFFDC2626)),
                        const SizedBox(width: 3),
                        Text(
                          'Dừng',
                          style:
                              Theme.of(context).textTheme.labelMedium!.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFFDC2626),
                                  ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputBar() {
    final available = _aiService.isAvailable;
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
            if (!available) ...[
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
                    onPressed: available && !_isLoading && _failedPrompt != null
                        ? () => _sendMessage(_failedPrompt!, mode: _failedMode)
                        : null,
                    child: const Text('Thử lại')),
              ]),
            TextField(
              controller: _textController,
              focusNode: _focusNode,
              enabled: available,
              minLines: 1,
              maxLines: compact ? 2 : 4,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: 'Viết câu hỏi của bạn…',
                prefixIcon: IconButton(
                  tooltip: 'Gợi ý câu hỏi',
                  onPressed: available && !_isLoading ? _showSuggestions : null,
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
                        : available && value.text.trim().isNotEmpty
                            ? () => _sendMessage(value.text)
                            : null,
                    icon: Icon(_isLoading
                        ? Icons.stop_rounded
                        : Icons.arrow_upward_rounded),
                  ),
                ),
              ),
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
    final defaultStyle = Theme.of(context).textTheme.bodyLarge!.copyWith(
          height: 1.5,
          color: isUser ? Colors.white : AppColors.of(context).onSurface,
        );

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
            style: Theme.of(context)
                .textTheme
                .titleSmall!
                .copyWith(fontWeight: FontWeight.bold),
          ),
        );
      } else if (matchedText.startsWith('*') &&
          matchedText.endsWith('*') &&
          matchedText.length >= 2) {
        spans.add(
          TextSpan(
            text: matchedText.substring(1, matchedText.length - 1),
            style: Theme.of(context)
                .textTheme
                .bodyMedium!
                .copyWith(fontStyle: FontStyle.italic),
          ),
        );
      } else if (matchedText.startsWith('`') &&
          matchedText.endsWith('`') &&
          matchedText.length >= 2) {
        spans.add(
          TextSpan(
            text: matchedText.substring(1, matchedText.length - 1),
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
                  backgroundColor:
                      isUser ? Colors.black26 : const Color(0xFFF3F4F6),
                  fontFamily: 'monospace',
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
