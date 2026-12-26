import '../../../core/widgets/custom_loading.dart';
import '../../../shared/responsive/responsive_builder.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../models/user_custom_deck.dart';
import '../../../services/flashcard_progress_service.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/learning_ui.dart';

class CreateFlashcardScreen extends StatefulWidget {
  final String? preselectedDeckId;

  const CreateFlashcardScreen({
    super.key,
    this.preselectedDeckId,
  });

  @override
  State<CreateFlashcardScreen> createState() => _CreateFlashcardScreenState();
}

class _CreateFlashcardScreenState extends State<CreateFlashcardScreen> {
  final _formKey = GlobalKey<FormState>();
  final FlashcardProgressService _progressService = FlashcardProgressService();

  final _titleController = TextEditingController();
  final _viwordController = TextEditingController();
  final _transcriptionController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _videscriptionController = TextEditingController();
  final _exampleController = TextEditingController();

  List<UserCustomDeck> _decks = [];
  String? _selectedDeckId;
  bool _isLoadingDecks = true;
  bool _loadError = false;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _loadDecks();
  }

  Future<void> _loadDecks() async {
    if (!mounted) return;
    setState(() {
      _isLoadingDecks = true;
      _loadError = false;
    });
    try {
      final decks = await _progressService.getCustomDecks();
      if (mounted) {
        setState(() {
          _decks = decks;
          if (widget.preselectedDeckId != null &&
              decks.any((d) => d.id == widget.preselectedDeckId)) {
            _selectedDeckId = widget.preselectedDeckId;
          } else if (decks.isNotEmpty) {
            _selectedDeckId = decks.first.id;
          }
          _isLoadingDecks = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoadingDecks = false;
          _loadError = true;
        });
      }
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _viwordController.dispose();
    _transcriptionController.dispose();
    _descriptionController.dispose();
    _videscriptionController.dispose();
    _exampleController.dispose();
    super.dispose();
  }

  Future<void> _quickCreateDeck() async {
    final nameController = TextEditingController();

    final created = await showDialog<UserCustomDeck>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.of(context).surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.hero)),
        title: Text('Tạo Deck mới',
            style: Theme.of(context).textTheme.titleLarge!.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.of(context).onSurface)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Nhập tên bộ thẻ bạn muốn lưu:',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium!
                    .copyWith(color: AppColors.of(context).onSurfaceVariant)),
            const SizedBox(height: AppSpace.s12),
            TextField(
              controller: nameController,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'Ví dụ: IELTS Speaking, Giao tiếp...',
                filled: true,
                fillColor: AppColors.backgroundOf(context),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.input),
                    borderSide: BorderSide(
                        color: AppColors.of(context).outlineVariant)),
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.input),
                    borderSide: BorderSide(
                        color: AppColors.of(context).outlineVariant)),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.input),
                    borderSide: BorderSide(
                        color: AppColors.of(context).primary, width: 1.5)),
              ),
            ),
          ],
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
              final name = nameController.text.trim();
              if (name.isNotEmpty) {
                try {
                  final newDeck =
                      await _progressService.createCustomDeck(name: name);
                  if (ctx.mounted) Navigator.pop(ctx, newDeck);
                } catch (_) {
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                            'Không thể tạo bộ thẻ trên thiết bị. Vui lòng thử lại.'),
                      ),
                    );
                  }
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.of(context).primary,
              foregroundColor: AppColors.of(context).onPrimary,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button)),
            ),
            child: const Text('Tạo Deck'),
          ),
        ],
      ),
    );

    if (created != null) {
      await _loadDecks();
      setState(() {
        _selectedDeckId = created.id;
      });
    }
  }

  Future<void> _submitForm() async {
    if (_isSubmitting || !_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);

    try {
      await _progressService.addCustomWord(
        title: _titleController.text,
        viword: _viwordController.text,
        transcription: _transcriptionController.text.isNotEmpty
            ? _transcriptionController.text
            : null,
        description: _descriptionController.text.isNotEmpty
            ? _descriptionController.text
            : null,
        videscription: _videscriptionController.text.isNotEmpty
            ? _videscriptionController.text
            : null,
        example:
            _exampleController.text.isNotEmpty ? _exampleController.text : null,
        customDeckId: _selectedDeckId,
      );

      final selectedDeckName = _decks
          .firstWhere(
            (d) => d.id == _selectedDeckId,
            orElse: () => UserCustomDeck(
                id: '', name: 'Bộ thẻ', createdAt: DateTime.now()),
          )
          .name;

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle, color: AppColors.mint),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                      '🎉 Đã thêm từ "${_titleController.text}" vào "$selectedDeckName"!'),
                ),
              ],
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
        if (context.canPop()) {
          context.pop(true);
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content:
                Text('Chưa lưu được từ vựng trên thiết bị. Vui lòng thử lại.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0,
        leading: const AppBackButton(),
        foregroundColor: AppColors.of(context).onSurface,
        title: Text(
          'Thêm Từ Vựng Mới',
          style: Theme.of(context).textTheme.titleLarge!.copyWith(
              fontWeight: FontWeight.bold,
              color: AppColors.of(context).onSurface),
        ),
      ),
      body: ResponsiveContent(
          child: _isLoadingDecks
              ? const Center(child: CustomLoading())
              : _loadError
                  ? LearningStatePanel(
                      kind: LearningStateKind.error,
                      message: 'Không thể tải danh sách bộ thẻ trên thiết bị.',
                      onRetry: _loadDecks,
                    )
                  : SafeArea(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.all(AppSpace.pagePadding(
                            MediaQuery.sizeOf(context).width)),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // 0. CHỌN DECK ĐỂ LƯU
                              SizedBox(
                                width: double.infinity,
                                child: Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    Text(
                                      'CHỌN BỘ THẺ (DECK) MUỐN LƯU *',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelMedium!
                                          .copyWith(
                                            fontWeight: FontWeight.bold,
                                            color: AppColors.of(context)
                                                .onSurfaceVariant,
                                            letterSpacing: 0.5,
                                          ),
                                    ),
                                    InkWell(
                                      onTap: _quickCreateDeck,
                                      borderRadius: BorderRadius.circular(4),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 4, vertical: 2),
                                        child: Wrap(
                                          runSpacing: AppSpace.s8,
                                          children: [
                                            Icon(Icons.add,
                                                size: AppDimensions
                                                    .iconExtraSmall,
                                                color: AppColors.of(context)
                                                    .primary),
                                            const SizedBox(width: 2),
                                            Text(
                                              '+ Tạo Deck mới',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelMedium!
                                                  .copyWith(
                                                    fontWeight: FontWeight.bold,
                                                    color: AppColors.of(context)
                                                        .primary,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 4),
                                decoration: BoxDecoration(
                                  color: AppColors.of(context).surface,
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.card),
                                  border: Border.all(
                                      color:
                                          AppColors.of(context).outlineVariant),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: _selectedDeckId,
                                    isExpanded: true,
                                    icon: Icon(Icons.arrow_drop_down,
                                        color: AppColors.of(context)
                                            .onSurfaceVariant),
                                    items: _decks.map((deck) {
                                      final deckColor =
                                          AppColors.deckAccent(deck.colorValue);
                                      return DropdownMenuItem<String>(
                                        value: deck.id,
                                        child: Wrap(
                                          runSpacing: AppSpace.s8,
                                          children: [
                                            Container(
                                              width: 10,
                                              height: 10,
                                              decoration: BoxDecoration(
                                                color: deckColor,
                                                shape: BoxShape.circle,
                                                border: Border.all(color:
                                                    AppColors.of(context).outline),
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Text(
                                              deck.name,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleSmall!
                                                  .copyWith(
                                                    fontWeight: FontWeight.w600,
                                                    color: AppColors.of(context)
                                                        .onSurface,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      );
                                    }).toList(),
                                    onChanged: (newId) {
                                      if (newId != null) {
                                        setState(() => _selectedDeckId = newId);
                                      }
                                    },
                                  ),
                                ),
                              ),
                              const SizedBox(height: 18),

                              // 1. Từ tiếng Anh
                              _buildInputField(
                                controller: _titleController,
                                label: 'Từ vựng Tiếng Anh *',
                                hint:
                                    'Ví dụ: Resilient, Innovation, Perseverance...',
                                icon: Icons.font_download_outlined,
                                validator: (val) {
                                  if (val == null || val.trim().isEmpty) {
                                    return 'Vui lòng nhập từ tiếng Anh';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: AppSpace.s16),

                              // 2. Nghĩa tiếng Việt
                              _buildInputField(
                                controller: _viwordController,
                                label: 'Nghĩa Tiếng Việt *',
                                hint:
                                    'Ví dụ: Kiên cường, Sự đổi mới, Sự kiên trì...',
                                icon: Icons.translate_outlined,
                                validator: (val) {
                                  if (val == null || val.trim().isEmpty) {
                                    return 'Vui lòng nhập nghĩa tiếng Việt';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: AppSpace.s16),

                              // 3. Phiên âm IPA
                              _buildInputField(
                                controller: _transcriptionController,
                                label: 'Phiên âm IPA (Tùy chọn)',
                                hint: 'Ví dụ: /rɪˈzɪliənt/',
                                icon: Icons.record_voice_over_outlined,
                              ),
                              const SizedBox(height: AppSpace.s16),

                              // 4. Định nghĩa Tiếng Anh
                              _buildInputField(
                                controller: _descriptionController,
                                label: 'Định nghĩa Tiếng Anh (Tùy chọn)',
                                hint:
                                    'Ví dụ: able to withstand or recover quickly from difficult conditions',
                                icon: Icons.description_outlined,
                                maxLines: 2,
                              ),
                              const SizedBox(height: AppSpace.s16),

                              // 5. Định nghĩa Tiếng Việt
                              _buildInputField(
                                controller: _videscriptionController,
                                label: 'Giải thích Tiếng Việt (Tùy chọn)',
                                hint:
                                    'Ví dụ: có khả năng phục hồi nhanh chóng sau khó khăn',
                                icon: Icons.format_align_left_outlined,
                                maxLines: 2,
                              ),
                              const SizedBox(height: AppSpace.s16),

                              // 6. Ví dụ câu
                              _buildInputField(
                                controller: _exampleController,
                                label: 'Ví dụ câu (Tùy chọn)',
                                hint:
                                    'Ví dụ: She is resilient in the face of adversity.',
                                icon: Icons.chat_bubble_outline,
                                maxLines: 2,
                              ),
                              const SizedBox(height: 28),

                              // Submit Button
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                    minHeight: AppDimensions.buttonMinHeight,
                                    minWidth: double.infinity),
                                child: ElevatedButton(
                                  onPressed: _isSubmitting ? null : _submitForm,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor:
                                        AppColors.of(context).primary,
                                    foregroundColor: AppColors.of(context).onPrimary,
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                          AppRadius.button),
                                    ),
                                  ),
                                  child: _isSubmitting
                                      ? SizedBox(
                                          width: 24,
                                          height: 24,
                                          child: CustomLoading(
                                            strokeWidth: 2.5,
                                            color: AppColors.of(context).onSurfaceVariant,
                                          ),
                                        )
                                      : Text(
                                          'Lưu từ vựng',
                                           style: Theme.of(context)
                                               .textTheme
                                               .titleMedium!
                                               .copyWith(
                                                 color: AppColors.of(context).onPrimary,
                                                 fontWeight: FontWeight.bold,
                                              ),
                                        ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )),
    );
  }

  Widget _buildInputField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    int maxLines = 1,
    String? Function(String?)? validator,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.titleSmall!.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.of(context).onSurface,
              ),
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          maxLines: maxLines,
          validator: validator,
          style: Theme.of(context)
              .textTheme
              .bodyMedium!
              .copyWith(color: AppColors.of(context).onSurface),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: Theme.of(context).textTheme.bodyMedium!.copyWith(
                  color: AppColors.of(context).onSurfaceVariant,
                ),
            prefixIcon: Icon(icon,
                color: AppColors.of(context).onSurfaceVariant,
                size: AppDimensions.iconSmall),
            filled: true,
            fillColor: AppColors.of(context).surface,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.input),
              borderSide:
                  BorderSide(color: AppColors.of(context).outlineVariant),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.input),
              borderSide:
                  BorderSide(color: AppColors.of(context).outlineVariant),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.input),
              borderSide:
                  BorderSide(color: AppColors.of(context).primary, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}
