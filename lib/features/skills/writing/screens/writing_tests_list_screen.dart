import 'dart:async';

import '../../../../core/storage/user_scope.dart';
import '../../../../core/widgets/custom_loading.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kDebugMode, visibleForTesting;
import '../../../../app/theme.dart';
import '../data/writing_catalog_repository.dart';
import '../data/writing_original_completion.dart';
import '../data/writing_task2_completion.dart';
import '../models/writing_model.dart';
import 'writing_practice_screen.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/learning_ui.dart';

class WritingTestsListScreen extends StatefulWidget {
  const WritingTestsListScreen({super.key, this.loadPrompts, this.archivedFixturePrompts = const []});
  @visibleForTesting
  final List<WritingPrompt> archivedFixturePrompts;
  final Future<List<WritingPrompt>> Function()? loadPrompts;

  @override
  State<WritingTestsListScreen> createState() => _WritingTestsListScreenState();
}

enum _OriginalCompletionView { loading, ready, guest, unavailable }

class _WritingTestsListScreenState extends State<WritingTestsListScreen> {
  int _selectedMainTab = 0; // 0: Tất cả, 1: Task 1, 2: Task 2
  String _selectedSubCategory = 'all';
  final _searchController = TextEditingController();
  String _searchQuery = '';
  List<WritingPrompt> _prompts = [];
  bool _loading = true;
  bool _failed = false;
  bool _openingPractice = false;
  // Text only; no files or preferences are stored by this list.
  final _drafts = <String, String>{};
  int? _draftGeneration;
  _OriginalCompletionView _completionView = _OriginalCompletionView.loading;
  Set<String> _completedOriginalIds = const {};
  int _completionRequest = 0;
  UserLease? _completionLease;
  Map<String, String> _completedCloudTask2 = const {};
  UserLease? _cloudCompletionLease;
  int _cloudCompletionRequest = 0;

  _OriginalCompletionView get _visibleCompletionView =>
      _completionLease?.isCurrent == true ? _completionView
          : UserScope.instance.owner == null ? _OriginalCompletionView.guest
          : _OriginalCompletionView.loading;

  bool get _hasOriginalCatalogue =>
      currentOriginalWritingPromptFingerprints.isNotEmpty &&
      _prompts.where(isCurrentOriginalWritingPrompt).map((p) => p.id).toSet().length ==
          currentOriginalWritingPromptFingerprints.length;

  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_syncDraftScope);
    _draftGeneration = UserScope.instance.generation;
    _load();
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_syncDraftScope);
    _drafts.clear();
    _completionRequest++;
    _cloudCompletionRequest++;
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
      _selectedMainTab = 0;
      _selectedSubCategory = 'all';
    });
  }

  void _syncDraftScope() {
    final generation = UserScope.instance.generation;
    if (_draftGeneration != generation) {
      _drafts.clear();
      _draftGeneration = generation;
      if (mounted) {
        setState(() {
          _completedOriginalIds = const {};
          _completionLease = null;
          _completionView = _OriginalCompletionView.loading;
          _completedCloudTask2 = const {};
          _cloudCompletionLease = null;
        });
        unawaited(_refreshOriginalCompletion());
        unawaited(_refreshCloudTask2Completion());
      }
    }
  }

  Future<void> _refreshCloudTask2Completion() async {
    // The injected catalog fixture is not evidence of Cloud publication.
    final request = ++_cloudCompletionRequest;
    if (!mounted || widget.loadPrompts != null || _loading || _failed) return;
    final lease = UserScope.instance.capture();
    setState(() {
      _completedCloudTask2 = const {};
      _cloudCompletionLease = lease;
    });
    if (lease.owner == null) return;
    try {
      final repository = WritingTask2CompletionRepository(lease: lease);
      final current = await repository.currentCatalogueFingerprints();
      final receipts = await repository.read();
      if (!mounted || !lease.isCurrent || request != _cloudCompletionRequest) return;
      setState(() {
        _completedCloudTask2 = {
          for (final receipt in receipts)
            if (current[receipt.promptId] == receipt.contentFingerprint)
              receipt.promptId: receipt.contentFingerprint,
        };
      });
    } catch (_) {
      // No completion badge is shown for unverified or unavailable evidence.
      if (!mounted || !lease.isCurrent || request != _cloudCompletionRequest) return;
      setState(() => _completedCloudTask2 = const {});
    }
  }

  Future<void> _refreshOriginalCompletion() async {
    if (!mounted || !_prompts.any(isCurrentOriginalWritingPrompt)) return;
    final request = ++_completionRequest;
    final lease = UserScope.instance.capture();
    setState(() {
      _completedOriginalIds = const {};
      _completionLease = lease;
      _completionView = lease.owner == null
          ? _OriginalCompletionView.guest : _OriginalCompletionView.loading;
    });
    if (lease.owner == null) return;
    try {
      final receipts = await WritingOriginalCompletionRepository(lease: lease).read();
      final current = receipts.where((receipt) =>
          currentOriginalWritingPromptFingerprints[receipt.promptId] ==
              receipt.contentFingerprint).map((receipt) => receipt.promptId).toSet();
      if (mounted && lease.isCurrent && request == _completionRequest) {
        setState(() {
          _completedOriginalIds = current;
          _completionView = _OriginalCompletionView.ready;
        });
      }
    } catch (_) {
      if (mounted && lease.isCurrent && request == _completionRequest) {
        setState(() {
          _completedOriginalIds = const {};
          _completionView = _OriginalCompletionView.unavailable;
        });
      }
    }
  }

  Future<void> _openPrompt(WritingPrompt prompt, {required bool preview}) async {
    // Several buttons (including preview) can dispatch a queued callback
    // before the first route has painted. The first selection owns the route.
    if (!mounted || _openingPractice) return;
    setState(() => _openingPractice = true);
    final lease = UserScope.instance.capture();
    _syncDraftScope();
    final keepDraft = !preview && lease.owner != null;
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => WritingPracticeScreen(
            prompt: prompt,
            launchLease: lease,
            initialDraft: keepDraft && lease.isCurrent
                ? _drafts[prompt.id] ?? ''
                : '',
            onDraftChanged: keepDraft
                ? (text) {
                    if (!mounted || !lease.isCurrent) return;
                    if (text.isEmpty) {
                      _drafts.remove(prompt.id);
                    } else {
                      _drafts[prompt.id] = text;
                    }
                  }
                : null,
          ),
        ),
      );
    } finally {
      if (mounted) {
        _syncDraftScope();
        setState(() => _openingPractice = false);
        if (prompt.originalChart != null) {
          // The catalogue shows the durable confirmation itself. Do not let
          // the editor's transient confirmation toast obscure its action.
          ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
          unawaited(_refreshOriginalCompletion());
        }
        if (prompt.taskType == WritingTaskType.task2) {
          ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
          unawaited(_refreshCloudTask2Completion());
        }
      }
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
      _cloudCompletionRequest++;
      _completedCloudTask2 = const {};
    });
    try {
      final prompts = await (widget.loadPrompts ??
          WritingCatalogRepository.instance.getPrompts)();
      if (mounted) {
        setState(() {
          // The bundled original practice has its own reserved identity.
          final local = kDebugMode ? widget.archivedFixturePrompts : const <WritingPrompt>[];
          final localIds = local.map((prompt) => prompt.id).toSet();
          _prompts = [
            ...prompts.where((prompt) => !localIds.contains(prompt.id)),
            ...local,
          ];
          _loading = false;
        });
        unawaited(_refreshOriginalCompletion());
        unawaited(_refreshCloudTask2Completion());
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          // A failed server catalogue never substitutes application lessons.
          _prompts = kDebugMode ? widget.archivedFixturePrompts : const <WritingPrompt>[];
          _loading = false;
        });
        unawaited(_refreshOriginalCompletion());
      }
    }
  }

  final List<String> _mainTabs = [
    'Tất cả',
    'Task 1',
    'Task 2',
  ];

  final List<Map<String, String>> _task1SubFilters = [
    {'key': 'all', 'label': 'Tất cả'},
    {'key': 'barChart', 'label': 'Bar Chart'},
    {'key': 'lineGraph', 'label': 'Line Graph'},
    {'key': 'pieChart', 'label': 'Pie Chart'},
    {'key': 'table', 'label': 'Table'},
    {'key': 'map', 'label': 'Map'},
    {'key': 'process', 'label': 'Process'},
    {'key': 'mixedGraph', 'label': 'Mixed Graph'},
  ];

  final List<Map<String, String>> _task2SubFilters = [
    {'key': 'all', 'label': 'Tất cả'},
    {'key': 'opinion', 'label': 'Opinion Essay'},
    {'key': 'discussBoth', 'label': 'Discuss Both Views'},
    {'key': 'problemSolution', 'label': 'Problem & Solution'},
    {'key': 'advantagesDisadvantages', 'label': 'Advantages & Disadvantages'},
    {'key': 'twoPart', 'label': 'Two-part Question'},
  ];

  @override
  Widget build(BuildContext context) {
    final allPrompts = _prompts;
    // Local authored Task 1 remains available during a remote catalogue
    // failure. An empty Task 2 filter in that state is not a search result.
    final task2Unavailable = _failed && _selectedMainTab == 2;

    // Filter by Main Tab
    var displayed = allPrompts.where((p) {
      if (_selectedMainTab == 1) return p.taskType == WritingTaskType.task1;
      if (_selectedMainTab == 2) return p.taskType == WritingTaskType.task2;
      return true;
    }).toList();

    // Filter by Sub-Category
    if (_selectedSubCategory != 'all') {
      displayed = displayed.where((p) {
        return p.category.name == _selectedSubCategory;
      }).toList();
    }

    // Filter by Search Query
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      displayed = displayed.where((p) {
        return p.title.toLowerCase().contains(q) ||
            p.promptText.toLowerCase().contains(q) ||
            p.categoryLabel.toLowerCase().contains(q);
      }).toList();
    }

    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0.5,
        leading: const AppBackButton(),
        title: Text(
          'Luyện viết IELTS',
          style: Theme.of(context).textTheme.titleLarge!.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.of(context).onSurface,
              ),
        ),
      ),
      body: _loading
          ? const Center(child: CustomLoading())
          : _failed && _prompts.isEmpty
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('Chưa tải được đề Writing.'),
                  TextButton(onPressed: _load, child: const Text('Thử lại')),
                ]))
              : ResponsiveContent(
                  child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_failed && !task2Unavailable) ...[
                        const Text('Chưa tải được đề Writing trực tuyến. '
                            'Bạn vẫn có thể luyện đề StudyDeck biên soạn.'),
                        TextButton(onPressed: _load, child: const Text('Thử lại')),
                      ],
                      // 1. Main Tab Switcher
                      Container(
                        key: const ValueKey('writing-task-tabs-track'),
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: AppColors.of(context).surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: List.generate(_mainTabs.length, (idx) {
                            final isSelected = _selectedMainTab == idx;
                            return Expanded(
                              child: GestureDetector(
                                onTap: () {
                                  setState(() {
                                    _selectedMainTab = idx;
                                    _selectedSubCategory = 'all';
                                  });
                                },
                                child: Container(
                                  key: ValueKey('writing-task-tab-$idx'),
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 8),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? AppColors.of(context).surface
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(8),
                                    boxShadow: isSelected
                                        ? [
                                            BoxShadow(
                                              color: Colors.black
                                                  .withValues(alpha: 0.04),
                                              blurRadius: 4,
                                              offset: const Offset(0, 1),
                                            ),
                                          ]
                                        : null,
                                  ),
                                  alignment: Alignment.center,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 4),
                                    child: Text(
                                      _mainTabs[idx],
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium!
                                          .copyWith(
                                            fontWeight: isSelected
                                                ? FontWeight.bold
                                                : FontWeight.w500,
                                            color: isSelected
                                                ? AppColors.of(context).primary
                                                : AppColors.of(context)
                                                    .onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                        ),
                      ),
                      const SizedBox(height: AppSpace.s12),

                      // 2. Search Input
                      TextField(
                        controller: _searchController,
                        onChanged: (val) =>
                            setState(() => _searchQuery = val.trim()),
                        decoration: InputDecoration(
                          hintText:
                              'Tìm theo đề hoặc dạng bài',
                          hintStyle: Theme.of(context)
                              .textTheme
                              .bodyMedium!
                              .copyWith(
                                  color:
                                      AppColors.of(context).onSurfaceVariant),
                          prefixIcon: Icon(Icons.search_rounded,
                              color: AppColors.of(context).onSurfaceVariant,
                              size: AppDimensions.iconSmall),
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  tooltip: 'Xóa tìm kiếm',
                                  icon: const Icon(Icons.close_rounded),
                                  onPressed: _clearSearch,
                                )
                              : null,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          filled: true,
                          fillColor: AppColors.of(context).surface,
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.input),
                            borderSide: BorderSide(
                                color: AppColors.of(context).outlineVariant),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.input),
                            borderSide: BorderSide(
                                color: AppColors.of(context).outlineVariant),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.input),
                            borderSide: BorderSide(
                                color: AppColors.of(context).primary),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpace.s12),

                      // 3. Sub-Filters Chips (If Task 1 or Task 2 selected)
                      if (_selectedMainTab == 1 || _selectedMainTab == 2) ...[
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Wrap(
                            runSpacing: AppSpace.s8,
                            children: (_selectedMainTab == 1
                                    ? _task1SubFilters
                                    : _task2SubFilters)
                                .map((item) {
                              final isSelected =
                                  _selectedSubCategory == item['key'];
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  key: ValueKey('writing-category-${item['key']}'),
                                  label: Text(item['label']!),
                                  selected: isSelected,
                                  onSelected: (_) => setState(() =>
                                      _selectedSubCategory = item['key']!),
                                  selectedColor: AppColors.of(context).primary,
                                  backgroundColor:
                                      AppColors.of(context).surface,
                                  labelStyle: Theme.of(context)
                                      .textTheme
                                      .bodySmall!
                                      .copyWith(
                                        fontWeight: isSelected
                                            ? FontWeight.bold
                                            : FontWeight.w500,
                                        color: isSelected
                                            ? AppColors.of(context).onPrimary
                                            : AppColors.of(context)
                                                .onSurfaceVariant,
                                      ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                    side: BorderSide(
                                      color: isSelected
                                          ? AppColors.of(context).primary
                                          : AppColors.of(context)
                                              .outlineVariant,
                                    ),
                                  ),
                                  showCheckmark: false,
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        const SizedBox(height: AppSpace.s12),
                      ],

                      if (_selectedMainTab == 1 && _hasOriginalCatalogue) ...[
                        _buildOriginalProgress(),
                        const SizedBox(height: AppSpace.s12),
                      ],
                      // 4. Header with Count
                      Wrap(
                        runSpacing: AppSpace.s8,
                        alignment: WrapAlignment.spaceBetween,
                        children: [
                          Text(
                            task2Unavailable
                                ? 'Danh sách đề Task 2'
                                : 'Danh sách đề (${displayed.length})',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall!
                                .copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.of(context).onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // 5. Test Cards List
                      if (task2Unavailable)
                        LearningStatePanel(
                          key: const ValueKey('writing-task2-catalogue-error'),
                          kind: LearningStateKind.error,
                          title: 'Chưa tải được đề Task 2',
                          message: 'Thử lại để tải danh sách đề trực tuyến. '
                              'Bạn vẫn có thể luyện đề StudyDeck ở Task 1.',
                          onRetry: _load,
                        )
                      else if (_prompts.isEmpty)
                        LearningStatePanel(
                          kind: LearningStateKind.empty,
                          title: 'Chưa có đề Writing',
                          message: 'Hiện chưa có đề để luyện tập.',
                          onRetry: _load,
                        )
                      else if (displayed.isEmpty)
                        Column(
                          children: [
                            const LearningStatePanel(
                              kind: LearningStateKind.empty,
                              title: 'Không tìm thấy đề thi phù hợp',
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
                            final prompt = displayed[index];
                            return _buildPromptCard(prompt);
                          },
                        ),
                    ],
                  ),
                )),
    );
  }

  Widget _buildOriginalProgress() {
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    final total = currentOriginalWritingPromptFingerprints.length;
    final view = _visibleCompletionView;
    final ready = view == _OriginalCompletionView.ready;
    final completed = ready ? _completedOriginalIds.length : 0;
    final unavailable = view == _OriginalCompletionView.unavailable;
    final subtitle = switch (view) {
      _OriginalCompletionView.loading => 'Đang đọc tiến độ trên thiết bị…',
      _OriginalCompletionView.guest => 'Đăng nhập để lưu tiến độ.',
      _OriginalCompletionView.unavailable => 'Chưa đọc được tiến độ · Chạm để thử lại.',
      _OriginalCompletionView.ready => '$completed/$total đề đã xác nhận trên thiết bị',
    };
    final style = text.bodySmall!;
    final lineHeight = MediaQuery.textScalerOf(context).scale(style.fontSize ?? 12) *
        (style.height ?? 1.5);
    return Container(
      key: const ValueKey('writing-original-progress-panel'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Tiến độ đề tự luyện', style: text.titleSmall),
          const SizedBox(height: 4),
          SizedBox(
            height: lineHeight * 2 + 4,
            child: InkWell(
              onTap: unavailable ? _refreshOriginalCompletion : null,
              child: Text(subtitle,
                  key: const ValueKey('writing-original-progress-label'),
                  style: style, maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
          ),
          const SizedBox(height: 4),
          if (ready)
            LinearProgressIndicator(
              key: const ValueKey('writing-original-progress-bar'),
              value: completed / total,
              minHeight: 6,
              color: colors.primary,
              backgroundColor: colors.surfaceContainerHighest,
              // Keep Flutter's native numeric progress semantics. The exact
              // receipt numerator and denominator are part of the label.
              semanticsLabel: 'Tiến độ đề tự luyện trên thiết bị: '
                  '$completed/$total đề đã xác nhận',
            )
          else
            ExcludeSemantics(
              child: Container(height: 6, color: colors.surfaceContainerHighest),
            ),
        ],
      ),
    );
  }

  Widget _buildOriginalCompletionLabel(WritingPrompt prompt) {
    final colors = AppColors.of(context);
    final view = _visibleCompletionView;
    final confirmed = view == _OriginalCompletionView.ready &&
        _completedOriginalIds.contains(prompt.id);
    final label = switch (view) {
      _OriginalCompletionView.loading => 'Đang đọc tiến độ…',
      _OriginalCompletionView.guest => 'Đăng nhập để lưu tiến độ',
      _OriginalCompletionView.unavailable => 'Chưa rõ tiến độ',
      _OriginalCompletionView.ready => confirmed ? 'Đã xác nhận' : 'Chưa xác nhận',
    };
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 24),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(label,
          key: ValueKey('writing-original-completion-${prompt.id}'),
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: confirmed ? colors.primary : colors.onSurfaceVariant),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          semanticsLabel: view == _OriginalCompletionView.ready
              ? '$label hoàn thành đề trên thiết bị' : label,
        ),
      ),
    );
  }

  Widget _buildPromptCard(WritingPrompt prompt) {
    final colors = AppColors.of(context);
    Color tagBg = colors.primaryContainer;
    final preview = prompt.isPreviewOnly;
    final original = prompt.originalChart != null;
    final confirmedTask2 = _cloudCompletionLease?.isCurrent == true &&
        _completedCloudTask2.containsKey(prompt.id) &&
        _completedCloudTask2[prompt.id] == writingTask2PromptFingerprint(prompt);
    final hasDraft = !preview &&
        _draftGeneration == UserScope.instance.generation &&
        (_drafts[prompt.id]?.trim().isNotEmpty ?? false);
    Color tagText = colors.onPrimaryContainer;

    if (prompt.category == WritingCategory.problemSolution) {
      tagBg = colors.errorContainer;
      tagText = colors.onErrorContainer;
    } else if (prompt.category == WritingCategory.discussBoth) {
      tagBg = colors.primaryContainer;
      tagText = colors.onPrimaryContainer;
    } else if (prompt.category == WritingCategory.pieChart ||
        prompt.category == WritingCategory.map) {
      tagBg = LearningArea.vocabulary.backgroundFor(context);
      tagText = LearningArea.vocabulary.foregroundFor(context);
    }

    return Container(
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.of(context).outline, width: 1.5),
        boxShadow: const [
          AppColors.cardShadow,
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Row: Category Badge & Target Band
            Wrap(
              runSpacing: AppSpace.s8,
              children: [
                Container(
                  key: ValueKey('writing-prompt-category-${prompt.id}'),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: tagBg,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    prompt.categoryLabel,
                    style: Theme.of(context).textTheme.labelMedium!.copyWith(
                          fontWeight: FontWeight.bold,
                          color: tagText,
                        ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: AppColors.of(context).surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    prompt.taskType == WritingTaskType.task1
                        ? 'Task 1 (≥ ${prompt.minWords} từ)'
                        : 'Task 2 (≥ ${prompt.minWords} từ)',
                    style: Theme.of(context).textTheme.labelMedium!.copyWith(
                          fontWeight: FontWeight.w600,
                          color: AppColors.of(context).onSurfaceVariant,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Title
            Text(
              prompt.title,
              style: Theme.of(context).textTheme.titleMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurface,
                  ),
            ),
            const SizedBox(height: AppSpace.s4),

            // Prompt snippet
            Text(
              prompt.promptText,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                    color: AppColors.of(context).onSurfaceVariant,
                    height: 1.35,
                  ),
            ),
            if (original)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('Đề luyện tập do StudyDeck biên soạn · Dữ liệu minh họa'),
              ),
            if (isCurrentOriginalWritingPrompt(prompt))
              _buildOriginalCompletionLabel(prompt),
            if (confirmedTask2)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Đã xác nhận trên thiết bị',
                    style: Theme.of(context).textTheme.labelMedium),
              ),
            if (preview)
              const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                      'Đề chưa có hình biểu đồ/bản đồ đã xác minh · Chỉ xem trước.')),
            if (hasDraft)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Có bản nháp trong phiên',
                    style: Theme.of(context).textTheme.labelMedium),
              ),
            const SizedBox(height: 10),

            // Keep the duration and primary action on the same baseline,
            // with room to wrap at larger accessibility text sizes.
            OverflowBar(
              alignment: MainAxisAlignment.spaceBetween,
              spacing: AppSpace.s12,
              overflowAlignment: OverflowBarAlignment.end,
              overflowSpacing: AppSpace.s8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.timer_outlined,
                        size: AppDimensions.iconExtraSmall,
                        color: AppColors.of(context).onSurfaceVariant),
                    const SizedBox(width: AppSpace.s4),
                    Text(
                      '${prompt.timeMinutes} phút',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                          color: AppColors.of(context).onSurfaceVariant,
                          fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  onPressed: _openingPractice
                      ? null
                      : () => _openPrompt(prompt, preview: preview),
                  icon: Icon(preview || confirmedTask2 ? Icons.visibility_outlined : Icons.edit_rounded,
                      size: AppDimensions.iconExtraSmall, color: colors.onPrimary),
                  label: Text(
                    preview
                        ? 'Xem trước'
                        : (original ? 'Luyện Task 1' : confirmedTask2 ? 'Xem lại' : 'Vào viết bài'),
                    style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        color: colors.onPrimary, fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.of(context).primary,
                    foregroundColor: colors.onPrimary,
                    elevation: 0,
                    padding:
                        const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.button)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
