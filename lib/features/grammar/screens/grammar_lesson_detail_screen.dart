import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../services/roadmap_progress_service.dart';
import '../data/grammar_lessons_data.dart';
import '../data/grammar_lessons_repository.dart';
import '../models/grammar_lesson_model.dart';
import '../../../shared/widgets/app_back_button.dart';

class GrammarLessonDetailScreen extends StatefulWidget {
  final String lessonId;
  final int initialSubtopicIndex;

  const GrammarLessonDetailScreen({
    super.key,
    required this.lessonId,
    this.initialSubtopicIndex = 0,
  });

  @override
  State<GrammarLessonDetailScreen> createState() => _GrammarLessonDetailScreenState();
}

class _GrammarLessonDetailScreenState extends State<GrammarLessonDetailScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final RoadmapProgressService _roadmapService = RoadmapProgressService();
  final ScrollController _subtopicScrollController = ScrollController();
  final ScrollController _jumperScrollController = ScrollController();

  GrammarLessonModel? _lesson;
  int _activeSubtopicIndex = 0;
  int _currentQuestionIndex = 0;

  // subtopicId -> (questionIndex -> selectedOptionIndex)
  final Map<String, Map<int, int>> _subtopicAnswers = {};

  bool _isLessonCompleted = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _activeSubtopicIndex = widget.initialSubtopicIndex;
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
    _loadLesson();
  }

  Future<void> _loadLesson() async {
    final repoLesson = await GrammarLessonsRepository.instance.getLessonById(widget.lessonId);
    final fallbackLesson = GrammarLessonsData.getLessonById(widget.lessonId);
    final fallbackFirst = GrammarLessonsData.getAllLessons().first;

    final resolved = repoLesson ?? fallbackLesson ?? fallbackFirst;

    if (mounted) {
      setState(() {
        _lesson = resolved;
        _isLoading = false;
        _activeSubtopicIndex = widget.initialSubtopicIndex;
        _currentQuestionIndex = 0;
      });
      _checkInitialCompletion();

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_subtopicScrollController.hasClients && _activeSubtopicIndex > 0) {
          _subtopicScrollController.animateTo(
            (_activeSubtopicIndex * 120.0).clamp(0.0, _subtopicScrollController.position.maxScrollExtent),
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOut,
          );
        }
      });
    }
  }

  Future<void> _checkInitialCompletion() async {
    try {
      final allCompleted = await _roadmapService.getAllCompletedLessonIds();
      if (mounted && _lesson != null && allCompleted.contains(_lesson!.id)) {
        setState(() {
          _isLessonCompleted = true;
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _tabController.dispose();
    _subtopicScrollController.dispose();
    _jumperScrollController.dispose();
    super.dispose();
  }

  List<GrammarSubTopic> get _effectiveSubtopics {
    if (_lesson == null) return const [];
    if (_lesson!.subtopics.isNotEmpty) {
      return _lesson!.subtopics;
    }
    // Synthetic fallback for legacy models
    return [
      GrammarSubTopic(
        id: '${_lesson!.id}_sub_all',
        title: 'Nội dung bài học',
        orderIndex: 1,
        theoryRows: _lesson!.theorySections.expand((s) => s.rows).toList(),
        examTips: _lesson!.theorySections.expand((s) => s.examTips).toList(),
        questions: _lesson!.questions,
        isMixedReview: false,
      ),
    ];
  }

  GrammarSubTopic? get _currentSubtopic {
    final subs = _effectiveSubtopics;
    if (subs.isEmpty) return null;
    if (_activeSubtopicIndex < 0 || _activeSubtopicIndex >= subs.length) {
      return subs.first;
    }
    return subs[_activeSubtopicIndex];
  }

  Map<int, int> get _currentAnswers {
    final sub = _currentSubtopic;
    if (sub == null) return const {};
    return _subtopicAnswers.putIfAbsent(sub.id, () => {});
  }

  void _onSelectSubtopic(int index) {
    if (index == _activeSubtopicIndex) return;
    setState(() {
      _activeSubtopicIndex = index;
      _currentQuestionIndex = 0;
    });
    _scrollToActiveQuestion(0);
  }

  void _scrollToActiveQuestion(int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_jumperScrollController.hasClients) return;
      const double itemWidth = 38.0;
      final double targetOffset = (index * itemWidth) - 80;
      _jumperScrollController.animateTo(
        targetOffset.clamp(0.0, _jumperScrollController.position.maxScrollExtent),
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
      );
    });
  }

  void _onOptionSelected(int qIndex, int optIndex) {
    final sub = _currentSubtopic;
    if (sub == null) return;
    final answers = _subtopicAnswers.putIfAbsent(sub.id, () => {});
    if (answers.containsKey(qIndex)) return; // Khóa sau khi đã chọn

    setState(() {
      answers[qIndex] = optIndex;
    });

    _checkTotalLessonCompletion();
  }

  void _checkTotalLessonCompletion() {
    final lesson = _lesson;
    if (lesson == null || _isLessonCompleted) return;

    int totalQuestions = 0;
    int totalAnswered = 0;

    for (final sub in _effectiveSubtopics) {
      totalQuestions += sub.questions.length;
      final answers = _subtopicAnswers[sub.id];
      if (answers != null) {
        totalAnswered += answers.length;
      }
    }

    if (totalQuestions > 0 && totalAnswered >= totalQuestions) {
      _completeLesson();
    }
  }

  Future<void> _completeLesson() async {
    if (_lesson == null || _isLessonCompleted) return;
    await _roadmapService.recordLessonCompleted(
      _lesson!.id,
      durationMinutes: _lesson!.durationMinutes,
      lessonTitle: _lesson!.title,
    );

    if (mounted) {
      setState(() => _isLessonCompleted = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text('🎉 Hoàn thành xuất sắc: ${_lesson!.titleEn}! Tiến độ đã được ghi nhận.'),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF16A34A),
          duration: const Duration(seconds: 4),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: AppTheme.brandBackground,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          leading: const AppBackButton(),
          title: const Text(
            'Bài học ngữ pháp',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: AppTheme.brandTextPrimary,
            ),
          ),
        ),
        body: const Center(
          child: CircularProgressIndicator(color: AppTheme.brandPrimary),
        ),
      );
    }

    final lesson = _lesson;
    if (lesson == null) {
      return Scaffold(
        backgroundColor: AppTheme.brandBackground,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          leading: const AppBackButton(),
          title: const Text(
            'Bài học ngữ pháp',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: AppTheme.brandTextPrimary,
            ),
          ),
        ),
        body: const Center(child: Text('Không tìm thấy bài học')),
      );
    }

    final currentSub = _currentSubtopic;
    final int questionCount = currentSub?.questions.length ?? 0;

    return Scaffold(
      backgroundColor: AppTheme.brandBackground,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: const AppBackButton(),
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              lesson.titleEn,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.bold,
                color: AppTheme.brandTextPrimary,
              ),
            ),
            Text(
              lesson.titleVi,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                color: Color(0xFF64748B),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        actions: [
          // Compact Mobile Actions
          if (_isLessonCompleted)
            Container(
              margin: const EdgeInsets.only(right: 6),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFDCFCE7),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: const Color(0xFF86EFAC)),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.check_circle_rounded, size: 11, color: Color(0xFF16A34A)),
                  SizedBox(width: 3),
                  Text(
                    'Đã xong',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF15803D),
                    ),
                  ),
                ],
              ),
            ),
          Container(
            margin: const EdgeInsets.only(right: 12),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: AppTheme.brandPrimary.withValues(alpha: 0.2)),
            ),
            child: Text(
              lesson.bandText,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: AppTheme.brandPrimary,
              ),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(46),
          child: Container(
            color: Colors.white,
            child: TabBar(
              controller: _tabController,
              labelColor: AppTheme.brandPrimary,
              unselectedLabelColor: const Color(0xFF64748B),
              indicatorColor: AppTheme.brandPrimary,
              indicatorWeight: 2.5,
              labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              tabs: [
                const Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.menu_book_rounded, size: 15),
                      SizedBox(width: 6),
                      Text('Lý thuyết'),
                    ],
                  ),
                ),
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.quiz_outlined, size: 15),
                      const SizedBox(width: 6),
                      Text('Luyện tập ($questionCount)'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          // Subtopic Selector (Pinned cleanly on top of content)
          Container(
            color: Colors.white,
            child: _buildSubtopicSelector(),
          ),
          const Divider(height: 1, thickness: 1, color: Color(0xFFE2E8F0)),

          // Tab content area
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                // Tab 1: Theory
                _buildTheoryTab(currentSub),

                // Tab 2: Exercises
                _buildExerciseTab(currentSub),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: _buildBottomBar(currentSub),
    );
  }

  // Horizontal Subtopic Selector Bar
  Widget _buildSubtopicSelector() {
    final subtopics = _effectiveSubtopics;
    if (subtopics.length <= 1) return const SizedBox.shrink();

    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: ListView.separated(
        controller: _subtopicScrollController,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: subtopics.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final sub = subtopics[index];
          final bool isSelected = index == _activeSubtopicIndex;
          final bool isReview = sub.isMixedReview;
          final int qCount = sub.questions.length;

          Color bgColor;
          Color borderColor;
          Color textColor;

          if (isSelected) {
            bgColor = AppTheme.brandPrimary;
            borderColor = AppTheme.brandPrimary;
            textColor = Colors.white;
          } else if (isReview) {
            bgColor = const Color(0xFFFFFBEB);
            borderColor = const Color(0xFFFDE68A);
            textColor = const Color(0xFFB45309);
          } else {
            bgColor = const Color(0xFFF8FAFC);
            borderColor = const Color(0xFFE2E8F0);
            textColor = const Color(0xFF475569);
          }

          return InkWell(
            onTap: () => _onSelectSubtopic(index),
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: borderColor),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isReview) ...[
                    Icon(
                      Icons.star_rounded,
                      size: 14,
                      color: isSelected ? Colors.white : const Color(0xFFD97706),
                    ),
                    const SizedBox(width: 4),
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: isSelected ? Colors.white.withValues(alpha: 0.2) : const Color(0xFFE2E8F0),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '${index + 1}',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: isSelected ? Colors.white : const Color(0xFF334155),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    isReview ? 'Tổng hợp ($qCount)' : '${sub.title.split('(').first.trim()} ($qCount)',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                      color: textColor,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ================= TAB 1: THEORY =================
  Widget _buildTheoryTab(GrammarSubTopic? subtopic) {
    if (subtopic == null) {
      return const Center(child: Text('Chưa có dữ liệu lý thuyết'));
    }

    final bool isReview = subtopic.isMixedReview;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Subtopic Header Card
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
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
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: isReview ? const Color(0xFFFEF3C7) : const Color(0xFFEEF2FF),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        isReview ? 'BÀI TẬP TỔNG HỢP' : 'MỤC ${_activeSubtopicIndex + 1} / ${_effectiveSubtopics.length}',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: isReview ? const Color(0xFFB45309) : AppTheme.brandPrimary,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '${subtopic.questions.length} câu trắc nghiệm',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF475569),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  subtopic.title,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.brandTextPrimary,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Overview Explanations
          if (subtopic.theoryContent.isNotEmpty) ...[
            ...subtopic.theoryContent.map((content) => _buildTheoryExplanationCard(content)),
            const SizedBox(height: 14),
          ],

          // Theory Tables
          if (subtopic.theoryTables.isNotEmpty) ...[
            ...subtopic.theoryTables.map((table) => _buildTheoryTableCard(table)),
            const SizedBox(height: 14),
          ],

          // Theory Rows (Formulas / Usages)
          if (subtopic.theoryRows.isNotEmpty && subtopic.theoryTables.isEmpty) ...[
            _buildTheoryRowsSection(subtopic.theoryRows),
            const SizedBox(height: 14),
          ],

          // Exam Tips & Callouts
          if (subtopic.examTips.isNotEmpty) ...[
            _buildExamTipsCard(subtopic.examTips),
            const SizedBox(height: 16),
          ],

          // Mixed Review Note Card
          if (isReview) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFBFDBFE)),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.workspace_premium_rounded, color: AppTheme.brandPrimary, size: 22),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Bài tập tổng hợp trộn tất cả các mục nhỏ trong bài học để rèn luyện phản xạ ngữ pháp IELTS. Hãy làm bài tập ngay!',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF1E3A8A),
                        fontWeight: FontWeight.w500,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Call to action button to Practice Tab
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 6, bottom: 20),
            child: ElevatedButton.icon(
              onPressed: () {
                _tabController.animateTo(1);
              },
              icon: const Icon(Icons.arrow_forward_rounded, size: 16),
              label: Text('Làm bài tập mục này (${subtopic.questions.length} câu)'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.brandPrimary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
              ),
            ),
          ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }

  Widget _buildTheoryExplanationCard(String content) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Text(
        content,
        style: const TextStyle(
          fontSize: 13,
          color: Color(0xFF334155),
          height: 1.5,
        ),
      ),
    );
  }

  Widget _buildTheoryTableCard(GrammarTheoryTable table) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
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
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: Color(0xFFF8FAFC),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(12),
                topRight: Radius.circular(12),
              ),
              border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            child: Row(
              children: [
                const Icon(Icons.table_chart_rounded, size: 15, color: AppTheme.brandPrimary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    table.heading.isNotEmpty ? table.heading : 'Bảng tổng hợp ngữ pháp',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEEF2FF),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.swipe_rounded, size: 11, color: AppTheme.brandPrimary),
                      SizedBox(width: 3),
                      Text(
                        'Vuốt ngang',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.brandPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: DataTable(
              headingRowColor: WidgetStateProperty.all(const Color(0xFFEEF2FF)),
              headingTextStyle: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12,
                color: Color(0xFF3730A3),
              ),
              dataTextStyle: const TextStyle(
                fontSize: 12,
                color: Color(0xFF334155),
              ),
              columnSpacing: 18,
              horizontalMargin: 14,
              columns: table.headers
                  .map((h) => DataColumn(label: Text(h.isNotEmpty ? h : '-')))
                  .toList(),
              rows: table.rows.asMap().entries.map((entry) {
                final int rIdx = entry.key;
                final List<String> r = entry.value;
                return DataRow(
                  color: WidgetStateProperty.all(
                    rIdx.isEven ? Colors.white : const Color(0xFFF8FAFC),
                  ),
                  cells: List.generate(
                    table.headers.length,
                    (colIdx) => DataCell(
                      ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 80, maxWidth: 280),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            colIdx < r.length ? r[colIdx] : '-',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: colIdx == 0 ? FontWeight.w600 : FontWeight.normal,
                              color: colIdx == 0 ? const Color(0xFF0F172A) : const Color(0xFF334155),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTheoryRowsSection(List<GrammarTheoryRow> rows) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: rows.map((r) {
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1E293B),
                  ),
                ),
                if (r.usage.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    r.usage,
                    style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                  ),
                ],
                if (r.formula.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEEF2FF),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'Công thức: ${r.formula}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF3730A3),
                      ),
                    ),
                  ),
                ],
                if (r.example.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Ví dụ: "${r.example}"',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontStyle: FontStyle.italic,
                      color: Color(0xFF2563EB),
                    ),
                  ),
                ],
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildExamTipsCard(List<String> tips) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.lightbulb_outline_rounded, color: Color(0xFFD97706), size: 18),
              SizedBox(width: 8),
              Text(
                'Mẹo thực chiến & Lưu ý quan trọng:',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFFB45309),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...tips.map(
            (tip) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('• ', style: TextStyle(color: Color(0xFFD97706), fontWeight: FontWeight.bold)),
                  Expanded(
                    child: Text(
                      tip,
                      style: const TextStyle(fontSize: 12, color: Color(0xFF92400E), height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ================= TAB 2: EXERCISES =================
  Widget _buildExerciseTab(GrammarSubTopic? subtopic) {
    if (subtopic == null || subtopic.questions.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.menu_book_rounded, size: 48, color: Color(0xFF94A3B8)),
              const SizedBox(height: 12),
              const Text(
                'Mục này tập trung vào phần lý thuyết',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
              ),
              const SizedBox(height: 6),
              const Text(
                'Hãy chuyển sang mục bài tập tiếp theo hoặc ôn kỹ lý thuyết.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  if (_activeSubtopicIndex + 1 < _effectiveSubtopics.length) {
                    _onSelectSubtopic(_activeSubtopicIndex + 1);
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.brandPrimary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: const Text('Chuyển sang mục tiếp theo →'),
              ),
            ],
          ),
        ),
      );
    }

    final questions = subtopic.questions;
    if (_currentQuestionIndex >= questions.length) {
      _currentQuestionIndex = questions.length - 1;
    }

    final q = questions[_currentQuestionIndex];
    final answers = _currentAnswers;
    final selectedOpt = answers[_currentQuestionIndex];
    final isAnswered = selectedOpt != null;
    final isCorrect = isAnswered && selectedOpt == q.correctIndex;

    int correctCount = 0;
    answers.forEach((qIdx, optIdx) {
      if (qIdx < questions.length && optIdx == questions[qIdx].correctIndex) {
        correctCount++;
      }
    });

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Step Counter & Header stats
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'CÂU ${_currentQuestionIndex + 1} / ${questions.length}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.brandPrimary,
                  letterSpacing: 0.5,
                ),
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDCFCE7),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'Đúng: $correctCount/${answers.length}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF15803D),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () => _showQuestionGridSheet(questions, answers),
                    borderRadius: BorderRadius.circular(4),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEEF2FF),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: const Color(0xFFC7D2FE)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.grid_view_rounded, size: 12, color: AppTheme.brandPrimary),
                          SizedBox(width: 4),
                          Text(
                            'Xem tất cả',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.brandPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Linear Progress Indicator
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (_currentQuestionIndex + 1) / questions.length,
              minHeight: 5,
              backgroundColor: const Color(0xFFE2E8F0),
              valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.brandPrimary),
            ),
          ),
          const SizedBox(height: 12),

          // Horizontal Question Jumper (Auto-scrolling)
          _buildQuestionJumper(questions.length, answers),
          const SizedBox(height: 14),

          // Question Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFCBD5E1)),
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
                const Row(
                  children: [
                    Icon(Icons.help_outline_rounded, size: 15, color: Color(0xFF64748B)),
                    SizedBox(width: 6),
                    Text(
                      'Chọn đáp án đúng nhất để hoàn thành câu:',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  q.questionText,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.brandTextPrimary,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Options List (A, B, C, D)
          ...List.generate(q.options.length, (idx) {
            final opt = q.options[idx];
            final optionLabel = String.fromCharCode(65 + idx);

            Color bgColor = Colors.white;
            Color borderColor = const Color(0xFFE2E8F0);
            Color labelBg = const Color(0xFFF1F5F9);
            Color labelTextColor = const Color(0xFF475569);

            if (isAnswered) {
              if (idx == q.correctIndex) {
                bgColor = const Color(0xFFF0FDF4);
                borderColor = const Color(0xFF86EFAC);
                labelBg = const Color(0xFF22C55E);
                labelTextColor = Colors.white;
              } else if (idx == selectedOpt) {
                bgColor = const Color(0xFFFEF2F2);
                borderColor = const Color(0xFFFCA5A5);
                labelBg = const Color(0xFFEF4444);
                labelTextColor = Colors.white;
              }
            }

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                child: InkWell(
                  onTap: () => _onOptionSelected(_currentQuestionIndex, idx),
                  borderRadius: BorderRadius.circular(8),
                  child: Ink(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: bgColor,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: borderColor, width: 1.5),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: labelBg,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Center(
                            child: Text(
                              optionLabel,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                                color: labelTextColor,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            opt,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: isAnswered && (idx == q.correctIndex || idx == selectedOpt)
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                              color: AppTheme.brandTextPrimary,
                            ),
                          ),
                        ),
                        if (isAnswered && idx == q.correctIndex)
                          const Icon(Icons.check_circle_rounded, color: Color(0xFF16A34A), size: 20)
                        else if (isAnswered && idx == selectedOpt)
                          const Icon(Icons.cancel_rounded, color: Color(0xFFDC2626), size: 20),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),

          // Vietnamese Explanation Box
          if (isAnswered) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isCorrect ? const Color(0xFFF0FDF4) : const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isCorrect ? const Color(0xFFBBF7D0) : const Color(0xFFFDE68A),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        isCorrect ? Icons.check_circle_outline_rounded : Icons.info_outline_rounded,
                        size: 18,
                        color: isCorrect ? const Color(0xFF16A34A) : const Color(0xFFD97706),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isCorrect ? 'Chính xác! 👏' : 'Chưa đúng! Giải thích chi tiết:',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: isCorrect ? const Color(0xFF15803D) : const Color(0xFFB45309),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    q.explanation.isNotEmpty ? q.explanation : 'Đáp án chính xác là: ${q.options[q.correctIndex]}',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: isCorrect ? const Color(0xFF166534) : const Color(0xFF92400E),
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  // Mini Question Jumper Bar (Horizontal row of numbers)
  Widget _buildQuestionJumper(int totalQuestions, Map<int, int> answers) {
    return SizedBox(
      height: 32,
      child: ListView.separated(
        controller: _jumperScrollController,
        scrollDirection: Axis.horizontal,
        itemCount: totalQuestions,
        separatorBuilder: (context, index) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          final bool isCurrent = index == _currentQuestionIndex;
          final bool isAnswered = answers.containsKey(index);
          final questions = _currentSubtopic?.questions;
          final bool isCorrect = isAnswered &&
              questions != null &&
              index < questions.length &&
              answers[index] == questions[index].correctIndex;

          Color bgColor;
          Color borderColor;
          Color textColor;

          if (isCurrent) {
            bgColor = AppTheme.brandPrimary;
            borderColor = AppTheme.brandPrimary;
            textColor = Colors.white;
          } else if (isAnswered) {
            if (isCorrect) {
              bgColor = const Color(0xFFDCFCE7);
              borderColor = const Color(0xFF86EFAC);
              textColor = const Color(0xFF15803D);
            } else {
              bgColor = const Color(0xFFFEE2E2);
              borderColor = const Color(0xFFFCA5A5);
              textColor = const Color(0xFFB91C1C);
            }
          } else {
            bgColor = const Color(0xFFF1F5F9);
            borderColor = const Color(0xFFE2E8F0);
            textColor = const Color(0xFF475569);
          }

          return InkWell(
            onTap: () {
              setState(() => _currentQuestionIndex = index);
              _scrollToActiveQuestion(index);
            },
            borderRadius: BorderRadius.circular(4),
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: borderColor, width: isCurrent ? 1.5 : 1),
              ),
              child: Center(
                child: Text(
                  '${index + 1}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: isCurrent ? FontWeight.bold : FontWeight.w600,
                    color: textColor,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // Question Overview Modal Bottom Sheet
  void _showQuestionGridSheet(List<GrammarQuestion> questions, Map<int, int> answers) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.72,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(16),
              topRight: Radius.circular(16),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Danh sách câu hỏi (${questions.length} câu)',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.brandTextPrimary,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded, size: 20, color: Color(0xFF64748B)),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Legend
              Wrap(
                spacing: 12,
                runSpacing: 6,
                children: [
                  _buildLegendItem(const Color(0xFFDCFCE7), const Color(0xFF15803D), 'Đúng'),
                  _buildLegendItem(const Color(0xFFFEE2E2), const Color(0xFFB91C1C), 'Sai'),
                  _buildLegendItem(AppTheme.brandPrimary, Colors.white, 'Đang làm'),
                  _buildLegendItem(const Color(0xFFF1F5F9), const Color(0xFF475569), 'Chưa làm'),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),
              const SizedBox(height: 12),
              // Grid
              Expanded(
                child: GridView.builder(
                  itemCount: questions.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 5,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 1.3,
                  ),
                  itemBuilder: (context, idx) {
                    final bool isCurrent = idx == _currentQuestionIndex;
                    final bool isAnswered = answers.containsKey(idx);
                    final bool isCorrect = isAnswered && answers[idx] == questions[idx].correctIndex;

                    Color bg;
                    Color border;
                    Color text;

                    if (isCurrent) {
                      bg = AppTheme.brandPrimary;
                      border = AppTheme.brandPrimary;
                      text = Colors.white;
                    } else if (isAnswered) {
                      if (isCorrect) {
                        bg = const Color(0xFFDCFCE7);
                        border = const Color(0xFF86EFAC);
                        text = const Color(0xFF15803D);
                      } else {
                        bg = const Color(0xFFFEE2E2);
                        border = const Color(0xFFFCA5A5);
                        text = const Color(0xFFB91C1C);
                      }
                    } else {
                      bg = const Color(0xFFF8FAFC);
                      border = const Color(0xFFE2E8F0);
                      text = const Color(0xFF475569);
                    }

                    return InkWell(
                      onTap: () {
                        Navigator.pop(ctx);
                        setState(() => _currentQuestionIndex = idx);
                        _scrollToActiveQuestion(idx);
                      },
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: border, width: isCurrent ? 1.5 : 1),
                        ),
                        child: Center(
                          child: Text(
                            '${idx + 1}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: isCurrent ? FontWeight.bold : FontWeight.w600,
                              color: text,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLegendItem(Color bg, Color textColor, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(color: const Color(0xFFCBD5E1), width: 0.5),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(fontSize: 11, color: textColor, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }

  // Bottom Navigation Bar
  Widget _buildBottomBar(GrammarSubTopic? currentSub) {
    if (currentSub == null) return const SizedBox.shrink();

    final questions = currentSub.questions;
    final bool hasNext = _currentQuestionIndex + 1 < questions.length;
    final bool hasPrev = _currentQuestionIndex > 0;
    final bool hasNextSubtopic = _activeSubtopicIndex + 1 < _effectiveSubtopics.length;

    return SafeArea(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          border: const Border(top: BorderSide(color: Color(0xFFE2E8F0))),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 4,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: Row(
          children: [
            if (_tabController.index == 1 && hasPrev) ...[
              OutlinedButton.icon(
                onPressed: () {
                  setState(() => _currentQuestionIndex--);
                  _scrollToActiveQuestion(_currentQuestionIndex);
                },
                icon: const Icon(Icons.arrow_back_rounded, size: 14),
                label: const Text('Trước'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  side: const BorderSide(color: Color(0xFFCBD5E1)),
                  foregroundColor: const Color(0xFF475569),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: ElevatedButton(
                onPressed: () {
                  if (_tabController.index == 0) {
                    _tabController.animateTo(1);
                  } else {
                    if (hasNext) {
                      setState(() => _currentQuestionIndex++);
                      _scrollToActiveQuestion(_currentQuestionIndex);
                    } else if (hasNextSubtopic) {
                      _onSelectSubtopic(_activeSubtopicIndex + 1);
                      _tabController.animateTo(0);
                    } else if (!_isLessonCompleted) {
                      _completeLesson();
                    } else {
                      context.pop();
                    }
                  }
                },
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  backgroundColor: AppTheme.brandPrimary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        _tabController.index == 0
                            ? 'Luyện tập (${questions.length} câu) →'
                            : (hasNext
                                ? 'Câu tiếp theo →'
                                : (hasNextSubtopic
                                    ? 'Mục tiếp theo →'
                                    : (_isLessonCompleted ? 'Về Trang Chủ' : 'Hoàn thành bài học 🎉'))),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
