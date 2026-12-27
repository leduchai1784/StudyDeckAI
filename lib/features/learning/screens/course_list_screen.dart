import 'dart:math' as math;

import '../../../core/widgets/custom_loading.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/responsive/responsive_builder.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../../services/cloud_learning_catalog.dart';
import '../../../services/roadmap_progress_service.dart';
import '../../grammar/data/grammar_lessons_repository.dart';
import '../../grammar/models/grammar_lesson_model.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/learn_hub.dart';

class CourseListScreen extends StatefulWidget {
  const CourseListScreen(
      {super.key, this.showAppBar = true, this.active = true});

  final bool showAppBar;
  final bool active;

  @override
  State<CourseListScreen> createState() => _CourseListScreenState();
}

class _CourseListScreenState extends State<CourseListScreen> {
  late UserLease _lease;
  late RoadmapProgressService _roadmapService;
  int _loadVersion = 0;
  bool _openingLesson = false;
  final TextEditingController _searchController = TextEditingController();

  // Null is unavailable, not zero. The legacy completion ledger is local
  // only; it must not be presented as server-verified Cloud completion.
  Set<String>? _completedIds;
  List<GrammarLessonModel> _allRefLessons = [];
  List<GrammarLessonModel> _allAdvLessons = [];
  bool _isLoading = true;
  bool _loadError = false;
  String _searchQuery = '';
  int _selectedTabIndex = 0; // 0: Toàn Tập (6 Phần Lớn), 1: Nâng Cao Theo Band
  int?
      _selectedPart; // null: Màn chính 6 thẻ lớn (Level 1), 1..6: Chi tiết phần đã chọn (Level 2)

  List<Map<String, dynamic>> get _partHeaders => [
        {
          'partNumber': 1,
          'badge': '01',
          'title': 'Từ Loại & Cấu Tạo Từ',
          'badgeBg': AppTheme.tintIndigoBg,
          'badgeColor': AppTheme.tintIndigoText,
        },
        {
          'partNumber': 2,
          'badge': '02',
          'title': 'Động Từ & Thì',
          'badgeBg': AppTheme.successContainer,
          'badgeColor': AppTheme.success,
        },
        {
          'partNumber': 3,
          'badge': '03',
          'title': 'Mệnh Đề & Cấu Trúc Câu',
          'badgeBg': AppTheme.tintPurpleBg,
          'badgeColor': AppTheme.tintPurpleText,
        },
        {
          'partNumber': 4,
          'badge': '04',
          'title': 'Cấu Trúc Câu & Nhấn Mạnh',
          'badgeBg': AppTheme.tintAmberBg,
          'badgeColor': AppTheme.tintAmberText,
        },
        {
          'partNumber': 5,
          'badge': '05',
          'title': 'Liên Kết & Trình Bày',
          'badgeBg': AppTheme.successContainer,
          'badgeColor': AppTheme.success,
        },
        {
          'partNumber': 6,
          'badge': '06',
          'title': 'Ôn Tập Cho IELTS',
          'badgeBg': AppColors.of(context).errorContainer,
          'badgeColor': AppColors.of(context).error,
        },
      ];

  @override
  void initState() {
    super.initState();
    _lease = UserScope.instance.capture();
    _roadmapService = RoadmapProgressService();
    UserScope.instance.addListener(_onOwnerChanged);
    _loadData();
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_onOwnerChanged);
    ++_loadVersion;
    _searchController.dispose();
    super.dispose();
  }

  static String _normalizeText(String text) {
    var str = text.toLowerCase().trim();
    const withDia =
        'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
    const withoutDia =
        'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
    for (int i = 0; i < withDia.length; i++) {
      str = str.replaceAll(withDia[i], withoutDia[i]);
    }
    return str;
  }

  bool _matchesQuery(GrammarLessonModel l, String rawQ, String normQ) {
    if (rawQ.isEmpty) return true;
    bool hit(String text) =>
        text.toLowerCase().contains(rawQ) ||
        _normalizeText(text).contains(normQ);

    return hit(l.title) ||
        hit(l.titleVi) ||
        hit(l.titleEn) ||
        l.subtopics.any((s) => hit(s.title));
  }

  void _onOwnerChanged() {
    if (!mounted || _lease.isCurrent) return;
    _lease = UserScope.instance.capture();
    _roadmapService = RoadmapProgressService();
    _completedIds = null;
    _loadData();
  }

  Future<void> _loadData() async {
    if (!mounted || !_lease.isCurrent) return;
    final lease = _lease;
    final version = ++_loadVersion;
    setState(() {
      _isLoading = true;
      _loadError = false;
    });
    bool current() =>
        mounted && lease.isCurrent && identical(_lease, lease) &&
        version == _loadVersion;
    try {
      Set<String>? completed;
      if (!CloudLearningCatalog.enabled && lease.owner != null) {
        try {
          completed = await _roadmapService.getAllCompletedLessonIds();
        } catch (_) {
          // A corrupt completion read must not block the catalog or become 0.
        }
      }
      if (!current()) return;
      final ref = await GrammarLessonsRepository.instance
          .getReferenceLessons()
          .timeout(const Duration(seconds: 20));
      final adv = await GrammarLessonsRepository.instance.getAdvancedLessons();
      if (!current()) return;
      setState(() {
        _completedIds = completed;
        _allRefLessons = ref;
        _allAdvLessons = adv;
        _isLoading = false;
      });
    } catch (_) {
      if (current()) {
        setState(() {
          _completedIds = null;
          _isLoading = false;
          _loadError = true;
        });
      }
    }
  }

  Future<void> _openLesson(GrammarLessonModel lesson) async {
    final lease = _lease;
    if (!mounted || !widget.active || !lease.isCurrent ||
        _openingLesson || lesson.id.trim().isEmpty) {
      return;
    }
    _openingLesson = true;
    try {
      // The destination owns its current section selector and access checks.
      // Keep the same typed route payload as the former whole-lesson button.
      await context.push('/grammar/lesson', extra: {
        'lessonId': lesson.id,
        'initialSubtopicIndex': 0,
        'launchLease': lease,
      });
      if (mounted && lease.isCurrent && identical(_lease, lease)) {
        await _loadData();
      }
    } catch (_) {
      if (mounted && lease.isCurrent && identical(_lease, lease)) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
          content: Text('Chưa mở được bài học. Vui lòng thử lại.'),
        ));
      }
    } finally {
      _openingLesson = false;
    }
  }

  Future<void> _reloadCatalog() async {
    if (!mounted || !_lease.isCurrent) return;
    GrammarLessonsRepository.instance.clearCache();
    await _loadData();
  }

  void _clearQuery() {
    _searchController.clear();
    setState(() => _searchQuery = '');
  }

  @override
  Widget build(BuildContext context) {
    if (!_lease.isCurrent) {
      return const LearningStatePanel(kind: LearningStateKind.loading);
    }
    final rawQ = _searchQuery.toLowerCase();
    final normQ = _normalizeText(_searchQuery);
    final refLessons =
        _allRefLessons.where((l) => _matchesQuery(l, rawQ, normQ)).toList();
    final advLessons =
        _allAdvLessons.where((l) => _matchesQuery(l, rawQ, normQ)).toList();

    final activePart = _selectedPart != null
        ? _partHeaders.firstWhere(
            (p) => p['partNumber'] == _selectedPart,
            orElse: () => _partHeaders.first,
          )
        : null;

    return PopScope(
      canPop: _selectedPart == null || !widget.active,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && widget.active && _selectedPart != null) {
          setState(() => _selectedPart = null);
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.backgroundOf(context),
        appBar: !widget.showAppBar
            ? null
            : AppBar(
                backgroundColor: AppColors.of(context).surface,
                elevation: 0.5,
                leading: _selectedPart != null
                    ? AppBackButton(
                        tooltip: 'Quay lại 6 Phần lớn',
                        onPressed: () => setState(() => _selectedPart = null),
                      )
                    : null,
                title: Text(
                  activePart != null
                      ? 'Phần ${activePart['badge']}: ${activePart['title']}'
                      : 'Ngữ pháp',
                  style: Theme.of(context).textTheme.titleLarge!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).onSurface,
                      ),
                ),
              ),
        body: ResponsiveContent(
            child: SafeArea(
          child: _isLoading
              ? Center(
                  child: CustomLoading(color: AppColors.of(context).primary))
              : _loadError
                  ? Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(AppSpace.s16),
                        child: LearningStatePanel(
                          kind: LearningStateKind.error,
                          title: 'Không thể tải bài học ngữ pháp.',
                          message: 'Kiểm tra kết nối rồi tải lại danh sách.',
                          onRetry: _reloadCatalog,
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _reloadCatalog,
                      color: AppColors.of(context).primary,
                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_selectedPart == null) ...[
                              // Ô tìm kiếm ngữ pháp (Chỉ hiện ở Màn chính Level 1)
                              TextField(
                                controller: _searchController,
                                onChanged: (val) =>
                                    setState(() => _searchQuery = val.trim()),
                                decoration: InputDecoration(
                                  hintText:
                                      'Tìm chủ đề ngữ pháp',
                                  hintStyle: Theme.of(context)
                                      .textTheme
                                      .bodyMedium!
                                      .copyWith(
                                          color: AppColors.of(context)
                                              .onSurfaceVariant),
                                  prefixIcon: Icon(Icons.search_rounded,
                                      color: AppColors.of(context)
                                          .onSurfaceVariant,
                                      size: AppDimensions.iconSmall),
                                  suffixIcon: _searchQuery.isNotEmpty
                                      ? IconButton(
                                          icon: Icon(Icons.close_rounded,
                                              color: AppColors.of(context)
                                                  .onSurfaceVariant,
                                              size: AppDimensions.iconSmall),
                                          tooltip: 'Xóa từ khóa',
                                          onPressed: _clearQuery,
                                        )
                                      : null,
                                  contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 10),
                                  filled: true,
                                  fillColor: AppColors.of(context).surface,
                                  border: OutlineInputBorder(
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.input),
                                    borderSide: BorderSide(
                                        color: AppColors.of(context)
                                            .outlineVariant),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.input),
                                    borderSide: BorderSide(
                                        color: AppColors.of(context)
                                            .outlineVariant),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.input),
                                    borderSide: BorderSide(
                                        color: AppColors.of(context).primary),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),

                              // 2-Tab Selector: Toàn Tập vs Nâng Cao Theo Band (Chỉ hiện ở Màn chính Level 1)
                              _buildTabBar(),
                              const SizedBox(height: 14),

                              // Nội dung theo Tab ở Level 1
                              if (_selectedTabIndex == 0) ...[
                                if (_allRefLessons.isEmpty)
                                  _buildCatalogEmpty(advanced: false)
                                else if (_searchQuery.isNotEmpty) ...[
                                  // Khi đang tìm kiếm: Hiện danh sách kết quả khớp
                                  _buildSearchResultsList(refLessons),
                                ] else ...[
                                  // Level 1: Hiện 6 thẻ lớn đại diện cho 6 phần (Dạng Image 1)
                                  _buildSixPartLargeCards(refLessons),
                                ],
                              ] else ...[
                                // Tab Nâng Cao Theo Band
                                if (_allAdvLessons.isEmpty)
                                  _buildCatalogEmpty(advanced: true)
                                else if (advLessons.isEmpty)
                                  _buildEmptySearchResult()
                                else ...[
                                  _buildAdvancedProgress(),
                                  const SizedBox(height: AppSpace.s12),
                                  ListView.separated(
                                    shrinkWrap: true,
                                    physics:
                                        const NeverScrollableScrollPhysics(),
                                    itemCount: advLessons.length,
                                    separatorBuilder: (_, __) =>
                                        const SizedBox(height: AppSpace.s12),
                                    itemBuilder: (context, index) {
                                      final item = advLessons[index];
                                      return _buildLessonCard(item, advanced: true);
                                    },
                                  ),
                                ],
                              ],
                            ] else ...[
                              // Level 2: Đang xem chi tiết một Phần lớn -> Toàn bộ không gian dành cho chuyên đề & mục nhỏ
                              if (!widget.showAppBar) ...[
                                TextButton.icon(
                                  onPressed: () =>
                                      setState(() => _selectedPart = null),
                                  icon: const Icon(AppIcons.back,
                                      size: AppDimensions.navigationIcon),
                                  label: Text(
                                      'Phần ${activePart!['badge']}: ${activePart['title']}'),
                                ),
                                const SizedBox(height: AppSpace.s8),
                              ],
                              _buildSelectedPartDetailView(
                                  refLessons, activePart!),
                            ],
                            const SizedBox(height: AppSpace.s32),
                          ],
                        ),
                      ),
                    ),
        )),
      ),
    );
  }

  /// Every group has the same compact hierarchy. Content can grow rather
  /// than clip at accessibility text sizes.
  double _groupCardHeight(List<GrammarLessonModel> lessons, double width) {
    // At normal text size use the tallest natural card as the shared minimum.
    // Larger accessibility text can grow independently to avoid wasted space.
    final scaler = MediaQuery.textScalerOf(context);
    if (scaler.scale(16) / 16 > 1.2) return 112;
    final type = Theme.of(context).textTheme;
    double textHeight(String value, TextStyle? style, double maxWidth) {
      final painter = TextPainter(
        text: TextSpan(text: value, style: style),
        textDirection: Directionality.of(context),
        textScaler: scaler,
      )..layout(maxWidth: math.max(1.0, maxWidth));
      final height = painter.height;
      painter.dispose();
      return height;
    }
    var tallest = 112.0;
    for (final part in _partHeaders) {
      final group = lessons
          .where((lesson) => lesson.partNumber == part['partNumber'])
          .toList();
      final total = group.fold<int>(0, (sum, lesson) => sum + lesson.questionCount);
      final rowWidth = width - 24 - 38 - 12 - 24;
      final row = math.max(
        38.0,
        textHeight(part['title'] as String, type.titleMedium, rowWidth) +
            4 +
            textHeight(
                group.isEmpty ? 'Chưa có bài học' : '${group.length} chủ đề • $total câu hỏi',
                type.bodySmall,
                rowWidth),
      );
      final known = _completedIds;
      final footer = group.isEmpty
          ? 0.0
          : 8.0 +
              textHeight(
                known == null
                    ? 'Chưa xác minh tiến độ'
                    : '${group.where((lesson) => known.contains(lesson.id)).length}/${group.length} bài hoàn thành',
                type.bodySmall,
                width - 24,
              ) +
              (known == null ? 0 : 10);
      tallest = math.max(tallest, row + footer + 24 + 2);
    }
    return tallest;
  }

  Widget _buildSixPartLargeCards(List<GrammarLessonModel> lessons) {
    return LayoutBuilder(builder: (context, constraints) {
      final minHeight = _groupCardHeight(lessons, constraints.maxWidth);
      return Column(
      children: _partHeaders.map((part) {
        final pNum = part['partNumber'] as int;
        final partLessons = lessons.where((l) => l.partNumber == pNum).toList();
        final totalQuestions =
            partLessons.fold<int>(0, (sum, l) => sum + l.questionCount);
        final known = _completedIds;
        final completed = known == null
            ? null
            : partLessons.where((l) => known.contains(l.id)).length;
        final colors = AppColors.of(context);
        final type = Theme.of(context).textTheme;
        final title = part['title'] as String;
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.s12),
          child: DecoratedBox(
            decoration: LearnHub.surface(context),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.card),
              child: InkWell(
                key: ValueKey('grammar-part-$pNum'),
                borderRadius: BorderRadius.circular(AppRadius.card),
                onTap: partLessons.isEmpty || !_lease.isCurrent
                    ? null
                    : () => setState(() => _selectedPart = pNum),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: minHeight),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.s12),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: part['badgeBg'] as Color,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.small),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  part['badge'] as String,
                                  style: type.titleSmall?.copyWith(
                                    color: part['badgeColor'] as Color,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpace.s12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(title, style: type.titleMedium),
                                  const SizedBox(height: AppSpace.s4),
                                  Text(
                                    partLessons.isEmpty
                                        ? 'Chưa có bài học'
                                        : '${partLessons.length} chủ đề • $totalQuestions câu hỏi',
                                    style: type.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            if (partLessons.isNotEmpty)
                              Icon(Icons.chevron_right_rounded,
                                  color: colors.onSurface),
                          ],
                        ),
                        if (partLessons.isNotEmpty) ...[
                          const SizedBox(height: AppSpace.s8),
                          if (completed == null)
                            Text('Chưa xác minh tiến độ', style: type.bodySmall)
                          else ...[
                            Text(
                              '$completed/${partLessons.length} bài hoàn thành',
                              style: type.bodySmall,
                            ),
                            const SizedBox(height: AppSpace.s4),
                            Semantics(
                              label: 'Tiến độ $title',
                              value: '$completed/${partLessons.length} bài',
                              child: LinearProgressIndicator(
                                key: ValueKey('grammar-part-progress-$pNum'),
                                value: completed / partLessons.length,
                                minHeight: 6,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.small),
                                backgroundColor: Theme.of(context).brightness == Brightness.dark
                                    ? colors.surfaceContainerHighest
                                    : colors.outlineVariant,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                    Theme.of(context).brightness == Brightness.dark
                                        ? colors.primary : AppTheme.success),
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
      );
    });
  }

  Widget _buildSelectedPartDetailView(
      List<GrammarLessonModel> lessons, Map<String, dynamic> part) {
    final pNum = part['partNumber'] as int;
    final partLessons = lessons.where((l) => l.partNumber == pNum).toList();
    if (partLessons.isEmpty) {
      return LearningStatePanel(
        kind: LearningStateKind.empty,
        title: 'Phần này chưa có bài học',
        message: 'Quay lại để chọn phần khác hoặc tải lại danh sách.',
        onRetry: _reloadCatalog,
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: partLessons.length,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpace.s12),
      itemBuilder: (context, index) =>
          _buildLessonCard(partLessons[index], code: '$pNum.${index + 1}'),
    );
  }

  Widget _buildSearchResultsList(List<GrammarLessonModel> lessons) {
    if (lessons.isEmpty) return _buildEmptySearchResult();

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: lessons.length,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpace.s12),
      itemBuilder: (context, index) {
        final item = lessons[index];
        final partNum = item.partNumber ?? 1;
        final partLessons =
            _allRefLessons.where((l) => l.partNumber == partNum).toList();
        final posInPart = partLessons.indexWhere((l) => l.id == item.id);
        return _buildLessonCard(
          item,
          code: '$partNum.${posInPart >= 0 ? posInPart + 1 : 1}',
        );
      },
    );
  }

  /// One direct lesson action, with the same layout in group, search and
  /// advanced results. No competing expansion or duplicate start controls.
  Widget _buildLessonCard(GrammarLessonModel item,
      {String? code, bool advanced = false}) {
    final type = Theme.of(context).textTheme;
    final colors = AppColors.of(context);
    final isCompleted = _completedIds?.contains(item.id) == true;
    final subtopicsCount = item.subtopics.isNotEmpty
        ? item.subtopics.length
        : (item.questions.isNotEmpty || item.theorySections.isNotEmpty)
            ? 1
            : 0;
    return DecoratedBox(
      decoration: LearnHub.surface(context),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: InkWell(
          key: ValueKey('grammar-lesson-${item.id}'),
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: item.id.trim().isEmpty || !_lease.isCurrent
              ? null
              : () => _openLesson(item),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 88),
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.s12),
              child: Row(
                children: [
                  Container(
                    constraints:
                        const BoxConstraints(minWidth: 38, minHeight: 38),
                    padding: const EdgeInsets.all(AppSpace.s4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: advanced
                          ? AppTheme.tintPurpleBg
                          : colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(AppRadius.small),
                    ),
                    child: advanced
                        ? const Icon(Icons.auto_awesome_rounded,
                            color: AppTheme.tintPurpleText)
                        : Text(code ?? '', style: type.titleSmall),
                  ),
                  const SizedBox(width: AppSpace.s12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.title, style: type.titleSmall),
                        const SizedBox(height: AppSpace.s4),
                        Wrap(
                          spacing: AppSpace.s8,
                          runSpacing: AppSpace.s4,
                          children: [
                            Text('$subtopicsCount mục nhỏ • ${item.questionCount} câu hỏi',
                                style: type.bodySmall),
                            if (advanced && item.bandText.trim().isNotEmpty)
                              Text(item.bandText,
                                  style: type.labelMedium?.copyWith(
                                      color: colors.onSurfaceVariant)),
                            if (isCompleted)
                              Text('Đã xong',
                                  style: type.labelMedium?.copyWith(
                                      color: Theme.of(context).brightness == Brightness.dark
                                          ? colors.primary : AppTheme.success)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpace.s4),
                  if (item.id.trim().isNotEmpty)
                    Icon(Icons.chevron_right_rounded, color: colors.onSurface),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAdvancedProgress() {
    final known = _completedIds;
    final total = _allAdvLessons.length;
    final colors = AppColors.of(context);
    final type = Theme.of(context).textTheme;
    if (known == null) {
      return Text('Chưa xác minh tiến độ', style: type.bodySmall);
    }
    final completed =
        _allAdvLessons.where((lesson) => known.contains(lesson.id)).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('$completed/$total bài hoàn thành', style: type.bodySmall),
        const SizedBox(height: AppSpace.s4),
        Semantics(
          label: 'Tiến độ ngữ pháp nâng cao',
          value: '$completed/$total bài',
          child: LinearProgressIndicator(
            key: const ValueKey('grammar-advanced-progress'),
            value: total == 0 ? 0 : completed / total,
            minHeight: 6,
            borderRadius: BorderRadius.circular(AppRadius.small),
            backgroundColor: Theme.of(context).brightness == Brightness.dark
                ? colors.surfaceContainerHighest : colors.outlineVariant,
            valueColor: AlwaysStoppedAnimation<Color>(
                Theme.of(context).brightness == Brightness.dark
                    ? colors.primary : AppTheme.success),
          ),
        ),
      ],
    );
  }

  // 2-Tab Bar: Toàn Tập (25 Chủ Đề) | Nâng Cao Theo Band
  Widget _buildTabBar() {
    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
              color: AppColors.of(context).outlineVariant, width: 1.0),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildTabItem(
              title: 'Toàn Tập (${_allRefLessons.length} Chủ Đề)',
              index: 0,
            ),
          ),
          Expanded(
            child: _buildTabItem(
              title: 'Nâng Cao (Band 7+)',
              index: 1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabItem({required String title, required int index}) {
    final isSelected = _selectedTabIndex == index;
    return InkWell(
      onTap: () => setState(() {
        _selectedTabIndex = index;
        _selectedPart = null; // Reset về Level 1 khi đổi tab
      }),
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected
                        ? AppColors.of(context).primary
                        : AppColors.of(context).onSurfaceVariant,
                  ),
            ),
          ),
          Container(
            height: 3,
            decoration: BoxDecoration(
              color: isSelected
                  ? AppColors.of(context).primary
                  : Colors.transparent,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(3),
                topRight: Radius.circular(3),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCatalogEmpty({required bool advanced}) {
    return LearningStatePanel(
      kind: LearningStateKind.empty,
      title: advanced
          ? 'Chưa có bài ngữ pháp nâng cao'
          : 'Chưa có bài ngữ pháp toàn tập',
      message: 'Tải lại để cập nhật danh sách học liệu.',
      onRetry: _reloadCatalog,
    );
  }

  Widget _buildEmptySearchResult() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const LearningStatePanel(
          kind: LearningStateKind.empty,
          title: 'Không tìm thấy chủ đề nào',
          message: 'Thử từ khóa khác hoặc xóa tìm kiếm.',
        ),
        const SizedBox(height: AppSpace.s8),
        TextButton(
          onPressed: _clearQuery,
          child: const Text('Xóa tìm kiếm'),
        ),
      ],
    );
  }
}
