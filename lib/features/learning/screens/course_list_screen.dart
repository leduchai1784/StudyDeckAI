import '../../../core/widgets/custom_loading.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/responsive/responsive_builder.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../services/cloud_learning_catalog.dart';
import '../../../services/roadmap_progress_service.dart';
import '../../grammar/data/grammar_lessons_repository.dart';
import '../../grammar/models/grammar_lesson_model.dart';
import '../../../shared/widgets/learning_ui.dart';

class CourseListScreen extends StatefulWidget {
  const CourseListScreen(
      {super.key, this.showAppBar = true, this.active = true});

  final bool showAppBar;
  final bool active;

  @override
  State<CourseListScreen> createState() => _CourseListScreenState();
}

class _CourseListScreenState extends State<CourseListScreen> {
  final RoadmapProgressService _roadmapService = RoadmapProgressService();
  final TextEditingController _searchController = TextEditingController();

  Set<String> _completedIds = {};
  List<GrammarLessonModel> _allRefLessons = [];
  List<GrammarLessonModel> _allAdvLessons = [];
  bool _isLoading = true;
  bool _loadError = false;
  String _searchQuery = '';
  int _selectedTabIndex = 0; // 0: Toàn Tập (6 Phần Lớn), 1: Nâng Cao Theo Band
  int?
      _selectedPart; // null: Màn chính 6 thẻ lớn (Level 1), 1..6: Chi tiết phần đã chọn (Level 2)
  final Set<String> _expandedLessonIds =
      {}; // ID các bài học mở rộng xem mục nhỏ

  List<Map<String, dynamic>> get _partHeaders => [
        {
          'partNumber': 1,
          'badge': '01',
          'title': 'Từ Loại & Cấu Tạo Từ',
          'subtitle':
              'Danh từ, đại từ, từ hạn định và quy tắc cấu tạo từ loại trong IELTS',
          'badgeBg': AppTheme.tintIndigoBg,
          'badgeColor': AppTheme.tintIndigoText,
          'badgeBorder': AppTheme.tintIndigoBg,
        },
        {
          'partNumber': 2,
          'badge': '02',
          'title': 'Động Từ & Thì',
          'subtitle':
              'Hệ thống 12 thì, câu bị động, động từ khiếm khuyết, hoà hợp chủ vị',
          'badgeBg': AppTheme.successContainer,
          'badgeColor': AppTheme.success,
          'badgeBorder': AppTheme.successContainer,
        },
        {
          'partNumber': 3,
          'badge': '03',
          'title': 'Mệnh Đề & Cấu Trúc Câu',
          'subtitle':
              'Mệnh đề quan hệ, câu điều kiện, phân từ, câu tường thuật học thuật',
          'badgeBg': AppTheme.tintPurpleBg,
          'badgeColor': AppTheme.tintPurpleText,
          'badgeBorder': AppTheme.tintPurpleBg,
        },
        {
          'partNumber': 4,
          'badge': '04',
          'title': 'Cấu Trúc Câu & Nhấn Mạnh',
          'subtitle':
              'So sánh hơn/nhất, câu hỏi, câu chẻ, cấu trúc song song, biến đổi câu',
          'badgeBg': AppTheme.tintAmberBg,
          'badgeColor': AppTheme.tintAmberText,
          'badgeBorder': AppTheme.tintAmberBg,
        },
        {
          'partNumber': 5,
          'badge': '05',
          'title': 'Liên Kết & Trình Bày',
          'subtitle':
              'Từ nối, discourse markers và quy tắc dấu câu trong IELTS Writing',
          'badgeBg': AppTheme.successContainer,
          'badgeColor': AppTheme.success,
          'badgeBorder': AppTheme.successContainer,
        },
        {
          'partNumber': 6,
          'badge': '06',
          'title': 'Ôn Tập Cho IELTS',
          'subtitle':
              'Cấu trúc ăn điểm Band 7.5+ và tổng hợp các lỗi ngữ pháp hay mất điểm',
          'badgeBg': AppColors.of(context).errorContainer,
          'badgeColor': AppColors.of(context).error,
          'badgeBorder': AppColors.of(context).errorContainer,
        },
      ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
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

  Future<void> _loadData() async {
    if (!mounted) return;
    if (mounted) {
      setState(() {
        _isLoading = true;
        _loadError = false;
      });
    }
    try {
      final completed = CloudLearningCatalog.enabled
          ? <String>{}
          : await _roadmapService.getAllCompletedLessonIds();
      final ref = await GrammarLessonsRepository.instance
          .getReferenceLessons()
          .timeout(const Duration(seconds: 20));
      final adv = await GrammarLessonsRepository.instance.getAdvancedLessons();

      if (mounted) {
        setState(() {
          _completedIds = completed;
          _allRefLessons = ref;
          _allAdvLessons = adv;
          _isLoading = false;
          // Mặc định mở rộng để thấy các phần nhỏ bên trong
          _expandedLessonIds.addAll(ref.map((l) => l.id));
          _expandedLessonIds.addAll(adv.map((l) => l.id));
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

  Future<void> _reloadCatalog() async {
    GrammarLessonsRepository.instance.clearCache();
    await _loadData();
  }

  void _clearQuery() {
    _searchController.clear();
    setState(() => _searchQuery = '');
  }

  @override
  Widget build(BuildContext context) {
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
                                      'Tìm kiếm chủ đề ngữ pháp (Word forms, Tenses...)...',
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
                                else
                                  ListView.separated(
                                    shrinkWrap: true,
                                    physics:
                                        const NeverScrollableScrollPhysics(),
                                    itemCount: advLessons.length,
                                    separatorBuilder: (_, __) =>
                                        const SizedBox(height: AppSpace.s12),
                                    itemBuilder: (context, index) {
                                      final item = advLessons[index];
                                      final isCompleted =
                                          _completedIds.contains(item.id);
                                      return _buildAdvancedLessonCard(
                                          item, isCompleted);
                                    },
                                  ),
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

  // ================= LEVEL 1: 6 THẺ LỚN TRÊN MÀN HÌNH CHÍNH (DẠNG HÌNH 1) =================
  Widget _buildSixPartLargeCards(List<GrammarLessonModel> lessons) {
    return Column(
      children: _partHeaders.map((part) {
        final pNum = part['partNumber'] as int;
        final partLessons = lessons.where((l) => l.partNumber == pNum).toList();
        final partTotalQ =
            partLessons.fold<int>(0, (sum, l) => sum + l.questionCount);
        final completedCount =
            partLessons.where((l) => _completedIds.contains(l.id)).length;
        final isPartCompleted =
            partLessons.isNotEmpty && completedCount == partLessons.length;

        final badge = part['badge'] as String;
        final title = part['title'] as String;
        final subtitle = part['subtitle'] as String;
        final badgeBg = part['badgeBg'] as Color;
        final badgeColor = part['badgeColor'] as Color;
        final badgeBorder = part['badgeBorder'] as Color;

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: AppColors.of(context).surface,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(
              color: isPartCompleted
                  ? AppTheme.success
                  : AppColors.of(context).outlineVariant,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.card),
            child: InkWell(
              onTap: partLessons.isEmpty
                  ? null
                  : () => setState(() => _selectedPart = pNum),
              borderRadius: BorderRadius.circular(AppRadius.card),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Badge ô vuông bo góc tinh tế (Chuẩn Image 1)
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius:
                                BorderRadius.circular(AppRadius.small),
                            border: Border.all(color: badgeBorder),
                          ),
                          child: Center(
                            child: Text(
                              badge,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall!
                                  .copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: badgeColor,
                                  ),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpace.s12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium!
                                        .copyWith(
                                          fontWeight: FontWeight.bold,
                                          color:
                                              AppColors.of(context).onSurface,
                                          height: 1.25,
                                        ),
                                  ),
                                  const SizedBox(height: AppSpace.s4),
                                  Text(
                                    partLessons.isEmpty
                                        ? 'Chưa có bài học'
                                        : '${partLessons.length} chủ đề • $partTotalQ câu hỏi',
                                    textAlign: TextAlign.start,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium!
                                        .copyWith(
                                          color: AppColors.of(context)
                                              .onSurfaceVariant,
                                          fontWeight: FontWeight.w500,
                                        ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpace.s4),
                              Text(
                                subtitle,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall!
                                    .copyWith(
                                      color: AppColors.of(context)
                                          .onSurfaceVariant,
                                      height: 1.35,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpace.s4),
                        if (partLessons.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Icon(Icons.arrow_forward_ios_rounded,
                                size: AppDimensions.iconExtraSmall,
                                color: AppColors.of(context).onSurfaceVariant),
                          ),
                      ],
                    ),
                    if (completedCount > 0) ...[
                      const SizedBox(height: AppSpace.s8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: completedCount / partLessons.length,
                          minHeight: 3,
                          backgroundColor: AppColors.of(context).outlineVariant,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                              AppTheme.success),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  // ================= LEVEL 2: CHI TIẾT PHẦN ĐƯỢC CHỌN (HIỆN TIẾP CÁC CHUYÊN ĐỀ & MỤC NHỎ) =================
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
      itemBuilder: (context, index) {
        final item = partLessons[index];
        final isCompleted = _completedIds.contains(item.id);
        final lessonCode = '$pNum.${index + 1}';
        return _buildReferenceLessonCard(lessonCode, item, isCompleted);
      },
    );
  }

  // Danh sách kết quả tìm kiếm (khi gõ từ khóa)
  Widget _buildSearchResultsList(List<GrammarLessonModel> lessons) {
    if (lessons.isEmpty) return _buildEmptySearchResult();

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: lessons.length,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpace.s12),
      itemBuilder: (context, index) {
        final item = lessons[index];
        final isCompleted = _completedIds.contains(item.id);
        final partNum = item.partNumber ?? 1;
        final partLessons =
            _allRefLessons.where((l) => l.partNumber == partNum).toList();
        final posInPart = partLessons.indexWhere((l) => l.id == item.id);
        final lessonCode = '$partNum.${posInPart >= 0 ? posInPart + 1 : 1}';
        return _buildReferenceLessonCard(lessonCode, item, isCompleted);
      },
    );
  }

  // Reference Lesson Card (Hiển thị đầy đủ danh sách các phần mục nhỏ)
  Widget _buildReferenceLessonCard(
      String code, GrammarLessonModel item, bool isCompleted) {
    final subtopicsCount =
        item.subtopics.isNotEmpty ? item.subtopics.length : 1;
    final isExpanded = _expandedLessonIds.contains(item.id);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: isCompleted
              ? AppTheme.success
              : AppColors.of(context).outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Thẻ tiêu đề Chuyên đề
          InkWell(
            onTap: () {
              setState(() {
                if (isExpanded) {
                  _expandedLessonIds.remove(item.id);
                } else {
                  _expandedLessonIds.add(item.id);
                }
              });
            },
            borderRadius: BorderRadius.circular(AppRadius.card),
            child: Padding(
              padding: const EdgeInsets.all(13),
              child: Row(
                children: [
                  // Code Box (ví dụ: 1.1, 1.2, 2.1)
                  Container(
                    constraints:
                        const BoxConstraints(minWidth: 38, minHeight: 38),
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: isCompleted
                          ? AppTheme.successContainer
                          : AppColors.backgroundOf(context),
                      borderRadius: BorderRadius.circular(AppRadius.input),
                    ),
                    child: Center(
                      child: Text(
                        code,
                        style: Theme.of(context).textTheme.titleSmall!.copyWith(
                              fontWeight: FontWeight.bold,
                              color: isCompleted
                                  ? AppTheme.success
                                  : AppColors.of(context).onSurfaceVariant,
                            ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpace.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          style:
                              Theme.of(context).textTheme.titleSmall!.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.of(context).onSurface,
                                  ),
                        ),
                        const SizedBox(height: 3),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 5, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: AppColors.backgroundOf(context),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                '$subtopicsCount mục nhỏ',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium!
                                    .copyWith(
                                        color: AppColors.of(context)
                                            .onSurfaceVariant,
                                        fontWeight: FontWeight.bold),
                              ),
                            ),
                            Text(
                              '${item.questionCount} câu hỏi',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall!
                                  .copyWith(
                                    color:
                                        AppColors.of(context).onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (isCompleted)
                    Container(
                      margin: const EdgeInsets.only(right: 4),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: AppTheme.successContainer,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Wrap(
                        runSpacing: AppSpace.s8,
                        children: [
                          const Icon(Icons.check,
                              size: AppDimensions.iconExtraSmall,
                              color: AppTheme.success),
                          const SizedBox(width: 3),
                          Text(
                            'Đã xong',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.success,
                                ),
                          ),
                        ],
                      ),
                    ),
                  Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: AppDimensions.iconSmall,
                    color: AppColors.of(context).onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),

          // Danh sách các phần nhỏ (Subtopics)
          if (isExpanded && item.subtopics.isNotEmpty) ...[
            Divider(
                height: 1,
                thickness: 1,
                color: AppColors.backgroundOf(context)),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...item.subtopics.asMap().entries.map((entry) {
                    final subIdx = entry.key;
                    final sub = entry.value;
                    final bool isReview = sub.isMixedReview;

                    return InkWell(
                      onTap: () async {
                        // Level 3: Ấn tiếp mới tới nội dung chi tiết bài học
                        await context.push('/grammar/lesson', extra: {
                          'lessonId': item.id,
                          'initialSubtopicIndex': subIdx,
                        });
                        _loadData();
                      },
                      borderRadius: BorderRadius.circular(AppRadius.input),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: isReview
                              ? AppTheme.tintAmberBg
                              : AppColors.backgroundOf(context),
                          borderRadius: BorderRadius.circular(AppRadius.input),
                          border: Border.all(
                            color: isReview
                                ? AppTheme.tintAmberBg
                                : AppColors.of(context).outlineVariant,
                          ),
                        ),
                        child: _buildSubtopicSummary(
                            sub.title, subIdx + 1, sub.questions.length,
                            isReview: isReview),
                      ),
                    );
                  }),
                  const SizedBox(height: AppSpace.s4),
                  // Nút mở toàn bộ bài học
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await context.push('/grammar/lesson', extra: {
                          'lessonId': item.id,
                          'initialSubtopicIndex': 0,
                        });
                        _loadData();
                      },
                      icon: const Icon(Icons.play_circle_outline_rounded,
                          size: AppDimensions.iconExtraSmall),
                      label: Text(
                          'Bắt đầu học chuyên đề này (${item.questionCount} câu)'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        side: BorderSide(
                            color: AppColors.of(context)
                                .primary
                                .withValues(alpha: 0.3)),
                        foregroundColor: AppColors.of(context).primary,
                        shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.button)),
                        textStyle: Theme.of(context)
                            .textTheme
                            .labelMedium!
                            .copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // Advanced Lesson Card (Hiển thị đầy đủ danh sách các phần mục nhỏ)
  Widget _buildAdvancedLessonCard(GrammarLessonModel item, bool isCompleted) {
    final subtopicsCount =
        item.subtopics.isNotEmpty ? item.subtopics.length : 1;
    final isExpanded = _expandedLessonIds.contains(item.id);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: isCompleted
              ? AppTheme.success
              : AppColors.of(context).outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () {
              setState(() {
                if (isExpanded) {
                  _expandedLessonIds.remove(item.id);
                } else {
                  _expandedLessonIds.add(item.id);
                }
              });
            },
            borderRadius: BorderRadius.circular(AppRadius.card),
            child: Padding(
              padding: const EdgeInsets.all(13),
              child: Row(
                children: [
                  Container(
                    constraints:
                        const BoxConstraints(minWidth: 38, minHeight: 38),
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AppTheme.tintPurpleBg,
                      borderRadius: BorderRadius.circular(AppRadius.input),
                    ),
                    child: const Center(
                      child: Icon(Icons.auto_awesome_rounded,
                          color: AppTheme.tintPurpleText,
                          size: AppDimensions.iconSmall),
                    ),
                  ),
                  const SizedBox(width: AppSpace.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall!
                                  .copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.of(context).onSurface,
                                  ),
                            ),
                            const SizedBox(height: AppSpace.s4),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppTheme.tintPurpleBg,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                item.bandText,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium!
                                    .copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.tintPurpleText,
                                    ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '$subtopicsCount nhóm thực hành • ${item.questionCount} câu trắc nghiệm',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall!
                              .copyWith(
                                  color:
                                      AppColors.of(context).onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: AppDimensions.iconSmall,
                    color: AppColors.of(context).onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),

          // Danh sách các mục nhỏ trong bài học nâng cao
          if (isExpanded && item.subtopics.isNotEmpty) ...[
            Divider(
                height: 1,
                thickness: 1,
                color: AppColors.backgroundOf(context)),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...item.subtopics.asMap().entries.map((entry) {
                    final subIdx = entry.key;
                    final sub = entry.value;

                    return InkWell(
                      onTap: () async {
                        await context.push('/grammar/lesson', extra: {
                          'lessonId': item.id,
                          'initialSubtopicIndex': subIdx,
                        });
                        _loadData();
                      },
                      borderRadius: BorderRadius.circular(AppRadius.input),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppColors.backgroundOf(context),
                          borderRadius: BorderRadius.circular(AppRadius.input),
                          border: Border.all(
                              color: AppColors.of(context).outlineVariant),
                        ),
                        child: _buildSubtopicSummary(
                            sub.title, subIdx + 1, sub.questions.length,
                            advanced: true),
                      ),
                    );
                  }),
                  const SizedBox(height: AppSpace.s4),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await context.push('/grammar/lesson', extra: {
                          'lessonId': item.id,
                          'initialSubtopicIndex': 0,
                        });
                        _loadData();
                      },
                      icon: const Icon(Icons.play_circle_outline_rounded,
                          size: AppDimensions.iconExtraSmall),
                      label: Text(
                          'Bắt đầu học chuyên đề này (${item.questionCount} câu)'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        side: BorderSide(
                            color: AppColors.of(context)
                                .primary
                                .withValues(alpha: 0.3)),
                        foregroundColor: AppColors.of(context).primary,
                        shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.button)),
                        textStyle: Theme.of(context)
                            .textTheme
                            .labelMedium!
                            .copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSubtopicSummary(String title, int index, int questions,
      {bool isReview = false, bool advanced = false}) {
    final foreground = isReview
        ? AppTheme.tintAmberText
        : advanced
            ? AppTheme.tintPurpleText
            : AppColors.of(context).primary;
    final background = isReview
        ? AppTheme.tintAmberBg
        : advanced
            ? AppTheme.tintPurpleBg
            : AppColors.of(context).primaryContainer;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: AppSpace.s4),
              Wrap(spacing: AppSpace.s8, runSpacing: AppSpace.s4, children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                      color: background,
                      borderRadius: BorderRadius.circular(AppRadius.small)),
                  child: Text(isReview ? 'Ôn tập' : 'Mục $index',
                      style: Theme.of(context)
                          .textTheme
                          .labelMedium!
                          .copyWith(color: foreground)),
                ),
                Text('$questions câu',
                    style: Theme.of(context).textTheme.bodySmall),
              ]),
            ],
          ),
        ),
        const SizedBox(width: AppSpace.s8),
        Icon(Icons.chevron_right_rounded,
            color: AppColors.of(context).onSurfaceVariant),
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
