import '../../../shared/responsive/responsive_builder.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../services/roadmap_progress_service.dart';
import '../data/grammar_lessons_data.dart';
import '../data/grammar_lessons_repository.dart';
import '../models/grammar_lesson_model.dart';
import '../widgets/grammar_answer_option.dart';
import '../../../shared/widgets/custom_button.dart';
import '../../../shared/widgets/learning_ui.dart';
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
  State<GrammarLessonDetailScreen> createState() =>
      _GrammarLessonDetailScreenState();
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
    final repoLesson =
        await GrammarLessonsRepository.instance.getLessonById(widget.lessonId);
    final fallbackLesson = GrammarLessonsData.getLessonById(widget.lessonId);
    final fallbackFirst = GrammarLessonsData.getAllLessons().first;

    final isSample = widget.lessonId == 'sample_a2_comparatives' ||
        widget.lessonId == 'sample-a2-comparatives';
    final resolved =
        isSample ? repoLesson : (repoLesson ?? fallbackLesson ?? fallbackFirst);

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
            (_activeSubtopicIndex * 120.0)
                .clamp(0.0, _subtopicScrollController.position.maxScrollExtent),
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
      final double itemWidth =
          48 * MediaQuery.textScalerOf(context).scale(12) / 12 + 6;
      final double targetOffset = (index * itemWidth) - 80;
      _jumperScrollController.animateTo(
        targetOffset.clamp(
            0.0, _jumperScrollController.position.maxScrollExtent),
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
      countForDailyGoal: _lesson!.id != 'sample_a2_comparatives',
    );

    if (mounted) {
      setState(() => _isLessonCompleted = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle_rounded,
                  color: AppTheme.surface, size: AppDimensions.iconSmall),
              const SizedBox(width: AppSpace.s8),
              Expanded(
                child: Text(
                    '🎉 Hoàn thành xuất sắc: ${_lesson!.titleEn}! Tiến độ đã được ghi nhận.'),
              ),
            ],
          ),
          backgroundColor: AppTheme.success,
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
          backgroundColor: AppTheme.surface,
          elevation: 0,
          leading: const AppBackButton(),
          title: Text(
            'Bài học ngữ pháp',
            style: Theme.of(context).textTheme.titleMedium!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.brandTextPrimary,
                ),
          ),
        ),
        body: const ResponsiveContent(
            child: Center(
                child: LearningStatePanel(kind: LearningStateKind.loading))),
      );
    }

    final lesson = _lesson;
    if (lesson == null) {
      return Scaffold(
        backgroundColor: AppTheme.brandBackground,
        appBar: AppBar(
          backgroundColor: AppTheme.surface,
          elevation: 0,
          leading: const AppBackButton(),
          title: Text(
            'Bài học ngữ pháp',
            style: Theme.of(context).textTheme.titleMedium!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.brandTextPrimary,
                ),
          ),
        ),
        body: const ResponsiveContent(
            child: Center(
                child: LearningStatePanel(
                    kind: LearningStateKind.empty,
                    title: 'Không tìm thấy bài học'))),
      );
    }

    final currentSub = _currentSubtopic;
    final int questionCount = currentSub?.questions.length ?? 0;

    return Scaffold(
      backgroundColor: AppTheme.brandBackground,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Ngữ pháp'),
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(
              48 * MediaQuery.textScalerOf(context).scale(14) / 14),
          child: TabBar(
            controller: _tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelStyle: Theme.of(context).textTheme.titleSmall,
            tabs: [
              Tab(
                  height: 48 * MediaQuery.textScalerOf(context).scale(14) / 14,
                  text: 'Lý thuyết'),
              Tab(
                  height: 48 * MediaQuery.textScalerOf(context).scale(14) / 14,
                  text: 'Luyện tập ($questionCount)'),
            ],
          ),
        ),
      ),
      body: ResponsiveContent(
          child: Column(
        children: [
          // Subtopic Selector (Pinned cleanly on top of content)
          Container(
            color: AppTheme.surface,
            child: _buildSubtopicSelector(),
          ),
          const Divider(
              height: 1, thickness: 1, color: AppTheme.outlineVariant),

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
      )),
      bottomNavigationBar: _buildBottomBar(currentSub),
    );
  }

  // Horizontal Subtopic Selector Bar
  Widget _buildSubtopicSelector() {
    final subtopics = _effectiveSubtopics;
    if (subtopics.length <= 1) return const SizedBox.shrink();

    return Container(
      height: 64 * MediaQuery.textScalerOf(context).scale(12) / 12,
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: ListView.separated(
        controller: _subtopicScrollController,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: subtopics.length,
        separatorBuilder: (context, index) =>
            const SizedBox(width: AppSpace.s8),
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
            textColor = AppTheme.surface;
          } else if (isReview) {
            bgColor = AppTheme.tintAmberBg;
            borderColor = AppTheme.tintAmberBg;
            textColor = AppTheme.tintAmberText;
          } else {
            bgColor = AppTheme.background;
            borderColor = AppTheme.outlineVariant;
            textColor = AppTheme.onSurfaceVariant;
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
              child: Wrap(
                runSpacing: AppSpace.s8,
                children: [
                  if (isReview) ...[
                    Icon(
                      Icons.star_rounded,
                      size: AppDimensions.iconExtraSmall,
                      color: isSelected
                          ? AppTheme.surface
                          : AppTheme.tintAmberText,
                    ),
                    const SizedBox(width: AppSpace.s4),
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppTheme.surface.withValues(alpha: 0.2)
                            : AppTheme.outlineVariant,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '${index + 1}',
                        style:
                            Theme.of(context).textTheme.labelMedium!.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: isSelected
                                      ? AppTheme.surface
                                      : AppTheme.onSurface,
                                ),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    isReview
                        ? 'Tổng hợp ($qCount)'
                        : '${sub.title.split('(').first.trim()} ($qCount)',
                    style: Theme.of(context).textTheme.bodySmall!.copyWith(
                          fontWeight:
                              isSelected ? FontWeight.bold : FontWeight.w600,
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
      padding: EdgeInsets.symmetric(
          horizontal: AppSpace.pagePadding(MediaQuery.sizeOf(context).width),
          vertical: AppSpace.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_lesson!.titleEn,
              style: Theme.of(context).textTheme.headlineSmall),
          Text(_lesson!.titleVi, style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: AppSpace.s12),
          Wrap(spacing: AppSpace.s8, runSpacing: AppSpace.s8, children: [
            Chip(label: Text(_lesson!.bandText)),
            if (_isLessonCompleted) const Chip(label: Text('Đã hoàn thành')),
          ]),
          const SizedBox(height: AppSpace.s20),
          Text(
            subtopic.title,
            style: Theme.of(context).textTheme.titleMedium!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.brandTextPrimary,
                  height: 1.35,
                ),
          ),
          const SizedBox(height: 10),

          // Overview Explanations
          if (subtopic.theoryContent.isNotEmpty) ...[
            ...subtopic.theoryContent
                .map((content) => _buildTheoryExplanationCard(content)),
            const SizedBox(height: 14),
          ],

          // Theory Tables
          if (subtopic.theoryTables.isNotEmpty) ...[
            ...subtopic.theoryTables
                .map((table) => _buildTheoryTableCard(table)),
            const SizedBox(height: 14),
          ],

          // Theory Rows (Formulas / Usages)
          if (subtopic.theoryRows.isNotEmpty &&
              subtopic.theoryTables.isEmpty) ...[
            _buildTheoryRowsSection(subtopic.theoryRows),
            const SizedBox(height: 14),
          ],

          // Exam Tips & Callouts
          if (subtopic.examTips.isNotEmpty) ...[
            _buildExamTipsCard(subtopic.examTips),
            const SizedBox(height: AppSpace.s16),
          ],

          // Mixed Review Note Card
          if (isReview) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.tintAmberBg,
                borderRadius: BorderRadius.circular(AppRadius.card),
                border: Border.all(color: const Color(0xFFBFDBFE)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.workspace_premium_rounded,
                      color: AppTheme.brandPrimary,
                      size: AppDimensions.iconMedium),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Bài tập tổng hợp trộn tất cả các mục nhỏ trong bài học để rèn luyện phản xạ ngữ pháp IELTS. Hãy làm bài tập ngay!',
                      style: Theme.of(context).textTheme.titleSmall!.copyWith(
                            color: AppTheme.tintAmberText,
                            fontWeight: FontWeight.w500,
                            height: 1.4,
                          ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.s16),
          ],

          // Call to action button to Practice Tab
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 6, bottom: 20),
            child: ElevatedButton.icon(
              onPressed: () {
                _tabController.animateTo(1);
              },
              icon: const Icon(Icons.arrow_forward_rounded,
                  size: AppDimensions.iconExtraSmall),
              label: Text(
                  'Làm bài tập mục này (${subtopic.questions.length} câu)'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.brandPrimary,
                foregroundColor: AppTheme.surface,
                padding: const EdgeInsets.symmetric(vertical: 13),
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.button)),
                textStyle: Theme.of(context).textTheme.titleSmall!.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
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
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Text(
        content,
        style: Theme.of(context).textTheme.bodyMedium!.copyWith(
              color: AppTheme.onSurface,
              height: 1.5,
            ),
      ),
    );
  }

  Widget _buildTheoryTableCard(GrammarTheoryTable table) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: AppTheme.background,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(12),
                topRight: Radius.circular(12),
              ),
              border:
                  Border(bottom: BorderSide(color: AppTheme.outlineVariant)),
            ),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                  table.heading.isNotEmpty
                      ? table.heading
                      : 'Bảng tổng hợp ngữ pháp',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: AppSpace.s8),
              Text('Vuốt ngang để đọc bảng',
                  style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: DataTable(
              dataRowMinHeight: 48,
              dataRowMaxHeight: double.infinity,
              headingRowHeight:
                  64 * MediaQuery.textScalerOf(context).scale(12) / 12,
              headingRowColor:
                  WidgetStateProperty.all(AppTheme.primaryContainer),
              headingTextStyle:
                  Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primary,
                      ),
              dataTextStyle: Theme.of(context).textTheme.bodySmall!.copyWith(
                    color: AppTheme.onSurface,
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
                    rIdx.isEven ? AppTheme.surface : AppTheme.background,
                  ),
                  cells: List.generate(
                    table.headers.length,
                    (colIdx) => DataCell(
                      ConstrainedBox(
                        constraints:
                            const BoxConstraints(minWidth: 80, maxWidth: 280),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            colIdx < r.length ? r[colIdx] : '-',
                            style:
                                Theme.of(context).textTheme.bodySmall!.copyWith(
                                      fontWeight: colIdx == 0
                                          ? FontWeight.w600
                                          : FontWeight.normal,
                                      color: colIdx == 0
                                          ? AppTheme.onSurface
                                          : AppTheme.onSurface,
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
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: rows.map((r) {
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.background,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppTheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.title,
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.onSurface,
                      ),
                ),
                if (r.usage.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.s4),
                  Text(
                    r.usage,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall!
                        .copyWith(color: AppTheme.onSurfaceVariant),
                  ),
                ],
                if (r.formula.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryContainer,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'Công thức: ${r.formula}',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primary,
                          ),
                    ),
                  ),
                ],
                if (r.example.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Ví dụ: "${r.example}"',
                    style: Theme.of(context).textTheme.bodySmall!.copyWith(
                          fontStyle: FontStyle.italic,
                          color: AppTheme.tintAmberText,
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
        color: AppTheme.tintAmberBg,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppTheme.tintAmberBg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.lightbulb_outline_rounded,
                  color: AppTheme.tintAmberText, size: AppDimensions.iconSmall),
              const SizedBox(width: AppSpace.s8),
              Expanded(
                  child: Text(
                'Mẹo thực chiến & Lưu ý quan trọng:',
                style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.tintAmberText,
                    ),
              )),
            ],
          ),
          const SizedBox(height: AppSpace.s8),
          ...tips.map(
            (tip) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('• ',
                      style: Theme.of(context).textTheme.titleSmall!.copyWith(
                          color: AppTheme.tintAmberText,
                          fontWeight: FontWeight.bold)),
                  Expanded(
                    child: Text(
                      tip,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall!
                          .copyWith(color: AppTheme.tintAmberText, height: 1.4),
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
              const Icon(Icons.menu_book_rounded,
                  size: 48, color: AppTheme.onSurfaceVariant),
              const SizedBox(height: AppSpace.s12),
              Text(
                'Mục này tập trung vào phần lý thuyết',
                style: Theme.of(context).textTheme.titleSmall!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppTheme.onSurfaceVariant),
              ),
              const SizedBox(height: 6),
              Text(
                'Hãy chuyển sang mục bài tập tiếp theo hoặc ôn kỹ lý thuyết.',
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall!
                    .copyWith(color: AppTheme.onSurfaceVariant),
              ),
              const SizedBox(height: AppSpace.s16),
              ElevatedButton(
                onPressed: () {
                  if (_activeSubtopicIndex + 1 < _effectiveSubtopics.length) {
                    _onSelectSubtopic(_activeSubtopicIndex + 1);
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.brandPrimary,
                  foregroundColor: AppTheme.surface,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.button)),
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
      padding: EdgeInsets.symmetric(
          horizontal: AppSpace.pagePadding(MediaQuery.sizeOf(context).width),
          vertical: AppSpace.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Step Counter & Header stats
          Wrap(
            spacing: AppSpace.s12,
            runSpacing: AppSpace.s8,
            children: [
              Text(
                'CÂU ${_currentQuestionIndex + 1} / ${questions.length}',
                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.brandPrimary,
                      letterSpacing: 0.5,
                    ),
              ),
              Wrap(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppTheme.successContainer,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'Đúng: $correctCount/${answers.length}',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppTheme.success,
                          ),
                    ),
                  ),
                  const SizedBox(width: AppSpace.s8),
                  InkWell(
                    onTap: () => _showQuestionGridSheet(questions, answers),
                    borderRadius: BorderRadius.circular(4),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryContainer,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: AppTheme.brandPrimaryLight),
                      ),
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Icon(Icons.grid_view_rounded,
                              size: AppDimensions.iconExtraSmall,
                              color: AppTheme.brandPrimary),
                          const SizedBox(width: AppSpace.s4),
                          Text(
                            'Xem tất cả',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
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
          const SizedBox(height: AppSpace.s8),

          // Linear Progress Indicator
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (_currentQuestionIndex + 1) / questions.length,
              minHeight: 5,
              backgroundColor: AppTheme.outlineVariant,
              valueColor:
                  const AlwaysStoppedAnimation<Color>(AppTheme.brandPrimary),
            ),
          ),
          const SizedBox(height: AppSpace.s12),

          // Horizontal Question Jumper (Auto-scrolling)
          _buildQuestionJumper(questions.length, answers),
          const SizedBox(height: 14),

          // Question Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(color: AppTheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.help_outline_rounded,
                        size: AppDimensions.iconExtraSmall,
                        color: AppTheme.onSurfaceVariant),
                    const SizedBox(width: 6),
                    Expanded(
                        child: Text(
                      'Chọn đáp án đúng nhất để hoàn thành câu:',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppTheme.onSurfaceVariant,
                          ),
                    )),
                  ],
                ),
                const SizedBox(height: AppSpace.s12),
                Text(
                  q.questionText,
                  style: Theme.of(context).textTheme.titleMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.brandTextPrimary,
                        height: 1.45,
                      ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // The lesson retains all scoring/answer state; options only render it.
          ...List.generate(
              q.options.length,
              (idx) => GrammarAnswerOption(
                    label: String.fromCharCode(65 + idx),
                    answer: q.options[idx],
                    answered: isAnswered,
                    selected: selectedOpt == idx,
                    correct: q.correctIndex == idx,
                    onTap: () => _onOptionSelected(_currentQuestionIndex, idx),
                  )),

          // Vietnamese Explanation Box
          if (isAnswered) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isCorrect
                    ? AppTheme.successContainer
                    : AppTheme.tintAmberBg,
                borderRadius: BorderRadius.circular(AppRadius.card),
                border: Border.all(
                  color: isCorrect
                      ? const Color(0xFFBBF7D0)
                      : AppTheme.tintAmberBg,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        isCorrect
                            ? Icons.check_circle_outline_rounded
                            : Icons.info_outline_rounded,
                        size: AppDimensions.iconSmall,
                        color: isCorrect
                            ? AppTheme.success
                            : AppTheme.tintAmberText,
                      ),
                      const SizedBox(width: AppSpace.s8),
                      Expanded(
                          child: Text(
                        isCorrect
                            ? 'Chính xác! 👏'
                            : 'Chưa đúng! Giải thích chi tiết:',
                        style: Theme.of(context).textTheme.titleSmall!.copyWith(
                              fontWeight: FontWeight.bold,
                              color: isCorrect
                                  ? AppTheme.success
                                  : AppTheme.tintAmberText,
                            ),
                      )),
                    ],
                  ),
                  const SizedBox(height: AppSpace.s8),
                  Text(
                    q.explanation.isNotEmpty
                        ? q.explanation
                        : 'Đáp án chính xác là: ${q.options[q.correctIndex]}',
                    style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                          color: isCorrect
                              ? AppTheme.success
                              : AppTheme.tintAmberText,
                          height: 1.45,
                        ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpace.s40),
        ],
      ),
    );
  }

  // Mini Question Jumper Bar (Horizontal row of numbers)
  Widget _buildQuestionJumper(int totalQuestions, Map<int, int> answers) {
    return SizedBox(
      height: 48 * MediaQuery.textScalerOf(context).scale(12) / 12,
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
            textColor = AppTheme.surface;
          } else if (isAnswered) {
            if (isCorrect) {
              bgColor = AppTheme.successContainer;
              borderColor = AppTheme.successContainer;
              textColor = AppTheme.success;
            } else {
              bgColor = AppTheme.errorContainer;
              borderColor = AppTheme.errorContainer;
              textColor = AppTheme.error;
            }
          } else {
            bgColor = AppTheme.background;
            borderColor = AppTheme.outlineVariant;
            textColor = AppTheme.onSurfaceVariant;
          }

          return InkWell(
            onTap: () {
              setState(() => _currentQuestionIndex = index);
              _scrollToActiveQuestion(index);
            },
            borderRadius: BorderRadius.circular(4),
            child: Container(
              width: 48 * MediaQuery.textScalerOf(context).scale(12) / 12,
              height: 48 * MediaQuery.textScalerOf(context).scale(12) / 12,
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(4),
                border:
                    Border.all(color: borderColor, width: isCurrent ? 1.5 : 1),
              ),
              child: Center(
                child: Text(
                  '${index + 1}',
                  style: Theme.of(context).textTheme.bodySmall!.copyWith(
                        fontWeight:
                            isCurrent ? FontWeight.bold : FontWeight.w600,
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
  void _showQuestionGridSheet(
      List<GrammarQuestion> questions, Map<int, int> answers) {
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
            color: AppTheme.surface,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(16),
              topRight: Radius.circular(16),
            ),
          ),
          padding: EdgeInsets.symmetric(
              horizontal:
                  AppSpace.pagePadding(MediaQuery.sizeOf(context).width),
              vertical: AppSpace.s16),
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
                    color: AppTheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Wrap(
                runSpacing: AppSpace.s8,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Text(
                    'Danh sách câu hỏi (${questions.length} câu)',
                    style: Theme.of(context).textTheme.titleMedium!.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppTheme.brandTextPrimary,
                        ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded,
                        size: AppDimensions.iconSmall,
                        color: AppTheme.onSurfaceVariant),
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 48, minHeight: 48),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Legend
              Wrap(
                spacing: 12,
                runSpacing: 6,
                children: [
                  _buildLegendItem(
                      AppTheme.successContainer, AppTheme.success, 'Đúng'),
                  _buildLegendItem(
                      AppTheme.errorContainer, AppTheme.error, 'Sai'),
                  _buildLegendItem(
                      AppTheme.brandPrimary, AppTheme.surface, 'Đang làm'),
                  _buildLegendItem(AppTheme.background,
                      AppTheme.onSurfaceVariant, 'Chưa làm'),
                ],
              ),
              const SizedBox(height: AppSpace.s12),
              const Divider(height: 1, color: AppTheme.outlineVariant),
              const SizedBox(height: AppSpace.s12),
              // Grid
              Expanded(
                child: GridView.builder(
                  itemCount: questions.length,
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: AppDimensions.touchTarget * 2,
                    mainAxisExtent: AppDimensions.touchTarget +
                        MediaQuery.textScalerOf(context).scale(12),
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                  ),
                  itemBuilder: (context, idx) {
                    final bool isCurrent = idx == _currentQuestionIndex;
                    final bool isAnswered = answers.containsKey(idx);
                    final bool isCorrect = isAnswered &&
                        answers[idx] == questions[idx].correctIndex;

                    Color bg;
                    Color border;
                    Color text;

                    if (isCurrent) {
                      bg = AppTheme.brandPrimary;
                      border = AppTheme.brandPrimary;
                      text = AppTheme.surface;
                    } else if (isAnswered) {
                      if (isCorrect) {
                        bg = AppTheme.successContainer;
                        border = AppTheme.successContainer;
                        text = AppTheme.success;
                      } else {
                        bg = AppTheme.errorContainer;
                        border = AppTheme.errorContainer;
                        text = AppTheme.error;
                      }
                    } else {
                      bg = AppTheme.background;
                      border = AppTheme.outlineVariant;
                      text = AppTheme.onSurfaceVariant;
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
                          border: Border.all(
                              color: border, width: isCurrent ? 1.5 : 1),
                        ),
                        child: Center(
                          child: Text(
                            '${idx + 1}',
                            style:
                                Theme.of(context).textTheme.bodySmall!.copyWith(
                                      fontWeight: isCurrent
                                          ? FontWeight.bold
                                          : FontWeight.w600,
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
    return Wrap(
      runSpacing: AppSpace.s8,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(color: AppTheme.outlineVariant, width: 0.5),
          ),
        ),
        const SizedBox(width: AppSpace.s4),
        Text(
          label,
          style: Theme.of(context)
              .textTheme
              .labelMedium!
              .copyWith(color: textColor, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }

  // Bottom Navigation Bar
  Widget _buildBottomBar(GrammarSubTopic? currentSub) {
    if (currentSub == null) return const SizedBox.shrink();
    final questions = currentSub.questions;
    final hasNext = _currentQuestionIndex + 1 < questions.length;
    final hasPrev = _currentQuestionIndex > 0;
    final hasNextSubtopic =
        _activeSubtopicIndex + 1 < _effectiveSubtopics.length;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.symmetric(
            horizontal: AppSpace.pagePadding(MediaQuery.sizeOf(context).width),
            vertical: AppSpace.s12),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_tabController.index == 1 && hasPrev)
                TextButton.icon(
                  onPressed: () {
                    setState(() => _currentQuestionIndex--);
                    _scrollToActiveQuestion(_currentQuestionIndex);
                  },
                  icon: const Icon(Icons.arrow_back_rounded),
                  label: const Text('Câu trước'),
                ),
              CustomButton(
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
                label: _tabController.index == 0
                    ? 'Luyện tập (${questions.length} câu)'
                    : hasNext
                        ? 'Câu tiếp theo'
                        : hasNextSubtopic
                            ? 'Mục tiếp theo'
                            : _isLessonCompleted
                                ? 'Về Trang Chủ'
                                : 'Hoàn thành bài học',
              ),
            ]),
      ),
    );
  }
}
