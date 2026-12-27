import '../../../core/widgets/custom_loading.dart';
import '../../../core/storage/user_scope.dart';
import '../../../shared/responsive/responsive_builder.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../models/user_custom_deck.dart';
import '../../../models/edu_word.dart';
import '../../../services/flashcard_progress_service.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/learning_ui.dart';

class CreateFlashcardScreen extends StatefulWidget {
  final String? preselectedDeckId;
  final EduWord? editWord;
  final UserLease? personalLease;

  const CreateFlashcardScreen({
    super.key,
    this.preselectedDeckId,
    this.editWord,
    this.personalLease,
  });

  @override
  State<CreateFlashcardScreen> createState() => _CreateFlashcardScreenState();
}

class _CreateFlashcardScreenState extends State<CreateFlashcardScreen> {
  final _formKey = GlobalKey<FormState>();
  final _lease = UserScope.instance.capture();
  bool get _authorized => _lease.owner != null && _lease.isCurrent &&
      (widget.personalLease == null ||
          (widget.personalLease!.isCurrent &&
              widget.personalLease!.owner == _lease.owner &&
              widget.personalLease!.generation == _lease.generation)) &&
      (widget.editWord == null || widget.personalLease != null);
  int _readVersion = 0;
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
    UserScope.instance.addListener(_scopeChanged);
    final word = widget.editWord;
    if (word != null && _authorized) {
      _titleController.text = word.title;
      _viwordController.text = word.viword;
      _transcriptionController.text = word.transcription;
      _descriptionController.text = word.description;
      _videscriptionController.text = word.videscription;
      _exampleController.text = word.example;
    }
    _loadDecks();
  }

  void _scopeChanged() {
    if (!mounted || _authorized) return;
    ++_readVersion;
    ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
    setState(() {
      _decks = [];
      _selectedDeckId = null;
      _isLoadingDecks = false;
      _loadError = false;
      for (final controller in [
        _titleController, _viwordController, _transcriptionController,
        _descriptionController, _videscriptionController, _exampleController,
      ]) {
        controller.clear();
      }
    });
  }

  Future<void> _loadDecks({String? selectId}) async {
    if (!mounted || !_authorized) return;
    final version = ++_readVersion;
    bool current() => mounted && _authorized && version == _readVersion;
    final wanted = widget.editWord != null
        ? (widget.editWord!.customDeckId ?? 'default_personal')
        : selectId ?? _selectedDeckId ?? widget.preselectedDeckId;
    setState(() {
      _isLoadingDecks = true;
      _loadError = false;
    });
    try {
      final decks = await _progressService.getCustomDecks(strict: true);
      if (current()) {
        setState(() {
          _decks = decks;
          _selectedDeckId = wanted == null
              ? decks.firstOrNull?.id
              : decks.any((d) => d.id == wanted) ? wanted : null;
          _isLoadingDecks = false;
        });
      }
    } catch (_) {
      if (current()) {
        setState(() {
          _isLoadingDecks = false;
          _loadError = true;
        });
      }
    }
  }

  @override
  void dispose() {
    ++_readVersion;
    UserScope.instance.removeListener(_scopeChanged);
    _titleController.dispose();
    _viwordController.dispose();
    _transcriptionController.dispose();
    _descriptionController.dispose();
    _videscriptionController.dispose();
    _exampleController.dispose();
    super.dispose();
  }

  Future<void> _quickCreateDeck() async {
    if (!_authorized || _isSubmitting) return;
    var name = '';
    var saving = false;
    String? error;
    final created = await showDialog<UserCustomDeck>(
      context: context,
      builder: (ctx) => ListenableBuilder(
        listenable: UserScope.instance,
        builder: (context, _) {
          if (!_authorized) {
            return AlertDialog(
              content: const Text('Phiên đăng nhập đã thay đổi.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Đóng')),
              ],
            );
          }
          return StatefulBuilder(builder: (context, setDialogState) {
            final colors = AppColors.of(context);
            return AlertDialog(
              scrollable: true,
              backgroundColor: colors.surface,
              title: const Text('Tạo Deck mới'),
              content: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    autofocus: true,
                    enabled: !saving,
                    onChanged: (value) => setDialogState(() {
                      name = value;
                      error = null;
                    }),
                    decoration: InputDecoration(
                      labelText: 'Tên bộ thẻ',
                      hintText: 'Ví dụ: Giao tiếp',
                      filled: true,
                      fillColor: AppColors.backgroundOf(context),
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
                    ),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: AppSpace.s8),
                    Text(error!, style: TextStyle(color: colors.error)),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(ctx),
                  child: const Text('Huỷ'),
                ),
                ElevatedButton(
                  onPressed: saving || name.trim().isEmpty ? null : () async {
                    // The same rendered callback can run twice before the
                    // disabled button is rebuilt. Reserve the save now.
                    if (!_authorized || saving || name.trim().isEmpty ||
                        !ctx.mounted || ModalRoute.of(ctx)?.isCurrent != true) {
                      return;
                    }
                    setDialogState(() => saving = true);
                    try {
                      final newDeck = await _progressService.createCustomDeck(
                        name: name,
                      );
                      if (ctx.mounted && _authorized &&
                          ModalRoute.of(ctx)?.isCurrent == true) {
                        Navigator.pop(ctx, newDeck);
                      }
                    } catch (_) {
                      if (ctx.mounted && _authorized &&
                          ModalRoute.of(ctx)?.isCurrent == true) {
                        setDialogState(() {
                          saving = false;
                          error = 'Chưa tạo được bộ thẻ. Vui lòng thử lại.';
                        });
                      }
                    }
                  },
                  child: Text(saving ? 'Đang lưu…' : 'Tạo Deck'),
                ),
              ],
            );
          });
        },
      ),
    );
    if (created != null && mounted && _authorized) {
      await _loadDecks(selectId: created.id);
    }
  }

  Future<void> _submitForm() async {
    if (!_authorized || _isSubmitting || _isLoadingDecks || _loadError ||
        _selectedDeckId == null || _formKey.currentState?.validate() != true) {
      return;
    }
    final title = _titleController.text.trim();
    final selectedDeckId = _selectedDeckId!;
    final selectedDeckName = _decks.firstWhere(
        (deck) => deck.id == selectedDeckId).name;
    setState(() => _isSubmitting = true);
    try {
      final editing = widget.editWord;
      if (editing == null) {
        await _progressService.addCustomWord(
          title: title,
          viword: _viwordController.text,
          transcription: _transcriptionController.text,
          description: _descriptionController.text,
          videscription: _videscriptionController.text,
          example: _exampleController.text,
          customDeckId: selectedDeckId,
        );
      } else {
        await _progressService.updateCustomWord(
          deckId: selectedDeckId,
          expected: editing,
          title: title,
          viword: _viwordController.text,
          transcription: _transcriptionController.text,
          description: _descriptionController.text,
          videscription: _videscriptionController.text,
          example: _exampleController.text,
        );
      }
      if (mounted && _authorized) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(widget.editWord == null
                ? 'Đã thêm từ "$title" vào "$selectedDeckName".'
                : 'Đã lưu thay đổi từ "$title".'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        if (context.canPop()) {
          context.pop(true);
        } else {
          context.go('/personal-decks');
        }
      }
    } catch (_) {
      if (mounted && _authorized) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Chưa lưu được từ vựng. Kiểm tra bộ thẻ rồi thử lại.'),
        ));
        await _loadDecks(selectId: selectedDeckId);
      }
    } finally {
      if (mounted && _authorized) setState(() => _isSubmitting = false);
    }
  }

  Widget _saveButton(BuildContext context) {
    final colors = AppColors.of(context);
    return ElevatedButton(
      key: const ValueKey('personal-word-save'),
      onPressed: _isSubmitting || _selectedDeckId == null ? null : _submitForm,
      style: ElevatedButton.styleFrom(
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
        minimumSize: const Size(double.infinity, AppDimensions.buttonMinHeight),
        elevation: 0,
      ),
      child: _isSubmitting
          ? const SizedBox(
              width: 24,
              height: 24,
              child: CustomLoading(strokeWidth: 2.5),
            )
          : Text(widget.editWord == null ? 'Lưu từ vựng' : 'Lưu thay đổi',
              style: Theme.of(context).textTheme.titleMedium!.copyWith(
                color: _selectedDeckId == null
                    ? colors.onSurfaceVariant
                    : colors.onPrimary,
                fontWeight: FontWeight.bold,
              )),
    );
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
          widget.editWord == null ? 'Thêm Từ Vựng Mới' : 'Chỉnh sửa từ vựng',
          style: Theme.of(context).textTheme.titleLarge!.copyWith(
              fontWeight: FontWeight.bold,
              color: AppColors.of(context).onSurface),
        ),
      ),
      bottomNavigationBar: !_authorized || _isLoadingDecks || _loadError
          ? null
          : Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
              child: SafeArea(
                child: Align(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: AppSpace.pageWidth),
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpace.s16),
                      child: _saveButton(context),
                    ),
                  ),
                ),
              ),
            ),
      body: ResponsiveContent(
          child: !_authorized
              ? const LearningStatePanel(kind: LearningStateKind.unauthorized)
              : _isLoadingDecks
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
                                    if (widget.editWord == null)
                                    InkWell(
                                      onTap: _isSubmitting ? null : _quickCreateDeck,
                                      borderRadius: BorderRadius.circular(4),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 4, vertical: 2),
                                        child: Wrap(
                                          runSpacing: AppSpace.s8,
                                          children: [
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
                                          AppColors.of(context).outline),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: _selectedDeckId,
                                    isExpanded: true,
                                    itemHeight: null,
                                    icon: Icon(Icons.arrow_drop_down,
                                        color: AppColors.of(context)
                                            .onSurfaceVariant),
                                    items: _decks.map((deck) {
                                      final deckColor =
                                          AppColors.deckAccent(deck.colorValue);
                                      return DropdownMenuItem<String>(
                                        value: deck.id,
                                        child: Row(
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
                                            Expanded(
                                              child: Text(
                                                deck.name,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleSmall!
                                                    .copyWith(
                                                      fontWeight: FontWeight.w600,
                                                      color: AppColors.of(context)
                                                          .onSurface,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    }).toList(),
                                    onChanged: _isSubmitting || widget.editWord != null
                                        ? null : (newId) {
                                      if (newId != null) {
                                        setState(() => _selectedDeckId = newId);
                                      }
                                    },
                                  ),
                                ),
                              ),
                              if (_selectedDeckId == null) ...[
                                const SizedBox(height: AppSpace.s8),
                                Text(widget.editWord == null
                                    ? 'Chọn bộ thẻ hiện có trước khi lưu.'
                                    : 'Bộ thẻ đã thay đổi. Quay lại để kiểm tra từ.'),
                              ],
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
                              const SizedBox(height: AppSpace.s16),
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
          readOnly: _isSubmitting,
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
                  BorderSide(color: AppColors.of(context).outline),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.input),
              borderSide:
                  BorderSide(color: AppColors.of(context).outline),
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
