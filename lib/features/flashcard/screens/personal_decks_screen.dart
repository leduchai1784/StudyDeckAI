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

class PersonalDecksScreen extends StatefulWidget {
  const PersonalDecksScreen({super.key});

  @override
  State<PersonalDecksScreen> createState() => _PersonalDecksScreenState();
}

class _PersonalDecksScreenState extends State<PersonalDecksScreen> {
  final FlashcardProgressService _progressService = FlashcardProgressService();

  bool _isLoading = true;
  bool _loadError = false;
  List<UserCustomDeck> _decks = [];
  Map<String, List<EduWord>> _wordsByDeck = {};

  final List<Color> _presetColors = [
    AppTheme.tintPurpleText, // 0xFF7C3AED (Purple)
    AppTheme.tintIndigoText, // 0xFF2563EB (Indigo)
    AppTheme.tintGreenText, // 0xFF0F9D58 (Green)
    AppTheme.tintAmberText, // 0xFFB45309 (Amber)
    AppColors.primary, // Stable user-selected deck color, independent of theme.
    AppTheme.brandSuccess, // 0xFF10B981 (Success Emerald)
  ];

  @override
  void initState() {
    super.initState();
    _loadDecksAndWords();
  }

  Future<void> _loadDecksAndWords() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _loadError = false;
    });

    try {
      final service = _progressService;
      final decks = await service.getCustomDecks();
      final allCustomWords = await service.getCustomWords();

      final Map<String, List<EduWord>> map = {};
      for (final deck in decks) {
        map[deck.id] = allCustomWords
            .where((w) => (w.customDeckId ?? 'default_personal') == deck.id)
            .toList();
      }

      if (mounted) {
        setState(() {
          _decks = decks;
          _wordsByDeck = map;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadError = true;
        });
      }
    }
  }

  Future<void> _showCreateDeckSheet([UserCustomDeck? deckToEdit]) async {
    final nameController = TextEditingController(text: deckToEdit?.name ?? '');
    final descController =
        TextEditingController(text: deckToEdit?.description ?? '');
    int selectedColor =
        deckToEdit?.colorValue ?? _presetColors.first.toARGB32();

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).surfaceContainerLowest,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(AppRadius.hero)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Handle
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.of(context)
                            .outlineVariant
                            .withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpace.s16),

                  Text(
                    deckToEdit == null
                        ? 'Tạo Bộ Thẻ (Deck) Mới'
                        : 'Chỉnh Sửa Bộ Thẻ',
                    style: Theme.of(context).textTheme.titleLarge!.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppColors.of(context).onSurface,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Tạo không gian riêng để lưu từ vựng theo từng chủ đề hoặc mục tiêu học tập.',
                    style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                        color: AppColors.of(context).onSurfaceVariant),
                  ),
                  const SizedBox(height: 18),

                  // Tên Deck
                  Text(
                    'TÊN BỘ THẺ *',
                    style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).outline),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: nameController,
                    autofocus: deckToEdit == null,
                    decoration: InputDecoration(
                      hintText: 'Ví dụ: IELTS Speaking, Giao tiếp hàng ngày...',
                      hintStyle: Theme.of(context)
                          .textTheme
                          .bodyMedium!
                          .copyWith(color: AppColors.of(context).outline),
                      filled: true,
                      fillColor: AppColors.of(context).surfaceContainerLow,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.input),
                        borderSide: BorderSide(
                            color: AppColors.of(context)
                                .outlineVariant
                                .withValues(alpha: 0.4)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.input),
                        borderSide: BorderSide(
                            color: AppColors.of(context)
                                .outlineVariant
                                .withValues(alpha: 0.4)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.input),
                        borderSide: BorderSide(
                            color: AppColors.of(context).primary, width: 1.5),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Mô tả Deck
                  Text(
                    'MÔ TẢ / CHỦ ĐỀ',
                    style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).onSurfaceVariant),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: descController,
                    maxLines: 2,
                    decoration: InputDecoration(
                      hintText: 'Nhập ghi chú hoặc mô tả ngắn...',
                      hintStyle: Theme.of(context)
                          .textTheme
                          .bodyMedium!
                          .copyWith(
                              color: AppColors.of(context).onSurfaceVariant),
                      filled: true,
                      fillColor: AppColors.backgroundOf(context),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.input),
                        borderSide: BorderSide(
                            color: AppColors.of(context).outlineVariant),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.input),
                        borderSide: BorderSide(
                            color: AppColors.of(context).outlineVariant),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppRadius.input),
                        borderSide: BorderSide(
                            color: AppColors.of(context).primary, width: 1.5),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Chọn màu đại diện
                  Text(
                    'MÀU ĐẠI DIỆN',
                    style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).outline),
                  ),
                  const SizedBox(height: AppSpace.s8),
                  Row(
                    children: _presetColors.map((color) {
                      final val = color.toARGB32();
                      final isSelected = selectedColor == val;
                      return Padding(
                        padding: const EdgeInsets.only(right: 12.0),
                        child: InkWell(
                          onTap: () => setSheetState(() => selectedColor = val),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: color,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.small),
                              border: isSelected
                                  ? Border.all(
                                      color: Colors.black87, width: 2.5)
                                  : Border.all(
                                      color: AppColors.of(context).surface,
                                      width: 1.5),
                              boxShadow: isSelected
                                  ? [
                                      BoxShadow(
                                        color: color.withValues(alpha: 0.4),
                                        blurRadius: 8,
                                        offset: const Offset(0, 2),
                                      ),
                                    ]
                                  : [],
                            ),
                            child: isSelected
                                ? Icon(Icons.check,
                                    color: AppColors.of(context).surface,
                                    size: AppDimensions.iconSmall)
                                : null,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 22),

                  // Nút Lưu
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () async {
                        final name = nameController.text.trim();
                        if (name.isEmpty) return;

                        Navigator.pop(ctx);

                        try {
                          final service = _progressService;
                          if (deckToEdit == null) {
                            await service.createCustomDeck(
                              name: name,
                              description: descController.text.trim(),
                              colorValue: selectedColor,
                            );
                          } else {
                            final all = await service.getCustomDecks();
                            final idx =
                                all.indexWhere((d) => d.id == deckToEdit.id);
                            if (idx != -1) {
                              all[idx] = deckToEdit.copyWith(
                                name: name,
                                description: descController.text.trim(),
                                colorValue: selectedColor,
                              );
                              await service.saveCustomDecks(all);
                            }
                          }
                          await _loadDecksAndWords();
                        } catch (_) {
                          if (mounted) {
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                    'Không thể lưu bộ thẻ trên thiết bị. Vui lòng thử lại.'),
                              ),
                            );
                          }
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.of(context).primary,
                        foregroundColor: AppColors.of(context).surface,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.button)),
                      ),
                      child: Text(
                        deckToEdit == null ? 'Tạo Bộ Thẻ Mới' : 'Lưu Thay Đổi',
                        style:
                            Theme.of(context).textTheme.titleMedium!.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _navigateToAddWord([String? deckId]) async {
    final res = await context.push<bool>(
      '/create-flashcard',
      extra: {'preselectedDeckId': deckId},
    );
    if (res == true) {
      _loadDecksAndWords();
    }
  }

  void _reviewDeck(UserCustomDeck deck, List<EduWord> words) {
    if (words.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Bộ thẻ "${deck.name}" chưa có từ nào. Hãy thêm từ vựng trước nhé!'),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'Thêm ngay',
            textColor: Colors.amber,
            onPressed: () => _navigateToAddWord(deck.id),
          ),
        ),
      );
      return;
    }

    context.push(
      '/flashcard-review',
      extra: {
        'level': 'PERSONAL',
        'levelTitle': deck.name,
        'mode': 'study',
        'customWords': words,
      },
    ).then((_) => _loadDecksAndWords());
  }

  Future<void> _confirmDeleteDeck(UserCustomDeck deck) async {
    final words = _wordsByDeck[deck.id] ?? [];
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.hero)),
        title: Text('Xoá bộ thẻ "${deck.name}"?'),
        content: Text(
          words.isNotEmpty
              ? 'Bộ thẻ này đang chứa ${words.length} từ vựng. Bạn có chắc chắn muốn xoá bộ thẻ này không?'
              : 'Bạn có chắc chắn muốn xoá bộ thẻ này không?',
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
              foregroundColor: AppColors.of(context).surface,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button)),
            ),
            child: const Text('Xoá'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await _progressService.deleteCustomDeck(deck.id);
        await _loadDecksAndWords();
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content:
                  Text('Không thể xoá bộ thẻ trên thiết bị. Vui lòng thử lại.'),
            ),
          );
        }
      }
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
        actions: [
          IconButton(
            icon: Icon(Icons.create_new_folder_outlined,
                color: AppColors.of(context).primary),
            tooltip: 'Tạo Deck mới',
            onPressed: () => _showCreateDeckSheet(),
          ),
        ],
      ),
      body: ResponsiveContent(
          child: _isLoading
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
                            // Quick Action Buttons
                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: () => _showCreateDeckSheet(),
                                    icon: const Icon(Icons.add_rounded,
                                        size: AppDimensions.iconSmall),
                                    label: const Text('Tạo Deck mới'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor:
                                          AppColors.of(context).primary,
                                      foregroundColor:
                                          AppColors.of(context).surface,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 12),
                                      shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                              AppRadius.button)),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () => _navigateToAddWord(),
                                    icon: Icon(Icons.post_add_rounded,
                                        size: AppDimensions.iconSmall,
                                        color: AppColors.of(context).onSurface),
                                    label: Text(
                                      'Thêm từ vựng',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall!
                                          .copyWith(
                                              color: AppColors.of(context)
                                                  .onSurface,
                                              fontWeight: FontWeight.bold),
                                    ),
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
                                ),
                              ],
                            ),
                            const SizedBox(height: 22),

                            // Section Title
                            Text(
                              'DANH SÁCH BỘ THẺ CỦA BẠN',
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
                                  final deckColor = Color(deck.colorValue);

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
                                                  color: deckColor.withValues(
                                                      alpha: 0.15),
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          AppRadius.small),
                                                ),
                                                child: Icon(
                                                    Icons
                                                        .folder_special_rounded,
                                                    color: deckColor,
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
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      deck.description
                                                              .isNotEmpty
                                                          ? deck.description
                                                          : 'Tạo lúc: ${deck.createdAt.day}/${deck.createdAt.month}/${deck.createdAt.year}',
                                                      style: Theme.of(context)
                                                          .textTheme
                                                          .bodySmall!
                                                          .copyWith(
                                                              color: AppColors.of(
                                                                      context)
                                                                  .onSurfaceVariant),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              PopupMenuButton<String>(
                                                icon: Icon(Icons.more_vert,
                                                    size:
                                                        AppDimensions.iconSmall,
                                                    color: AppColors.of(context)
                                                        .onSurfaceVariant),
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
                                                  color: deckColor.withValues(
                                                      alpha: 0.12),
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
                                                        color: deckColor,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                      ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 14),

                                          // Actions Row: [ Học bộ này ] + [ + Thêm từ ]
                                          LearningGrid(
                                            compact: true,
                                            children: [
                                              ElevatedButton.icon(
                                                onPressed: () =>
                                                    _reviewDeck(deck, words),
                                                icon: Icon(
                                                    Icons.play_arrow_rounded,
                                                    size:
                                                        AppDimensions.iconSmall,
                                                    color: AppColors.of(context)
                                                        .surface),
                                                label: Text(
                                                  'Học bộ này',
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleSmall!
                                                      .copyWith(
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          color: AppColors.of(
                                                                  context)
                                                              .surface),
                                                ),
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor: deckColor,
                                                  elevation: 0,
                                                  padding: const EdgeInsets
                                                      .symmetric(vertical: 10),
                                                  shape: RoundedRectangleBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              AppRadius
                                                                  .button)),
                                                ),
                                              ),
                                              OutlinedButton.icon(
                                                onPressed: () =>
                                                    _navigateToAddWord(deck.id),
                                                icon: Icon(Icons.add,
                                                    size: AppDimensions
                                                        .iconExtraSmall,
                                                    color: AppColors.of(context)
                                                        .onSurface),
                                                label: Text(
                                                  'Thêm từ',
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleSmall!
                                                      .copyWith(
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          color: AppColors.of(
                                                                  context)
                                                              .onSurface),
                                                ),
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
