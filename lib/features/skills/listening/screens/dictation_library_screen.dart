import '../../../../core/widgets/custom_loading.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kDebugMode, visibleForTesting;
import '../../../../app/theme.dart';
import '../../../../app/routes/study_time_tracking.dart';
import '../../../../services/listening_service.dart';
import '../../../../services/dictation_score_repository.dart';
import '../../../../core/storage/user_scope.dart';
import '../models/dictation_model.dart';
import '../data/dictation_original_practice.dart';
import 'listening_dictation_screen.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/learning_ui.dart';

typedef _BandOrder = ({int scale, double lower, double upper});

_BandOrder _bandOrder(String label) {
  final normalized = label.trim();
  final ielts = RegExp(r'^Band\s+(\d+(?:\.\d+)?)(?:\s*[-–—]\s*(\d+(?:\.\d+)?))?$',
      caseSensitive: false).firstMatch(normalized);
  if (ielts != null) {
    final lower = double.tryParse(ielts.group(1)!);
    final upper = double.tryParse(ielts.group(2) ?? ielts.group(1)!);
    if (lower != null && upper != null && lower >= 0 &&
        upper <= 9 && lower <= upper) {
      return (scale: 0, lower: lower, upper: upper);
    }
  }
  // CEFR levels are ordinal in their own scale, never an IELTS Band value.
  const levels = ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'];
  final cefr = RegExp(r'^(?:CEFR\s+)?([ABC][12])(?:\s*[-–—]\s*([ABC][12]))?$',
      caseSensitive: false).firstMatch(normalized);
  if (cefr != null) {
    final lower = levels.indexOf(cefr.group(1)!.toUpperCase());
    final upper = levels.indexOf((cefr.group(2) ?? cefr.group(1)!).toUpperCase());
    if (lower >= 0 && lower <= upper) {
      return (scale: 1, lower: lower.toDouble(), upper: upper.toDouble());
    }
  }
  return (scale: 2, lower: 0, upper: 0);
}

String _bandGroupName(int scale) => switch (scale) {
  0 => 'IELTS Band',
  1 => 'CEFR',
  _ => 'Khác / Chưa xác định',
};

int _compareBands(String a, String b, {bool descending = false}) {
  final left = _bandOrder(a), right = _bandOrder(b);
  // Reversing a numeric sort must not move unknown/CEFR groups above IELTS.
  final scale = left.scale.compareTo(right.scale);
  if (scale != 0) return scale;
  var comparison = left.lower.compareTo(right.lower);
  if (comparison == 0) comparison = left.upper.compareTo(right.upper);
  if (comparison != 0) return descending ? -comparison : comparison;
  // Deterministic fallback, independently of the numeric direction.
  return a.compareTo(b);
}

class DictationLibraryScreen extends StatefulWidget {
  const DictationLibraryScreen({super.key, this.archivedFixtureExercises = const []});
  @visibleForTesting
  final List<DictationExercise> archivedFixtureExercises;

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
  bool _openingExercise = false;
  int _historyGeneration = 0;
  UserLease? _historyLease;
  Map<String, DictationPracticeScore> _latestScores = {};
  Set<String> _ambiguousOriginalScores = {};
  bool _historyAvailable = false;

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
    UserScope.instance.addListener(_refreshHistory);
    _loadExercises();
    _refreshHistory();
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_refreshHistory);
    ++_historyGeneration;
    _searchController.dispose();
    super.dispose();
  }

  // Recent device-local receipts are historical evidence only. They are
  // never used to claim current-content mastery from catalogue metadata.
  Future<void> _refreshHistory() async {
    final generation = ++_historyGeneration;
    final lease = UserScope.instance.capture();
    if (!mounted) return;
    if (_historyLease?.generation != lease.generation ||
        _historyLease?.owner != lease.owner) {
      setState(() {
        _historyLease = lease;
        _latestScores = {};
        _ambiguousOriginalScores = {};
        _historyAvailable = false;
      });
    } else {
      setState(() => _historyAvailable = false);
    }
    if (lease.owner == null) return;
    try {
      final history = await DictationScoreRepository().readHistory();
      if (!mounted || !lease.isCurrent || generation != _historyGeneration) {
        return;
      }
      final recent = <String, DictationPracticeScore>{};
      final ambiguous = <String>{};
      for (final receipt in history) {
        final prior = recent[receipt.exerciseId];
        if (prior == null) {
          recent[receipt.exerciseId] = receipt;
        } else if (DictationOriginalPractice.exerciseById(receipt.exerciseId) != null &&
            prior.completedAt == receipt.completedAt &&
            prior.attemptId != receipt.attemptId) {
          // Equal latest timestamps cannot choose a convenient receipt.
          ambiguous.add(receipt.exerciseId);
        }
      }
      setState(() {
        _latestScores = recent;
        _ambiguousOriginalScores = ambiguous;
        _historyAvailable = true;
      });
    } catch (_) {
      if (mounted && lease.isCurrent && generation == _historyGeneration) {
        setState(() {
          _latestScores = {};
          _ambiguousOriginalScores = {};
          _historyAvailable = false;
        });
      }
    }
  }

  Future<void> _openExercise(DictationExercise exercise) async {
    if (_openingExercise || !mounted) return;
    final lease = UserScope.instance.capture();
    _openingExercise = true;
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          settings: activeStudyRouteSettings,
          builder: (_) => ListeningDictationScreen(
            exercise: exercise, launchLease: lease,
          ),
        ),
      );
    } finally {
      _openingExercise = false;
      if (mounted) await _refreshHistory();
    }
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
    return ex.sourceTopic.trim();
  }

  void _showSortBottomSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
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
          child: SingleChildScrollView(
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


  bool get _originalHistoryCurrent => _historyAvailable &&
      _historyLease?.owner != null && _historyLease?.isCurrent == true;

  DictationPracticeScore? _originalLatest(DictationExercise exercise) {
    if (!_originalHistoryCurrent ||
        _ambiguousOriginalScores.contains(exercise.id)) {
      return null;
    }
    final receipt = _latestScores[exercise.id];
    final fingerprint = dictationExerciseFingerprint(exercise);
    if (receipt == null || fingerprint == null ||
        receipt.contentFingerprint != fingerprint ||
        receipt.totalCount != exercise.sentences.length ||
        receipt.completedAt.isAfter(DateTime.now().toUtc())) {
      return null;
    }
    return receipt;
  }

  Widget _originalExerciseTile(DictationExercise exercise) {
    final theme = exercise.id.split('-').last;
    final count = exercise.sentences.length;
    final title = exercise.title.replaceFirst('StudyDeck · ', '');
    final receipt = _originalLatest(exercise);
    final incompatible = receipt == null && _originalHistoryCurrent &&
        _latestScores.containsKey(exercise.id);
    // Preserve the compact direct chips for a first visit/guest with no
    // retained result. Expand only a chip with actual current evidence.
    final Widget label;
    if (receipt != null) {
      label = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title),
          Text('Đã kiểm tra ${receipt.checkedCount}/$count câu · Lượt gần nhất'),
          const SizedBox(height: AppSpace.s4),
          SizedBox(
            width: 120,
            child: LinearProgressIndicator(
              key: ValueKey('dictation-original-progress-$theme'),
              value: receipt.checkedCount / count,
              semanticsLabel: 'Lượt gần nhất, ${receipt.checkedCount}/$count câu đã kiểm tra',
              semanticsValue: (receipt.checkedCount * 100 / count).round().toString(),
            ),
          ),
        ],
      );
    } else if (incompatible) {
      label = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title),
          Text('$count câu · Chưa có kết quả khớp'),
        ],
      );
    } else {
      label = Text('$title · $count câu');
    }
    return ActionChip(
      key: ValueKey('dictation-original-$theme'),
      label: label,
      avatar: const Icon(Icons.volume_up_rounded),
      onPressed: () => _openExercise(exercise),
    );
  }

  // A separate, network-independent original set. Do not mingle its 15
  // independently authored sentences with remote IELTS/BBC/TED catalogue
  // counts, band filters, or estimated duration.
  Widget _originalPanel({bool ignoreCloudFilters = false}) {
    final query = ignoreCloudFilters ? '' : _searchQuery.toLowerCase();
    if (!ignoreCloudFilters && (_selectedTabIndex != 0 ||
        _selectedBandFilter != null || _selectedDifficultyFilter != null)) {
      return const SizedBox.shrink();
    }
    final exercises = (kDebugMode ? widget.archivedFixtureExercises : const <DictationExercise>[]).where((exercise) =>
        query.isEmpty || exercise.title.toLowerCase().contains(query) ||
        exercise.sourceTopic.toLowerCase().contains(query)).toList();
    if (exercises.isEmpty) return const SizedBox.shrink();
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s12),
      child: Card(
        margin: EdgeInsets.zero,
        color: colors.surface,
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Chép chính tả StudyDeck',
                style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: AppSpace.s4),
              Text('15 câu · Bản đọc máy có sẵn',
                style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: AppSpace.s8),
              Wrap(
                spacing: AppSpace.s8,
                runSpacing: AppSpace.s8,
                children: [for (final exercise in exercises) _originalExerciseTile(exercise)],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _offlineCatalogueState(Widget state) => ResponsiveContent(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpace.s16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [_originalPanel(ignoreCloudFilters: true), state],
        ),
      ),
    );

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
        body: _offlineCatalogueState(const Center(child: CustomLoading())),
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
        body: _offlineCatalogueState(Center(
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
        )),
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

    // Sorting within each independent scale, not a comparison of IELTS vs CEFR.
    final bandSort = _selectedSort == 'band_asc' || _selectedSort == 'band_desc';
    if (_selectedSort == 'shortest') {
      displayed.sort((a, b) => a.durationMinutes.compareTo(b.durationMinutes));
    } else if (bandSort) {
      displayed.sort((a, b) {
        final comparison = _compareBands(a.bandLevel, b.bandLevel,
            descending: _selectedSort == 'band_desc');
        return comparison == 0 ? a.id.compareTo(b.id) : comparison;
      });
    }
    final showBandGroups = bandSort && displayed.map((exercise) =>
        _bandOrder(exercise.bandLevel).scale).toSet().length > 1;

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
            _originalPanel(),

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
                  final scale = _bandOrder(item.bandLevel).scale;
                  if (showBandGroups && (index == 0 ||
                      _bandOrder(displayed[index - 1].bandLevel).scale != scale)) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(header: true, child: Text(_bandGroupName(scale),
                            style: Theme.of(context).textTheme.titleSmall)),
                        const SizedBox(height: AppSpace.s8),
                        _buildExerciseCard(item),
                      ],
                    );
                  }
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
    String categoryName = _categories
            .where((category) => category['key'] == exercise.category)
            .firstOrNull?['label'] ??
        'Chính tả';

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
      categoryName = 'Luyện nghe khác';
    } else {
      badgeColor = colors.primaryContainer;
      badgeTextColor = colors.onPrimaryContainer;

    }

    // Summary rows may not contain a sentence count or difficulty tier yet.
    final difficulty = exercise.totalSentences > 0 ||
            exercise.declaredDifficultyTier?.trim().isNotEmpty == true
        ? exercise.difficultyTier : 'Chưa rõ độ khó';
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
    final receipt = _historyLease?.isCurrent == true
        ? _latestScores[exercise.id] : null;
    final countLabel = exercise.totalSentences > 0
        ? '${exercise.totalSentences} câu' : 'Chưa rõ số câu';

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
          onTap: () => _openExercise(exercise),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: LearningArea.listening.backgroundFor(context),
                        borderRadius: BorderRadius.circular(AppRadius.button),
                        border: Border.all(
                          color: LearningArea.listening.foregroundFor(context),
                        ),
                      ),
                      child: Icon(Icons.keyboard_alt_outlined,
                        size: AppDimensions.iconMedium,
                        color: LearningArea.listening.foregroundFor(context)),
                    ),
                    const SizedBox(width: AppSpace.s12),
                    Expanded(
                      child: Container(
                        key: ValueKey('dictation-start-${exercise.id}'),
                        decoration: BoxDecoration(color: colors.surface),
                        child: Text(
                          displayTitle,
                          style: Theme.of(context).textTheme.titleMedium!
                              .copyWith(fontWeight: FontWeight.bold,
                                  color: colors.onSurface),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpace.s4),
                    Icon(Icons.chevron_right_rounded,
                        color: colors.onSurfaceVariant),
                  ],
                ),
                const SizedBox(height: AppSpace.s8),
                Wrap(
                  spacing: AppSpace.s8,
                  runSpacing: AppSpace.s8,
                  children: [
                    Container(
                      key: ValueKey('dictation-category-${exercise.id}'),
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: badgeColor, borderRadius: BorderRadius.circular(4)),
                      child: Text(categoryName,
                          style: Theme.of(context).textTheme.labelMedium!
                              .copyWith(fontWeight: FontWeight.bold, color: badgeTextColor)),
                    ),
                    Container(
                      key: ValueKey('dictation-difficulty-${exercise.id}'),
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: difficultyBg, borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: difficultyInk, width: .8)),
                      child: Text(difficulty,
                          style: Theme.of(context).textTheme.labelMedium!
                              .copyWith(fontWeight: FontWeight.bold, color: difficultyInk)),
                    ),
                    if (exercise.bandLevel.trim().isNotEmpty)
                      Text(exercise.bandLevel,
                          style: Theme.of(context).textTheme.labelMedium!
                              .copyWith(color: colors.onSurfaceVariant)),
                  ],
                ),
                const SizedBox(height: AppSpace.s8),
                Text('~${exercise.durationMinutes} phút · $countLabel',
                    style: Theme.of(context).textTheme.bodySmall!
                        .copyWith(color: colors.onSurfaceVariant)),
                if (tagText.isNotEmpty && tagText != displayTitle)
                  Text(tagText, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall!
                          .copyWith(color: colors.onSurfaceVariant)),
                if (receipt != null) ...[
                  const SizedBox(height: AppSpace.s8),
                  Text('Lượt trước trên máy: ${receipt.checkedCount}/${receipt.totalCount} câu đã kiểm tra',
                      style: Theme.of(context).textTheme.bodySmall!
                          .copyWith(color: colors.onSurfaceVariant)),
                  const SizedBox(height: AppSpace.s4),
                  LinearProgressIndicator(
                    value: receipt.checkedCount / receipt.totalCount,
                    semanticsLabel: 'Tiến độ lượt trước trên máy',
                    minHeight: 5,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
