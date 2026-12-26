import '../../../../core/widgets/custom_loading.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import 'package:flutter/material.dart';
import '../../../../app/theme.dart';
import '../../../../app/routes/study_time_tracking.dart';
import '../../../../services/listening_service.dart';
import '../models/dictation_model.dart';
import 'listening_dictation_screen.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/learning_ui.dart';

int _compareBands(String a, String b) {
  List<double> values(String label) => label.startsWith('Band ')
      ? RegExp(r'\d+(?:\.\d+)?')
          .allMatches(label)
          .map((m) => double.parse(m.group(0)!))
          .toList()
      : [];
  final left = values(a), right = values(b);
  for (var i = 0; i < 2; i++) {
    final comparison = (i < left.length ? left[i] : double.infinity)
        .compareTo(i < right.length ? right[i] : double.infinity);
    if (comparison != 0) return comparison;
  }
  return a.compareTo(b);
}

class DictationLibraryScreen extends StatefulWidget {
  const DictationLibraryScreen({super.key});

  @override
  State<DictationLibraryScreen> createState() => _DictationLibraryScreenState();
}

class _DictationLibraryScreenState extends State<DictationLibraryScreen> {
  int _selectedTabIndex = 0;
  final _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedSort =
      'recommended'; // Source order; no personalised ranking.
  String _selectedSortLabel = 'Thứ tự mặc định';
  String? _selectedBandFilter;
  String? _selectedDifficultyFilter;

  List<DictationExercise> _allExercises = [];
  bool _isLoading = true;
  String? _errorMessage;

  final List<Map<String, String>> _categories = [
    {'key': 'all', 'label': 'Tất cả'},
    {'key': 'conversations', 'label': 'Hội thoại'},
    {'key': 'ielts_speaking', 'label': 'IELTS'},
    {'key': 'ted_ed', 'label': 'TED-Ed'},
    {'key': 'bbc_english', 'label': 'BBC 6-Min'},
    {'key': 'easy_english', 'label': 'Đời sống'},
    {'key': 'kurzgesagt', 'label': 'Khoa học'},
    {'key': 'general_tasks', 'label': 'Tổng hợp'},
    {'key': 'numbers', 'label': 'Chữ số'},
    {'key': 'spelling', 'label': 'Đánh vần'},
    {'key': 'pref_listening', 'label': 'Luyện nghe khác'},
  ];

  @override
  void initState() {
    super.initState();
    _loadExercises();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _searchQuery = '');
  }

  void _resetFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _selectedTabIndex = 0;
      _selectedBandFilter = null;
      _selectedDifficultyFilter = null;
    });
  }

  Future<void> _loadExercises({bool forceRefresh = false}) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final exercises = await ListeningService.effective
          .fetchDictationExercises(forceRefresh: forceRefresh)
          .timeout(const Duration(seconds: 30));
      if (mounted) {
        setState(() {
          _allExercises = exercises;
          if (_selectedBandFilter != null &&
              !exercises.any((e) => e.bandLevel == _selectedBandFilter)) {
            _selectedBandFilter = null;
          }
          if (_selectedDifficultyFilter != null &&
              !exercises.any((e) => e.difficultyTier == _selectedDifficultyFilter)) {
            _selectedDifficultyFilter = null;
          }
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Không thể tải danh sách chép chính tả từ máy chủ.';
          _isLoading = false;
        });
      }
    }
  }

  String _getDisplayTitle(DictationExercise ex) {
    return ex.title
        .replaceAll('IELTS: ', '')
        .replaceAll('TED-Ed: ', '')
        .replaceAll('BBC: ', '')
        .replaceAll('Giao Tiếp: ', '')
        .replaceAll('Khoa Học: ', '')
        .replaceAll('PreF: ', '')
        .replaceAll('TED Talk: ', '');
  }

  String _getTagText(DictationExercise ex) {
    if (ex.sourceTopic.isNotEmpty) return ex.sourceTopic;
    return 'Luyện nghe phản xạ';
  }

  void _showSortBottomSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(AppRadius.hero)),
      ),
      builder: (ctx) {
        final sortOptions = [
          {'key': 'recommended', 'label': 'Thứ tự mặc định'},
          {'key': 'shortest', 'label': 'Thời lượng ngắn nhất'},
          {'key': 'band_asc', 'label': 'Band điểm tăng dần'},
          {'key': 'band_desc', 'label': 'Band điểm giảm dần'},
        ];

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                  child: Text(
                    'Sắp xếp danh sách',
                    style: Theme.of(context).textTheme.titleLarge!.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppColors.of(context).onSurface,
                        ),
                  ),
                ),
                const Divider(height: 16),
                ...sortOptions.map((opt) {
                  final isSelected = _selectedSort == opt['key'];
                  return ListTile(
                    dense: true,
                    title: Text(
                      opt['label']!,
                      style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: isSelected
                                ? AppColors.of(context).primary
                                : AppColors.of(context).onSurface,
                          ),
                    ),
                    trailing: isSelected
                        ? Icon(Icons.check_rounded,
                            color: AppColors.of(context).primary,
                            size: AppDimensions.iconSmall)
                        : null,
                    onTap: () {
                      setState(() {
                        _selectedSort = opt['key']!;
                        _selectedSortLabel = opt['label']!;
                      });
                      Navigator.pop(ctx);
                    },
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showFilterBottomSheet() {
    final bands = _allExercises
        .map((e) => e.bandLevel)
        .where((band) => band.trim().isNotEmpty)
        .toSet()
        .toList()
      ..sort(_compareBands);
    final tiers = _allExercises
        .map((e) => e.difficultyTier)
        .where((tier) => tier.trim().isNotEmpty)
        .toSet()
        .toList();
    var draftTier = _selectedDifficultyFilter ?? '';
    var draftBand = _selectedBandFilter ?? '';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.hero),
        ),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDraft) {
          Widget filterField({
            required String label,
            required String selected,
            required List<String> choices,
            required ValueChanged<String?> onChanged,
          }) =>
              InputDecorator(
                decoration: InputDecoration(
                  labelText: label,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.button),
                  ),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: selected,
                    isExpanded: true,
                    items: [
                      const DropdownMenuItem(value: '', child: Text('Tất cả')),
                      for (final choice in choices)
                        DropdownMenuItem(value: choice, child: Text(choice)),
                    ],
                    onChanged: onChanged,
                  ),
                ),
              );

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Lọc bài chính tả',
                    textAlign: TextAlign.center,
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpace.s16),
                  filterField(
                    label: 'Độ khó',
                    selected: draftTier,
                    choices: tiers,
                    onChanged: (value) =>
                        setDraft(() => draftTier = value ?? ''),
                  ),
                  const SizedBox(height: AppSpace.s12),
                  filterField(
                    label: 'Band điểm',
                    selected: draftBand,
                    choices: bands,
                    onChanged: (value) =>
                        setDraft(() => draftBand = value ?? ''),
                  ),
                  const SizedBox(height: AppSpace.s16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => setDraft(() {
                            draftTier = '';
                            draftBand = '';
                          }),
                          child: const Text('Đặt lại'),
                        ),
                      ),
                      const SizedBox(width: AppSpace.s8),
                      Expanded(
                        child: FilledButton(
                          onPressed: () {
                            setState(() {
                              _selectedDifficultyFilter =
                                  draftTier.isEmpty ? null : draftTier;
                              _selectedBandFilter =
                                  draftBand.isEmpty ? null : draftBand;
                            });
                            Navigator.pop(ctx);
                          },
                          child: const Text('Áp dụng'),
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
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: AppColors.of(context).surfaceContainerLow,
        appBar: AppBar(
          backgroundColor: AppColors.of(context).surface,
          elevation: 0.5,
          leading: const AppBackButton(),
          centerTitle: true,
          title: Text(
            'Chép Chính Tả',
            style: Theme.of(context).textTheme.titleLarge!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.of(context).onSurface,
                ),
          ),
        ),
        body: const ResponsiveContent(
            child: Center(
          child: CustomLoading(),
        )),
      );
    }

    if (_errorMessage != null) {
      return Scaffold(
        backgroundColor: AppColors.of(context).surfaceContainerLow,
        appBar: AppBar(
          backgroundColor: AppColors.of(context).surface,
          elevation: 0.5,
          leading: const AppBackButton(),
          centerTitle: true,
          title: Text(
            'Chép Chính Tả',
            style: Theme.of(context).textTheme.titleLarge!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.of(context).onSurface,
                ),
          ),
        ),
        body: ResponsiveContent(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_errorMessage!),
                const SizedBox(height: AppSpace.s8),
                TextButton(
                  onPressed: () => _loadExercises(forceRefresh: true),
                  child: const Text('Thử lại'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final selectedKey = _categories[_selectedTabIndex]['key']!;
    List<DictationExercise> displayed = List.of(_allExercises);

    // Filter by Category
    if (selectedKey != 'all') {
      displayed =
          _allExercises.where((e) => e.category == selectedKey).toList();
    }

    if (_selectedDifficultyFilter != null) {
      displayed = displayed
          .where((e) => e.difficultyTier == _selectedDifficultyFilter)
          .toList();
    }

    // Filter by Band if set
    if (_selectedBandFilter != null) {
      displayed =
          displayed.where((e) => e.bandLevel == _selectedBandFilter).toList();
    }

    // Filter by Search Query
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      displayed = displayed.where((e) {
        return e.title.toLowerCase().contains(q) ||
            e.sourceTopic.toLowerCase().contains(q) ||
            _getTagText(e).toLowerCase().contains(q) ||
            e.bandLevel.toLowerCase().contains(q);
      }).toList();
    }

    // Sorting
    if (_selectedSort == 'shortest') {
      displayed.sort((a, b) => a.durationMinutes.compareTo(b.durationMinutes));
    } else if (_selectedSort == 'band_asc' || _selectedSort == 'band_desc') {
      final direction = _selectedSort == 'band_asc' ? 1 : -1;
      displayed.sort((a, b) {
        final comparison = _compareBands(a.bandLevel, b.bandLevel) * direction;
        return comparison == 0 ? a.id.compareTo(b.id) : comparison;
      });
    }

    return Scaffold(
      backgroundColor: AppColors.of(context).surfaceContainerLow,
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0.5,
        leading: const AppBackButton(),
        centerTitle: true,
        title: Text(
          'Chép Chính Tả',
          style: Theme.of(context).textTheme.titleLarge!.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.of(context).onSurface,
              ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.of(context).surface,
                borderRadius: BorderRadius.circular(AppRadius.button),
                border: Border.all(color: AppColors.ink, width: 1.8),
              ),
              child: IconButton(
                padding: EdgeInsets.zero,
                icon: Icon(
                  Icons.filter_alt_outlined,
                  size: AppDimensions.iconSmall,
                  color: AppColors.of(context).onSurfaceVariant,
                ),
                tooltip: 'Lọc bài chính tả',
                onPressed: _showFilterBottomSheet,
              ),
            ),
          ),
        ],
      ),
      body: ResponsiveContent(
          child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _searchController,
              onChanged: (val) => setState(() => _searchQuery = val.trim()),
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium!
                  .copyWith(color: AppColors.of(context).onSurface),
              decoration: InputDecoration(
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                hintText: 'Tìm theo chủ đề, band điểm...',
                hintStyle: Theme.of(context)
                    .textTheme
                    .bodyMedium!
                    .copyWith(color: AppColors.of(context).onSurfaceVariant),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: AppColors.of(context).primary,
                  size: AppDimensions.iconMedium,
                ),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        tooltip: 'Xóa tìm kiếm',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: _clearSearch,
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 14),

            // 2. Category Tabs
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Wrap(
                runSpacing: AppSpace.s8,
                children: List.generate(_categories.length, (idx) {
                  final isSelected = _selectedTabIndex == idx;
                  final item = _categories[idx];
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      onTap: () => setState(() => _selectedTabIndex = idx),
                      child: Container(
                        key: ValueKey('dictation-category-tab-$idx'),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 7.5),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppColors.of(context).primary
                              : AppColors.of(context).surface,
                          borderRadius: BorderRadius.circular(AppRadius.button),
                          border: Border.all(
                            color: isSelected
                                ? AppColors.of(context).primary
                                : AppColors.of(context).outlineVariant,
                          ),
                        ),
                        child: Text(
                          item['label']!,
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium!
                              .copyWith(
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.w600,
                                color: isSelected
                                    ? AppColors.of(context).onPrimary
                                    : AppColors.of(context).onSurfaceVariant,
                              ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(height: 18),

            // 3. Section Title & Sort Indicator
            Wrap(
              runSpacing: AppSpace.s8,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Wrap(
                  runSpacing: AppSpace.s8,
                  children: [
                    Text(
                      'Danh sách bài học',
                      style: Theme.of(context).textTheme.titleMedium!.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.of(context).onSurface,
                          ),
                    ),
                    const SizedBox(width: AppSpace.s8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.of(context).primaryContainer,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '${displayed.length}',
                        style:
                            Theme.of(context).textTheme.labelMedium!.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.of(context).primary,
                                ),
                      ),
                    ),
                  ],
                ),
                GestureDetector(
                  onTap: _showSortBottomSheet,
                  child: Wrap(
                    runSpacing: AppSpace.s8,
                    children: [
                      Text(
                        _selectedSortLabel,
                        style: Theme.of(context).textTheme.titleSmall!.copyWith(
                              fontWeight: FontWeight.w500,
                              color: AppColors.of(context).onSurfaceVariant,
                            ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: AppDimensions.iconSmall,
                        color: AppColors.of(context).onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s12),

            // 4. Exercise Cards List (Form vuông bo 12px)
            if (_allExercises.isEmpty)
              LearningStatePanel(
                kind: LearningStateKind.empty,
                title: 'Chưa có bài chép chính tả',
                message: 'Hiện chưa có bài để luyện tập.',
                onRetry: () => _loadExercises(forceRefresh: true),
              )
            else if (displayed.isEmpty)
              Column(
                children: [
                  const LearningStatePanel(
                    kind: LearningStateKind.empty,
                    title: 'Không tìm thấy bài nghe phù hợp',
                    message: 'Thử từ khóa khác hoặc xóa bộ lọc.',
                  ),
                  OutlinedButton(
                    onPressed: _resetFilters,
                    child: const Text('Xóa bộ lọc'),
                  ),
                ],
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: displayed.length,
                separatorBuilder: (_, __) =>
                    const SizedBox(height: AppSpace.s12),
                itemBuilder: (context, index) {
                  final item = displayed[index];
                  return _buildExerciseCard(item);
                },
              ),
            const SizedBox(height: AppSpace.s24),
          ],
        ),
      )),
    );
  }

  Widget _buildExerciseCard(DictationExercise exercise) {
    final colors = AppColors.of(context);
    Color badgeColor = colors.primaryContainer;
    Color badgeTextColor = colors.onPrimaryContainer;
    String categoryName = 'IELTS';

    if (exercise.category == 'conversations') {
      badgeColor = LearningArea.listening.backgroundFor(context);
      badgeTextColor = LearningArea.listening.foregroundFor(context);
      categoryName = 'HỘI THOẠI';
    } else if (exercise.category == 'ted_ed') {
      badgeColor = colors.errorContainer;
      badgeTextColor = colors.onErrorContainer;
      categoryName = 'TED-Ed';
    } else if (exercise.category == 'bbc_english') {
      badgeColor = LearningArea.grammar.backgroundFor(context);
      badgeTextColor = LearningArea.grammar.foregroundFor(context);
      categoryName = 'BBC 6-Min';
    } else if (exercise.category == 'easy_english') {
      badgeColor = LearningArea.vocabulary.backgroundFor(context);
      badgeTextColor = LearningArea.vocabulary.foregroundFor(context);
      categoryName = 'GIAO TIẾP';
    } else if (exercise.category == 'kurzgesagt') {
      badgeColor = colors.primaryContainer;
      badgeTextColor = colors.onPrimaryContainer;
      categoryName = 'KHOA HỌC';
    } else if (exercise.category == 'pref_listening') {
      badgeColor = LearningArea.listening.backgroundFor(context);
      badgeTextColor = LearningArea.listening.foregroundFor(context);
      categoryName = 'PRE-F';
    } else {
      badgeColor = colors.primaryContainer;
      badgeTextColor = colors.onPrimaryContainer;
      categoryName = 'TỔNG HỢP';
    }

    final difficulty = exercise.difficultyTier;
    final difficultyBg = difficulty == 'Dễ'
        ? LearningArea.vocabulary.backgroundFor(context)
        : difficulty == 'Vừa'
            ? LearningArea.grammar.backgroundFor(context)
            : colors.errorContainer;
    final difficultyInk = difficulty == 'Dễ'
        ? LearningArea.vocabulary.foregroundFor(context)
        : difficulty == 'Vừa'
            ? LearningArea.grammar.foregroundFor(context)
            : colors.onErrorContainer;
    final displayTitle = _getDisplayTitle(exercise);
    final tagText = _getTagText(exercise);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.of(context).outline, width: 1.5),
        boxShadow: const [
          AppColors.cardShadow,
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                settings: activeStudyRouteSettings,
                builder: (context) =>
                    ListeningDictationScreen(exercise: exercise),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row: Badges & Stats
                Wrap(
                  runSpacing: AppSpace.s8,
                  children: [
                    Container(
                      key: ValueKey('dictation-category-${exercise.id}'),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: badgeColor,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        categoryName,
                        style:
                            Theme.of(context).textTheme.labelMedium!.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: badgeTextColor,
                                ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      key: ValueKey('dictation-difficulty-${exercise.id}'),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: difficultyBg,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: difficultyInk,
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        difficulty,
                        style:
                            Theme.of(context).textTheme.labelMedium!.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: difficultyInk,
                                ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.of(context).surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        exercise.bandLevel,
                        style:
                            Theme.of(context).textTheme.labelMedium!.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.of(context).onSurfaceVariant,
                                ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.of(context).surfaceContainerLow,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                            color: AppColors.of(context).outlineVariant,
                            width: 0.6),
                      ),
                      child: Wrap(
                        runSpacing: AppSpace.s8,
                        children: [
                          Icon(Icons.timer_outlined,
                              size: AppDimensions.iconExtraSmall,
                              color: AppColors.of(context).onSurfaceVariant),
                          const SizedBox(width: AppSpace.s4),
                          Text(
                            '~${exercise.durationMinutes}p · ${exercise.totalSentences} câu',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.of(context).onSurface,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Title
                Text(
                  displayTitle,
                  style: Theme.of(context).textTheme.titleMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).onSurface,
                        letterSpacing: -0.2,
                      ),
                ),
                const SizedBox(height: AppSpace.s12),

                // Bottom Row: Hashtag & "Luyện tập" Button
                Wrap(
                  runSpacing: AppSpace.s8,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.of(context).surfaceContainerLow,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Wrap(
                        runSpacing: AppSpace.s8,
                        children: [
                          Text(
                            '# ',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                  color: AppColors.of(context).primary,
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                          Text(
                            tagText,
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                  color: AppColors.of(context).onSurfaceVariant,
                                  fontWeight: FontWeight.w500,
                                ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      key: ValueKey('dictation-start-${exercise.id}'),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(
                        color: AppColors.of(context).primary,
                        borderRadius: BorderRadius.circular(AppRadius.button),
                        border: Border.all(color: AppColors.ink, width: 1.8),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.of(context)
                                .primary
                                .withValues(alpha: 0.25),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      child: Wrap(
                        runSpacing: AppSpace.s8,
                        children: [
                          Icon(Icons.play_arrow_rounded,
                              size: AppDimensions.iconExtraSmall,
                              color: colors.onPrimary),
                          const SizedBox(width: AppSpace.s4),
                          Text(
                            'Luyện tập',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: colors.onPrimary,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
