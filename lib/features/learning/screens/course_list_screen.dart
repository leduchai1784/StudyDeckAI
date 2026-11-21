import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../services/roadmap_progress_service.dart';
import '../../grammar/data/grammar_lessons_repository.dart';
import '../../grammar/models/grammar_lesson_model.dart';

class CourseListScreen extends StatefulWidget {
  const CourseListScreen({super.key});

  @override
  State<CourseListScreen> createState() => _CourseListScreenState();
}

class _CourseListScreenState extends State<CourseListScreen> {
  final RoadmapProgressService _roadmapService = RoadmapProgressService();

  Set<String> _completedIds = {};
  List<GrammarLessonModel> _allRefLessons = [];
  List<GrammarLessonModel> _allAdvLessons = [];
  bool _isLoading = true;
  String _searchQuery = '';
  int _selectedTabIndex = 0; // 0: Toàn Tập (6 Phần Lớn), 1: Nâng Cao Theo Band
  int? _selectedPart; // null: Màn chính 6 thẻ lớn (Level 1), 1..6: Chi tiết phần đã chọn (Level 2)
  final Set<String> _expandedLessonIds = {}; // ID các bài học mở rộng xem mục nhỏ

  static const List<Map<String, dynamic>> _partHeaders = [
    {
      'partNumber': 1,
      'badge': '01',
      'title': 'Từ Loại & Cấu Tạo Từ',
      'subtitle': 'Danh từ, đại từ, từ hạn định và quy tắc cấu tạo từ loại trong IELTS',
      'badgeBg': Color(0xFFEFF6FF),
      'badgeColor': Color(0xFF1D4ED8),
      'badgeBorder': Color(0xFFBFDBFE),
    },
    {
      'partNumber': 2,
      'badge': '02',
      'title': 'Động Từ & Thì',
      'subtitle': 'Hệ thống 12 thì, câu bị động, động từ khiếm khuyết, hoà hợp chủ vị',
      'badgeBg': Color(0xFFF0FDF4),
      'badgeColor': Color(0xFF15803D),
      'badgeBorder': Color(0xFFBBF7D0),
    },
    {
      'partNumber': 3,
      'badge': '03',
      'title': 'Mệnh Đề & Cấu Trúc Câu',
      'subtitle': 'Mệnh đề quan hệ, câu điều kiện, phân từ, câu tường thuật học thuật',
      'badgeBg': Color(0xFFFAF5FF),
      'badgeColor': Color(0xFF7E22CE),
      'badgeBorder': Color(0xFFE9D5FF),
    },
    {
      'partNumber': 4,
      'badge': '04',
      'title': 'Cấu Trúc Câu & Nhấn Mạnh',
      'subtitle': 'So sánh hơn/nhất, câu hỏi, câu chẻ, cấu trúc song song, biến đổi câu',
      'badgeBg': Color(0xFFFFFBEB),
      'badgeColor': Color(0xFFB45309),
      'badgeBorder': Color(0xFFFDE68A),
    },
    {
      'partNumber': 5,
      'badge': '05',
      'title': 'Liên Kết & Trình Bày',
      'subtitle': 'Từ nối, discourse markers và quy tắc dấu câu trong IELTS Writing',
      'badgeBg': Color(0xFFECFDF5),
      'badgeColor': Color(0xFF047857),
      'badgeBorder': Color(0xFFA7F3D0),
    },
    {
      'partNumber': 6,
      'badge': '06',
      'title': 'Ôn Tập Cho IELTS',
      'subtitle': 'Cấu trúc ăn điểm Band 7.5+ và tổng hợp các lỗi ngữ pháp hay mất điểm',
      'badgeBg': Color(0xFFFFF1F2),
      'badgeColor': Color(0xFFBE123C),
      'badgeBorder': Color(0xFFFECDD3),
    },
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final completed = await _roadmapService.getAllCompletedLessonIds();
      final ref = await GrammarLessonsRepository.instance.getReferenceLessons();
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
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchQuery.toLowerCase();
    final refLessons = _allRefLessons
        .where((l) =>
            q.isEmpty ||
            l.title.toLowerCase().contains(q) ||
            l.titleVi.toLowerCase().contains(q) ||
            l.titleEn.toLowerCase().contains(q) ||
            l.subtopics.any((s) => s.title.toLowerCase().contains(q)))
        .toList();

    final advLessons = _allAdvLessons
        .where((l) =>
            q.isEmpty ||
            l.title.toLowerCase().contains(q) ||
            l.titleVi.toLowerCase().contains(q) ||
            l.titleEn.toLowerCase().contains(q) ||
            l.subtopics.any((s) => s.title.toLowerCase().contains(q)))
        .toList();

    final activePart = _selectedPart != null
        ? _partHeaders.firstWhere(
            (p) => p['partNumber'] == _selectedPart,
            orElse: () => _partHeaders.first,
          )
        : null;

    return PopScope(
      canPop: _selectedPart == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selectedPart != null) {
          setState(() => _selectedPart = null);
        }
      },
      child: Scaffold(
        backgroundColor: AppTheme.brandBackground,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0.5,
          leading: _selectedPart != null
              ? IconButton(
                  icon: const Icon(Icons.arrow_back_rounded, color: AppTheme.brandTextPrimary),
                  tooltip: 'Quay lại 6 Phần lớn',
                  onPressed: () => setState(() => _selectedPart = null),
                )
              : null,
          title: Text(
            activePart != null
                ? 'Phần ${activePart['badge']}: ${activePart['title']}'
                : 'Kho Khóa Học & Lộ Trình',
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: AppTheme.brandTextPrimary,
              fontSize: 16.5,
            ),
          ),
        ),
        body: SafeArea(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator(color: AppTheme.brandPrimary))
              : RefreshIndicator(
                  onRefresh: _loadData,
                  color: AppTheme.brandPrimary,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 14.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_selectedPart == null) ...[
                          // Header Stats Banner (Chỉ hiện ở Màn chính Level 1)
                          _buildHeaderStatsBanner(),
                          const SizedBox(height: 14),

                          // Ô tìm kiếm ngữ pháp (Chỉ hiện ở Màn chính Level 1)
                          TextField(
                            onChanged: (val) => setState(() => _searchQuery = val.trim()),
                            decoration: InputDecoration(
                              hintText: 'Tìm kiếm chủ đề ngữ pháp (Word forms, Tenses...)...',
                              hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                              prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF94A3B8), size: 20),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              filled: true,
                              fillColor: Colors.white,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(color: AppTheme.brandPrimary),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),

                          // 2-Tab Selector: Toàn Tập vs Nâng Cao Theo Band (Chỉ hiện ở Màn chính Level 1)
                          _buildTabBar(),
                          const SizedBox(height: 14),

                          // Nội dung theo Tab ở Level 1
                          if (_selectedTabIndex == 0) ...[
                            if (_searchQuery.isNotEmpty) ...[
                              // Khi đang tìm kiếm: Hiện danh sách kết quả khớp
                              _buildSearchResultsList(refLessons),
                            ] else ...[
                              // Level 1: Hiện 6 thẻ lớn đại diện cho 6 phần (Dạng Image 1)
                              _buildSixPartLargeCards(refLessons),
                            ],
                          ] else ...[
                            // Tab Nâng Cao Theo Band
                            _buildSectionHeader(
                              badgeText: 'NÂNG CAO',
                              badgeBg: const Color(0xFFFCE7F3),
                              badgeColor: const Color(0xFF9D174D),
                              title: 'Advanced Grammar',
                              subtitle: '6 chuyên đề đỉnh cao giúp bứt phá điểm IELTS Writing & Speaking Band 7.5+.',
                            ),
                            const SizedBox(height: 12),

                            if (advLessons.isEmpty)
                              _buildEmptySearchResult()
                            else
                              ListView.separated(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: advLessons.length,
                                separatorBuilder: (_, __) => const SizedBox(height: 12),
                                itemBuilder: (context, index) {
                                  final item = advLessons[index];
                                  final isCompleted = _completedIds.contains(item.id);
                                  return _buildAdvancedLessonCard(item, isCompleted);
                                },
                              ),
                          ],
                        ] else ...[
                          // Level 2: Đang xem chi tiết một Phần lớn -> Toàn bộ không gian dành cho chuyên đề & mục nhỏ
                          _buildSelectedPartDetailView(refLessons, activePart!),
                        ],
                        const SizedBox(height: 32),
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  // Header Banner thống kê định lượng
  Widget _buildHeaderStatsBanner() {
    final totalQ = _allRefLessons.fold<int>(0, (sum, l) => sum + l.questionCount) +
        _allAdvLessons.fold<int>(0, (sum, l) => sum + l.questionCount);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: const Color(0xFFEEF2FF),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.school_rounded, color: AppTheme.brandPrimary, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Lộ Trình Ngữ Pháp Chuẩn Hóa IELTS',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.brandTextPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '6 Phần lớn • 31 Chuyên đề • $totalQ câu hỏi có giải thích',
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ================= LEVEL 1: 6 THẺ LỚN TRÊN MÀN HÌNH CHÍNH (DẠNG HÌNH 1) =================
  Widget _buildSixPartLargeCards(List<GrammarLessonModel> lessons) {
    return Column(
      children: _partHeaders.map((part) {
        final pNum = part['partNumber'] as int;
        final partLessons = lessons.where((l) => l.partNumber == pNum).toList();
        final partTotalQ = partLessons.fold<int>(0, (sum, l) => sum + l.questionCount);
        final completedCount = partLessons.where((l) => _completedIds.contains(l.id)).length;
        final isPartCompleted = partLessons.isNotEmpty && completedCount == partLessons.length;

        final badge = part['badge'] as String;
        final title = part['title'] as String;
        final subtitle = part['subtitle'] as String;
        final badgeBg = part['badgeBg'] as Color;
        final badgeColor = part['badgeColor'] as Color;
        final badgeBorder = part['badgeBorder'] as Color;

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isPartCompleted ? const Color(0xFF86EFAC) : const Color(0xFFE2E8F0),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: () {
                setState(() => _selectedPart = pNum);
              },
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: badgeBorder),
                          ),
                          child: Center(
                            child: Text(
                              badge,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: badgeColor,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      title,
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.bold,
                                        color: AppTheme.brandTextPrimary,
                                        height: 1.25,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '${partLessons.length} chủ đề • $partTotalQ câu hỏi',
                                    textAlign: TextAlign.right,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF475569),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                subtitle,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748B),
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Icon(Icons.arrow_forward_ios_rounded, size: 12, color: Color(0xFF94A3B8)),
                        ),
                      ],
                    ),
                    if (completedCount > 0) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: completedCount / partLessons.length,
                          minHeight: 3,
                          backgroundColor: const Color(0xFFE2E8F0),
                          valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF16A34A)),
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
  Widget _buildSelectedPartDetailView(List<GrammarLessonModel> lessons, Map<String, dynamic> part) {
    final pNum = part['partNumber'] as int;
    final partLessons = lessons.where((l) => l.partNumber == pNum).toList();
    if (partLessons.isEmpty) return const SizedBox.shrink();

    final partTotalQ = partLessons.fold<int>(0, (sum, l) => sum + l.questionCount);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header thông tin Phần đang xem
        _buildPartSectionHeader(
          badge: part['badge'] as String,
          title: part['title'] as String,
          subtitle: part['subtitle'] as String,
          statsText: '${partLessons.length} chủ đề • $partTotalQ câu hỏi',
          badgeBg: part['badgeBg'] as Color,
          badgeColor: part['badgeColor'] as Color,
          badgeBorder: part['badgeBorder'] as Color,
        ),
        const SizedBox(height: 12),

        // Danh sách các bài học chuyên đề và từng mục nhỏ bên trong
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: partLessons.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final item = partLessons[index];
            final isCompleted = _completedIds.contains(item.id);
            final lessonCode = '$pNum.${index + 1}';
            return _buildReferenceLessonCard(lessonCode, item, isCompleted);
          },
        ),
      ],
    );
  }

  // Header phân cấp của phần lớn
  Widget _buildPartSectionHeader({
    required String badge,
    required String title,
    required String subtitle,
    required String statsText,
    required Color badgeBg,
    required Color badgeColor,
    required Color badgeBorder,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: badgeBorder),
            ),
            child: Text(
              badge,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: badgeColor,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.brandTextPrimary,
                        ),
                      ),
                    ),
                    Text(
                      statsText,
                      style: const TextStyle(fontSize: 11, color: Color(0xFF475569), fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B), height: 1.3),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Danh sách kết quả tìm kiếm (khi gõ từ khóa)
  Widget _buildSearchResultsList(List<GrammarLessonModel> lessons) {
    if (lessons.isEmpty) return _buildEmptySearchResult();

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: lessons.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final item = lessons[index];
        final isCompleted = _completedIds.contains(item.id);
        return _buildReferenceLessonCard('${item.partNumber ?? 1}.${(index % 5) + 1}', item, isCompleted);
      },
    );
  }

  // Reference Lesson Card (Hiển thị đầy đủ danh sách các phần mục nhỏ)
  Widget _buildReferenceLessonCard(String code, GrammarLessonModel item, bool isCompleted) {
    final subtopicsCount = item.subtopics.isNotEmpty ? item.subtopics.length : 1;
    final isExpanded = _expandedLessonIds.contains(item.id);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isCompleted ? const Color(0xFF86EFAC) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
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
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(13),
              child: Row(
                children: [
                  // Code Box (ví dụ: 1.1, 1.2, 2.1)
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: isCompleted ? const Color(0xFFDCFCE7) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Center(
                      child: Text(
                        code,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: isCompleted ? const Color(0xFF16A34A) : const Color(0xFF475569),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.brandTextPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                '$subtopicsCount mục nhỏ',
                                style: const TextStyle(fontSize: 10.5, color: Color(0xFF475569), fontWeight: FontWeight.bold),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '${item.questionCount} câu hỏi',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF64748B),
                                ),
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
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDCFCE7),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.check, size: 11, color: Color(0xFF16A34A)),
                          SizedBox(width: 3),
                          Text(
                            'Đã xong',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF16A34A),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Icon(
                    isExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: const Color(0xFF64748B),
                  ),
                ],
              ),
            ),
          ),

          // Danh sách các phần nhỏ (Subtopics)
          if (isExpanded && item.subtopics.isNotEmpty) ...[
            const Divider(height: 1, thickness: 1, color: Color(0xFFF1F5F9)),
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
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: isReview ? const Color(0xFFFFFBEB) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isReview ? const Color(0xFFFDE68A) : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: Row(
                          children: [
                            if (isReview) ...[
                              const Icon(Icons.star_rounded, size: 14, color: Color(0xFFD97706)),
                              const SizedBox(width: 6),
                            ] else ...[
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEEF2FF),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  'Mục ${subIdx + 1}',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.brandPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            Expanded(
                              child: Text(
                                sub.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: isReview ? FontWeight.bold : FontWeight.w600,
                                  color: isReview ? const Color(0xFFB45309) : const Color(0xFF1E293B),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: isReview ? const Color(0xFFFDE68A) : const Color(0xFFCBD5E1),
                                ),
                              ),
                              child: Text(
                                '${sub.questions.length} câu',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: isReview ? const Color(0xFFB45309) : const Color(0xFF475569),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(Icons.arrow_forward_ios_rounded, size: 10, color: Color(0xFF94A3B8)),
                          ],
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 4),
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
                      icon: const Icon(Icons.play_circle_outline_rounded, size: 15),
                      label: Text('Bắt đầu học chuyên đề này (${item.questionCount} câu)'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        side: BorderSide(color: AppTheme.brandPrimary.withValues(alpha: 0.3)),
                        foregroundColor: AppTheme.brandPrimary,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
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
    final subtopicsCount = item.subtopics.isNotEmpty ? item.subtopics.length : 1;
    final isExpanded = _expandedLessonIds.contains(item.id);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isCompleted ? const Color(0xFF86EFAC) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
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
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(13),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFDF2F8),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Center(
                      child: Icon(Icons.auto_awesome_rounded, color: Color(0xFFDB2777), size: 18),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.brandTextPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFCE7F3),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                item.bandText,
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF9D174D),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '$subtopicsCount nhóm thực hành • ${item.questionCount} câu trắc nghiệm',
                          style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    isExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: const Color(0xFF64748B),
                  ),
                ],
              ),
            ),
          ),

          // Danh sách các mục nhỏ trong bài học nâng cao
          if (isExpanded && item.subtopics.isNotEmpty) ...[
            const Divider(height: 1, thickness: 1, color: Color(0xFFF1F5F9)),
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
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFDF2F8),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                '${subIdx + 1}',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFDB2777),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                sub.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF1E293B),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: const Color(0xFFCBD5E1)),
                              ),
                              child: Text(
                                '${sub.questions.length} câu',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF475569),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(Icons.arrow_forward_ios_rounded, size: 10, color: Color(0xFF94A3B8)),
                          ],
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 4),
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
                      icon: const Icon(Icons.play_circle_outline_rounded, size: 15),
                      label: Text('Bắt đầu học chuyên đề này (${item.questionCount} câu)'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        side: BorderSide(color: AppTheme.brandPrimary.withValues(alpha: 0.3)),
                        foregroundColor: AppTheme.brandPrimary,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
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

  // 2-Tab Bar: Toàn Tập (25 Chủ Đề) | Nâng Cao Theo Band
  Widget _buildTabBar() {
    return Container(
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Color(0xFFE2E8F0), width: 1.0),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildTabItem(
              title: 'Toàn Tập (25 Chủ Đề)',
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
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? const Color(0xFF4F46E5) : const Color(0xFF64748B),
              ),
            ),
          ),
          Container(
            height: 3,
            decoration: BoxDecoration(
              color: isSelected ? const Color(0xFF4F46E5) : Colors.transparent,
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

  Widget _buildSectionHeader({
    required String badgeText,
    required Color badgeBg,
    required Color badgeColor,
    required String title,
    required String subtitle,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: badgeBg,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                badgeText,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                  color: badgeColor,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppTheme.brandTextPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: const TextStyle(
            fontSize: 12,
            color: Color(0xFF64748B),
            height: 1.35,
          ),
        ),
      ],
    );
  }

  Widget _buildEmptySearchResult() {
    return Container(
      padding: const EdgeInsets.all(24),
      alignment: Alignment.center,
      child: Column(
        children: [
          const Icon(Icons.search_off_rounded, size: 40, color: Color(0xFF94A3B8)),
          const SizedBox(height: 8),
          Text(
            'Không tìm thấy chủ đề nào cho "$_searchQuery"',
            style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }
}
