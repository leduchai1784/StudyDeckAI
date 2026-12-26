import '../../../core/storage/user_scope.dart';
import '../../../core/widgets/custom_loading.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/responsive/responsive_builder.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../models/edu_word.dart';
import '../../../models/user_custom_deck.dart';
import '../../../services/flashcard_progress_service.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../widgets/personal_deck_palette.dart';

class PersonalDecksScreen extends StatefulWidget {
  const PersonalDecksScreen({super.key});

  @override
  State<PersonalDecksScreen> createState() => _PersonalDecksScreenState();
}

class _PersonalDecksScreenState extends State<PersonalDecksScreen> {
  final _lease = UserScope.instance.capture();
  final FlashcardProgressService _progressService = FlashcardProgressService();
  bool get _authorized => _lease.owner != null && _lease.isCurrent;
  int _readVersion = 0;

  bool _isLoading = true;
  bool _loadError = false;
  List<UserCustomDeck> _decks = [];
  Map<String, List<EduWord>> _wordsByDeck = {};
  Map<String, int>? _reviewedByDeck;
  bool _navigating = false;
  bool _editing = false;

  final List<Color> _presetColors = [
    const Color(0xff136276),
    AppTheme.tintIndigoText,
    AppTheme.tintGreenText, // 0xFF0F9D58 (Green)
    AppTheme.tintAmberText, // 0xFFB45309 (Amber)
    AppColors.primary, // Stable user-selected deck color, independent of theme.
    AppTheme.brandSuccess, // 0xFF10B981 (Success Emerald)
  ];

  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_scopeChanged);
    _loadDecksAndWords();
  }

  void _scopeChanged() {
    if (!mounted || _authorized) return;
    ++_readVersion;
    ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
    setState(() {
      _decks = [];
      _wordsByDeck = {};
      _reviewedByDeck = null;
      _isLoading = false;
      _loadError = false;
    });
  }

  @override
  void dispose() {
    ++_readVersion;
    UserScope.instance.removeListener(_scopeChanged);
    super.dispose();
  }

  Future<void> _loadDecksAndWords() async {
    if (!mounted || !_authorized) return;
    final version = ++_readVersion;
    bool current() => mounted && _authorized && version == _readVersion;
    setState(() {
      _isLoading = true;
      _loadError = false;
    });

    try {
      final service = _progressService;
      final decks = await service.getCustomDecks(strict: true);
      if (!current()) return;
      final allCustomWords = await service.getCustomWords(strict: true);
      if (!current()) return;

      final Map<String, List<EduWord>> map = {};
      for (final deck in decks) {
        map[deck.id] = allCustomWords
            .where((w) => (w.customDeckId ?? 'default_personal') == deck.id)
            .toList();
      }

      final reviewed = await service.getVerifiedPersonalReviewedCounts({
        for (final entry in map.entries)
          entry.key: entry.value.map((word) => word.id).toSet(),
      });
      if (current()) {
        setState(() {
          _reviewedByDeck = reviewed;
          _decks = decks;
          _wordsByDeck = map;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (current()) {
        setState(() {
          _isLoading = false;
          _loadError = true;
        });
      }
    }
  }

  Future<void> _showCreateDeckSheet([UserCustomDeck? deckToEdit]) async {
    if (!_authorized || _editing || _navigating || _isLoading) return;
    setState(() => _editing = true);
    try {
      final saved = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        isDismissible: false,
        enableDrag: false,
        useSafeArea: true,
        backgroundColor: AppColors.of(context).surfaceContainerLowest,
        builder: (_) => _DeckEditorSheet(
          lease: _lease,
          service: _progressService,
          deck: deckToEdit,
          presetColors: _presetColors,
        ),
      );
      if (saved == true && mounted && _authorized) await _loadDecksAndWords();
    } finally {
      if (mounted && _authorized) setState(() => _editing = false);
    }
  }

  Future<void> _navigateToAddWord([String? deckId]) async {
    if (!_authorized || _navigating || _editing || _isLoading) return;
    setState(() => _navigating = true);
    try {
      await context.push<bool>(
        '/create-flashcard',
        extra: {'preselectedDeckId': deckId},
      );
      // Creating a deck from the add-word form may persist even if the form
      // is later cancelled. Always refresh this exact account on return.
      if (mounted && _authorized) await _loadDecksAndWords();
    } finally {
      if (mounted && _authorized) setState(() => _navigating = false);
    }
  }

  Future<void> _reviewDeck(UserCustomDeck deck, List<EduWord> words) async {
    if (!_authorized || _navigating || _editing || _isLoading) return;
    if (words.isEmpty) {
      await _navigateToAddWord(deck.id);
      return;
    }
    setState(() => _navigating = true);
    try {
      // Re-read the exact source rather than entering on the displayed
      // snapshot if a different view changed its membership.
      final decks = await _progressService.getCustomDecks(strict: true);
      final freshDeck = decks.where((item) => item.id == deck.id).firstOrNull;
      final fresh = (await _progressService.getCustomWords(strict: true))
          .where((word) => (word.customDeckId ?? 'default_personal') == deck.id)
          .toList();
      if (!mounted || !_authorized ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      if (freshDeck == null || fresh.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Bộ thẻ đã thay đổi. Hãy kiểm tra lại danh sách.'),
        ));
        await _loadDecksAndWords();
        return;
      }
      await context.push(
        '/flashcard-review',
        extra: {
          'level': 'PERSONAL',
          'personalDeckId': freshDeck.id,
          'personalLease': _lease,
          'levelTitle': freshDeck.name,
          'mode': 'study',
          'customWords': fresh,
        },
      );
      if (mounted && _authorized) await _loadDecksAndWords();
    } catch (_) {
      if (mounted && _authorized) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Chưa xác nhận được bộ thẻ. Vui lòng thử lại.'),
        ));
      }
    } finally {
      if (mounted && _authorized) setState(() => _navigating = false);
    }
  }

  Future<void> _confirmDeleteDeck(UserCustomDeck deck) async {
    if (!_authorized || _editing || _navigating || _isLoading ||
        _decks.length < 2) {
      return;
    }
    final words = _wordsByDeck[deck.id] ?? [];
    setState(() => _editing = true);
    try {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => ListenableBuilder(
        listenable: UserScope.instance,
        builder: (context, _) => !_authorized
            ? AlertDialog(
                content: const Text('Phiên đăng nhập đã thay đổi.'),
                actions: [TextButton(onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Đóng'))],
              )
            : AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.hero)),
        title: Text('Xoá bộ thẻ "${deck.name}"?'),
        content: Text(
          words.isNotEmpty
              ? 'Bộ thẻ này có ${words.length} từ. Xoá bộ thẻ khỏi danh sách; từ và kết quả học cũ vẫn được giữ trên thiết bị.'
              : 'Xoá bộ thẻ khỏi danh sách? Kết quả học cũ vẫn được giữ.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Huỷ'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.of(context).error,
              foregroundColor: AppColors.of(context).onError,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button)),
            ),
            child: const Text('Xoá'),
          ),
        ],
            ),
      ),
    );

    if (confirmed == true && mounted && _authorized) {
      try {
        await _progressService.deleteCustomDeck(deck.id);
        await _loadDecksAndWords();
      } catch (_) {
        if (mounted && _authorized) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content:
                  Text('Không thể xoá bộ thẻ trên thiết bị. Vui lòng thử lại.'),
            ),
          );
        }
      }
    }
    } finally {
      if (mounted && _authorized) setState(() => _editing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        elevation: 0,
        backgroundColor: AppColors.of(context).surface,
        leading: AppBackButton(
          onPressed: () {
            if (context.canPop()) {
              context.pop(true);
            } else {
              context.go('/learning');
            }
          },
        ),
        title: Text(
          'Bộ thẻ của bạn',
          style: Theme.of(context).textTheme.titleLarge!.copyWith(
                color: AppColors.of(context).onSurface,
                fontWeight: FontWeight.bold,
              ),
        ),
        centerTitle: false,
      ),
      body: ResponsiveContent(
          child: !_authorized
              ? const LearningStatePanel(kind: LearningStateKind.unauthorized)
              : _isLoading
              ? const Center(child: CustomLoading())
              : _loadError
                  ? LearningStatePanel(
                      kind: LearningStateKind.error,
                      message: 'Không thể tải danh sách bộ thẻ trên thiết bị.',
                      onRetry: _loadDecksAndWords,
                    )
                  : SafeArea(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.all(AppSpace.pagePadding(
                            MediaQuery.sizeOf(context).width)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Use the shared responsive grid for large text.
                            LearningGrid(
                              compact: true,
                              children: [
                                ElevatedButton.icon(
                                    onPressed: _editing || _navigating ? null : () => _showCreateDeckSheet(),
                                    icon: const Icon(Icons.add_rounded,
                                        size: AppDimensions.iconSmall),
                                    label: const Text('Tạo Deck mới'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor:
                                          AppColors.of(context).primary,
                                      foregroundColor:
                                          AppColors.of(context).onPrimary,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 12),
                                      shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                              AppRadius.button)),
                                    ),
                                  ),
                                OutlinedButton.icon(
                                    onPressed: _editing || _navigating ? null : () => _navigateToAddWord(),
                                    icon: const Icon(Icons.post_add_rounded,
                                        size: AppDimensions.iconSmall),
                                    label: const Text('Thêm từ vựng'),
                                    style: OutlinedButton.styleFrom(
                                      side: BorderSide(
                                          color: AppColors.of(context)
                                              .outlineVariant),
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 12),
                                      shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                              AppRadius.button)),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 22),

                            // Section Title
                            Text(
                              '${_decks.length} bộ thẻ · Trên thiết bị này',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium!
                                  .copyWith(
                                    fontWeight: FontWeight.bold,
                                    color:
                                        AppColors.of(context).onSurfaceVariant,
                                    letterSpacing: 0.8,
                                  ),
                            ),
                            const SizedBox(height: AppSpace.s12),

                            // Decks List
                            if (_decks.isEmpty)
                              const Center(
                                child: Padding(
                                  padding: EdgeInsets.all(40.0),
                                  child: Text(
                                      'Chưa có bộ thẻ nào. Hãy bấm "Tạo Deck mới" bên trên!'),
                                ),
                              )
                            else
                              ListView.separated(
                                physics: const NeverScrollableScrollPhysics(),
                                shrinkWrap: true,
                                itemCount: _decks.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: AppSpace.s12),
                                itemBuilder: (context, index) {
                                  final deck = _decks[index];
                                  final words = _wordsByDeck[deck.id] ?? [];
                                  final reviewed = _reviewedByDeck?[deck.id];
                                  final deckColor =
                                      AppColors.deckAccent(deck.colorValue);
                                  final surface = AppColors.of(context).surface;
                                  final deckIconFill = deckTint(deckColor, surface, .15);
                                  final deckBadgeFill = deckTint(deckColor, surface, .12);

                                  return Container(
                                    decoration: BoxDecoration(
                                      color: AppColors.of(context).surface,
                                      borderRadius:
                                          BorderRadius.circular(AppRadius.card),
                                      border: Border.all(
                                          color: AppColors.of(context)
                                              .outlineVariant),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.all(16.0),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          // Deck Header Row
                                          Row(
                                            children: [
                                              Container(
                                                width: 38,
                                                height: 38,
                                                decoration: BoxDecoration(
                                                  color: deckIconFill,
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          AppRadius.small),
                                                ),
                                                child: Icon(
                                                    Icons
                                                        .folder_special_rounded,
                                                    color: readableDeckForeground(deckColor,
                                                        deckIconFill, minimum: 3),
                                                    size: AppDimensions
                                                        .iconMedium),
                                              ),
                                              const SizedBox(
                                                  width: AppSpace.s12),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      deck.name,
                                                      style: Theme.of(context)
                                                          .textTheme
                                                          .titleMedium!
                                                          .copyWith(
                                                            fontWeight:
                                                                FontWeight.bold,
                                                            color: AppColors.of(
                                                                    context)
                                                                .onSurface,
                                                          ),
                                                    ),
                                                    if (deck.description.isNotEmpty) ...[
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      deck.description,
                                                      style: Theme.of(context)
                                                          .textTheme
                                                          .bodySmall!
                                                          .copyWith(
                                                              color: AppColors.of(
                                                                      context)
                                                                  .onSurfaceVariant),
                                                    ),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                              PopupMenuButton<String>(
                                                icon: Icon(Icons.more_vert,
                                                    size:
                                                        AppDimensions.iconSmall,
                                                    color: AppColors.of(context)
                                                        .onSurfaceVariant),
                                                enabled: !_editing && !_navigating,
                                                onSelected: (val) {
                                                  if (val == 'edit') {
                                                    _showCreateDeckSheet(deck);
                                                  } else if (val == 'delete') {
                                                    _confirmDeleteDeck(deck);
                                                  }
                                                },
                                                itemBuilder: (context) => [
                                                  const PopupMenuItem(
                                                    value: 'edit',
                                                    child: Wrap(
                                                      runSpacing: AppSpace.s8,
                                                      children: [
                                                        Icon(
                                                            Icons.edit_outlined,
                                                            size: AppDimensions
                                                                .iconSmall),
                                                        SizedBox(
                                                            width: AppSpace.s8),
                                                        Text('Đổi tên & mô tả'),
                                                      ],
                                                    ),
                                                  ),
                                                  if (_decks.length > 1)
                                                    PopupMenuItem(
                                                      value: 'delete',
                                                      child: Wrap(
                                                        runSpacing: AppSpace.s8,
                                                        children: [
                                                          Icon(
                                                              Icons
                                                                  .delete_outline,
                                                              size: AppDimensions
                                                                  .iconSmall,
                                                              color: AppColors.of(
                                                                      context)
                                                                  .error),
                                                          const SizedBox(
                                                              width:
                                                                  AppSpace.s8),
                                                          Text('Xoá bộ thẻ',
                                                              style: Theme.of(
                                                                      context)
                                                                  .textTheme
                                                                  .bodyMedium!
                                                                  .copyWith(
                                                                      color: AppColors.of(
                                                                              context)
                                                                          .error)),
                                                        ],
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: AppSpace.s12),

                                          // Badge & Word Count Row
                                          Wrap(
                                            runSpacing: AppSpace.s8,
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: deckBadgeFill,
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          AppRadius.card),
                                                ),
                                                child: Text(
                                                  '${words.length} thẻ từ vựng',
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .labelMedium!
                                                      .copyWith(
                                                        color: readableDeckForeground(
                                                            deckColor, deckBadgeFill),
                                                        fontWeight:
                                                            FontWeight.bold,
                                                      ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (words.isNotEmpty) ...[
                                            const SizedBox(height: AppSpace.s8),
                                            Text(reviewed == null
                                                ? 'Chưa xác nhận được tiến độ'
                                                : '$reviewed/${words.length} thẻ đã xác nhận',
                                                style: Theme.of(context).textTheme.bodySmall),
                                            if (reviewed != null) ...[
                                              const SizedBox(height: AppSpace.s4),
                                              LinearProgressIndicator(
                                                key: ValueKey('personal-progress-${deck.id}'),
                                                value: reviewed / words.length,
                                                minHeight: 6,
                                                semanticsLabel: 'Tiến độ thẻ đã xác nhận',
                                              ),
                                            ],
                                          ],
                                          const SizedBox(height: 14),

                                          // Actions Row: [ Học bộ này ] + [ + Thêm từ ]
                                          LearningGrid(
                                            compact: true,
                                            children: [
                                              if (words.isNotEmpty)
                                              ElevatedButton.icon(
                                                onPressed: _editing || _navigating ? null : () =>
                                                    _reviewDeck(deck, words),
                                                icon: const Icon(
                                                    Icons.play_arrow_rounded,
                                                    size: AppDimensions
                                                        .iconSmall),
                                                label: const Text('Học bộ này'),
                                                style: ElevatedButton.styleFrom(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        vertical: 10)),
                                              ),
                                              OutlinedButton.icon(
                                                onPressed: _editing || _navigating ? null : () =>
                                                    _navigateToAddWord(deck.id),
                                                icon: const Icon(Icons.add,
                                                    size: AppDimensions
                                                        .iconExtraSmall),
                                                label: const Text('Thêm từ'),
                                                style: OutlinedButton.styleFrom(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      vertical: 10,
                                                      horizontal: 12),
                                                  side: BorderSide(
                                                      color:
                                                          AppColors.of(context)
                                                              .outlineVariant),
                                                  shape: RoundedRectangleBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              AppRadius
                                                                  .button)),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            const SizedBox(height: AppSpace.s20),
                          ],
                        ),
                      ),
                    )),
    );
  }
}

class _DeckEditorSheet extends StatefulWidget {
  const _DeckEditorSheet({
    required this.lease,
    required this.service,
    required this.deck,
    required this.presetColors,
  });

  final UserLease lease;
  final FlashcardProgressService service;
  final UserCustomDeck? deck;
  final List<Color> presetColors;

  @override
  State<_DeckEditorSheet> createState() => _DeckEditorSheetState();
}

class _DeckEditorSheetState extends State<_DeckEditorSheet> {
  late final TextEditingController _name;
  late final TextEditingController _description;
  late int _selectedColor;
  bool _saving = false;
  String? _error;

  bool get _authorized => widget.lease.owner != null && widget.lease.isCurrent;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.deck?.name ?? '');
    _description = TextEditingController(text: widget.deck?.description ?? '');
    _selectedColor =
        widget.deck?.colorValue ?? widget.presetColors.first.toARGB32();
    UserScope.instance.addListener(_scopeChanged);
  }

  void _scopeChanged() {
    if (!mounted || _authorized) return;
    setState(() {
      _name.clear();
      _description.clear();
      _error = null;
    });
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_scopeChanged);
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_authorized || _name.text.trim().isEmpty) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final id = widget.deck?.id;
      if (id == null) {
        await widget.service.createCustomDeck(
          name: _name.text,
          description: _description.text,
          colorValue: _selectedColor,
        );
      } else {
        await widget.service.renameCustomDeck(
          deckId: id,
          name: _name.text,
          description: _description.text,
          colorValue: _selectedColor,
        );
      }
      if (mounted && _authorized) {
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (mounted && _authorized) {
        setState(() {
          _saving = false;
          _error = 'Chưa lưu được bộ thẻ. Vui lòng thử lại.';
        });
      }
    }
  }

  InputDecoration _decoration(BuildContext context, String label) {
    final colors = AppColors.of(context);
    return InputDecoration(
      labelText: label,
      filled: true,
      fillColor: colors.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.input),
        borderSide: BorderSide(color: colors.outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.input),
        borderSide: BorderSide(color: colors.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.input),
        borderSide: BorderSide(color: colors.primary, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_authorized) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Phiên đăng nhập đã thay đổi.'),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Đóng'),
            ),
          ]),
        ),
      );
    }
    final colors = AppColors.of(context);
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    final height = (MediaQuery.sizeOf(context).height - insets - 32)
        .clamp(240.0, 600.0).toDouble();
    final swatches = {
      ...widget.presetColors,
      AppColors.deckAccent(_selectedColor),
    };
    return PopScope(
      canPop: !_saving,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(bottom: insets),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: AppSpace.pageWidth,
                maxHeight: height,
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.s16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      Expanded(
                        child: Text(
                          widget.deck == null ? 'Tạo bộ thẻ' : 'Chỉnh sửa bộ thẻ',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Đóng',
                        onPressed: _saving ? null : () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ]),
                    const SizedBox(height: AppSpace.s8),
                    Flexible(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TextField(
                              controller: _name,
                              enabled: !_saving,
                              onChanged: (_) => setState(() => _error = null),
                              decoration: _decoration(context, 'Tên bộ thẻ *'),
                            ),
                            const SizedBox(height: AppSpace.s16),
                            TextField(
                              controller: _description,
                              enabled: !_saving,
                              maxLines: 2,
                              decoration: _decoration(context, 'Mô tả (tùy chọn)'),
                            ),
                            const SizedBox(height: AppSpace.s16),
                            Text('Màu đại diện',
                                style: Theme.of(context).textTheme.titleSmall),
                            const SizedBox(height: AppSpace.s8),
                            Wrap(
                              spacing: AppSpace.s8,
                              runSpacing: AppSpace.s8,
                              children: [
                                for (final color in swatches)
                                  Semantics(
                                    label: 'Màu bộ thẻ',
                                    selected: color == AppColors.deckAccent(_selectedColor),
                                    button: true,
                                    child: InkWell(
                                      onTap: _saving ? null : () => setState(
                                          () => _selectedColor = color.toARGB32()),
                                      borderRadius: BorderRadius.circular(AppRadius.small),
                                      child: Padding(
                                        padding: const EdgeInsets.all(5),
                                        child: Container(
                                          width: 38,
                                          height: 38,
                                          decoration: BoxDecoration(
                                            color: color,
                                            borderRadius:
                                                BorderRadius.circular(AppRadius.small),
                                            border: Border.all(
                                                color: colors.outline,
                                                width: color == AppColors.deckAccent(_selectedColor)
                                                    ? 2.5 : 1.5),
                                          ),
                                          child: color == AppColors.deckAccent(_selectedColor)
                                              ? Icon(Icons.check,
                                                  color: readableDeckForeground(
                                                      AppColors.ink, color, minimum: 3))
                                              : null,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: AppSpace.s12),
                              Text(_error!, style: TextStyle(color: colors.error)),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.s16),
                    ElevatedButton(
                      onPressed: _saving || _name.text.trim().isEmpty
                          ? null : _save,
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(0, AppDimensions.buttonMinHeight),
                      ),
                      child: Text(_saving
                          ? 'Đang lưu…'
                          : widget.deck == null
                              ? 'Tạo Bộ Thẻ Mới'
                              : 'Lưu Thay Đổi'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
