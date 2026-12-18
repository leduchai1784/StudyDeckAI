import '../../../shared/responsive/responsive_builder.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../services/roadmap_progress_service.dart';
import '../../../services/assessment_service.dart';
import '../../../services/cloud_learning_catalog.dart';
import '../../../core/network/supabase_service.dart';
import '../data/grammar_lessons_repository.dart';
import '../models/grammar_lesson_model.dart';
import '../widgets/grammar_answer_option.dart';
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
  final Map<String, String> _submissionKeys = {};
  final Map<String, String> _attemptIds = {};
  final Map<String, Map<String, dynamic>> _serverReviews = {};
  final _submitted = <String>{};
  bool _recording = false;
  bool _submitting = false;
  String? _submissionError;
  AssessmentService? _assessment;

  bool _reviewed(String subtopicId) =>
      !CloudLearningCatalog.enabled || _serverReviews.containsKey(subtopicId);

  GrammarQuestion _reviewQuestion(GrammarQuestion question) {
    final review = _serverReviews[_currentSubtopic?.id];
    final key = (review?['questions'] as Map?)?[question.id];
    if (key is! Map) return question;
    final index = int.tryParse(key['answer'].toString());
    if (index == null || index < 0 || index >= question.options.length) {
      return question;
    }
    return GrammarQuestion(
        id: question.id,
        questionText: question.questionText,
        options: question.options,
        correctIndex: index,
        explanation: key['explanation'] as String? ?? '');
  }

  Future<void> _submitSubtopic() async {
    final sub = _currentSubtopic;
    final lesson = _lesson;
    if (sub == null || lesson == null || _submitting || _reviewed(sub.id)) {
      return;
    }
    final answers = Map<int, int>.from(_currentAnswers);
    if (answers.length != sub.questions.length) {
      return;
    }
    setState(() {
      _submitting = true;
      _submissionError = null;
    });
    try {
      final service =
          _assessment ??= AssessmentService(SupabaseService.instance.client);
      final key =
          _submissionKeys.putIfAbsent(sub.id, AssessmentService.submissionKey);
      final attempt = _attemptIds[sub.id] ??
          await service.beginAttempt('grammar', lesson.id, key, unitId: sub.id);
      _attemptIds[sub.id] = attempt;
      // A failed review fetch must not submit the same attempt again.
      if (!_submitted.contains(sub.id)) {
        await service.submitAnswers(attempt, {
          for (final entry in answers.entries)
            sub.questions[entry.key].id: entry.value.toString(),
        });
        _submitted.add(sub.id);
      }
      final review = await service.getReview(attempt);
      final reviewed = review['questions'] as Map;
      for (final question in sub.questions) {
        final item = reviewed[question.id];
        final index =
            item is Map ? int.tryParse(item['answer'].toString()) : null;
        if (index == null || index < 0 || index >= question.options.length) {
          throw const FormatException('Invalid grammar review');
        }
      }
      if (!mounted) return;
      setState(() {
        _serverReviews[sub.id] = review;
        _currentQuestionIndex = 0;
      });
      _scrollToActiveQuestion(0);
      _checkTotalLessonCompletion();
    } catch (_) {
      if (mounted) {
        setState(() => _submissionError =
            'Chưa thể xác nhận kết quả. Đáp án đã chọn được giữ lại; vui lòng thử lại.');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  bool _isLessonCompleted = false;
  bool _isLoading = true;
  bool _loadError = false;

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
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _loadError = false;
    });
    try {
      final repoLesson = await GrammarLessonsRepository.instance
          .getLessonById(widget.lessonId)
          .timeout(const Duration(seconds: 20));

      if (mounted) {
        setState(() {
          _lesson = repoLesson;
          _isLoading = false;
          _activeSubtopicIndex = widget.initialSubtopicIndex;
          _currentQuestionIndex = 0;
        });
        _checkInitialCompletion();

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_subtopicScrollController.hasClients &&
              _activeSubtopicIndex > 0) {
            _subtopicScrollController.animateTo(
              (_activeSubtopicIndex * 120.0).clamp(
                  0.0, _subtopicScrollController.position.maxScrollExtent),
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOut,
            );
          }
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadError = true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _checkInitialCompletion() async {
    // Retain local history, but do not present it as server-verified completion.
    if (CloudLearningCatalog.enabled) return;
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
    if (_submitting) return;
    if (index == _activeSubtopicIndex) return;
    setState(() {
      _submissionError = null;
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
    if (sub == null ||
        (!CloudLearningCatalog.enabled &&
            !sub.questions[qIndex].hasAnswerKey)) {
      return;
    }
    final answers = _subtopicAnswers.putIfAbsent(sub.id, () => {});
    if (_submitting ||
        _serverReviews.containsKey(sub.id) ||
        _attemptIds.containsKey(sub.id)) {
      return;
    }
    if (!CloudLearningCatalog.enabled && answers.containsKey(qIndex)) return;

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
      if (answers != null && _reviewed(sub.id)) {
        totalAnswered += answers.length;
      }
    }

    if (totalQuestions > 0 && totalAnswered >= totalQuestions) {
      _completeLesson();
    }
  }

  Future<void> _completeLesson() async {
    if (_lesson == null || _isLessonCompleted || _recording) return;
    _recording = true;
    try {
      await _roadmapService.recordLessonCompleted(
        _lesson!.id,
        durationMinutes: _lesson!.durationMinutes,
        lessonTitle: _lesson!.title,
        countForDailyGoal: _lesson!.id != 'sample_a2_comparatives',
      );
    } finally {
      _recording = false;
    }
    if (mounted) {
      setState(() => _isLessonCompleted = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(Icons.check_circle_rounded,
                  color: AppColors.of(context).surface,
                  size: AppDimensions.iconSmall),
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
    if (_loadError) {
      return LearningPage(
          title: 'Bài học ngữ pháp',
          showBackButton: true,
          children: [
            LearningStatePanel(
                kind: LearningStateKind.error,
                onRetry: () {
                  GrammarLessonsRepository.instance.clearCache();
                  _loadLesson();
                }),
          ]);
    }
    if (_isLoading) {
      return Scaffold(
        backgroundColor: AppColors.backgroundOf(context),
        appBar: AppBar(
          backgroundColor: AppColors.of(context).surface,
          elevation: 0,
          leading: const AppBackButton(),
          title: Text(
            'Bài học ngữ pháp',
            style: Theme.of(context).textTheme.titleMedium!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.of(context).onSurface,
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
        backgroundColor: AppColors.backgroundOf(context),
        appBar: AppBar(
          backgroundColor: AppColors.of(context).surface,
          elevation: 0,
          leading: const AppBackButton(),
          title: Text(
            'Bài học ngữ pháp',
            style: Theme.of(context).textTheme.titleMedium!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.of(context).onSurface,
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
      backgroundColor: AppColors.backgroundOf(context),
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
            color: AppColors.of(context).surface,
            child: _buildSubtopicSelector(),
          ),
          Divider(
              height: 1,
              thickness: 1,
              color: AppColors.of(context).outlineVariant),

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
            bgColor = AppColors.of(context).primary;
            borderColor = AppColors.of(context).primary;
            textColor = AppColors.of(context).surface;
          } else if (isReview) {
            bgColor = AppTheme.tintAmberBg;
            borderColor = AppTheme.tintAmberBg;
            textColor = AppTheme.tintAmberText;
          } else {
            bgColor = AppColors.backgroundOf(context);
            borderColor = AppColors.of(context).outlineVariant;
            textColor = AppColors.of(context).onSurfaceVariant;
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
                          ? AppColors.of(context).surface
                          : AppTheme.tintAmberText,
                    ),
                    const SizedBox(width: AppSpace.s4),
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppColors.of(context)
                                .surface
                                .withValues(alpha: 0.2)
                            : AppColors.of(context).outlineVariant,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '${index + 1}',
                        style:
                            Theme.of(context).textTheme.labelMedium!.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: isSelected
                                      ? AppColors.of(context).surface
                                      : AppColors.of(context).onSurface,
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
                  color: AppColors.of(context).onSurface,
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
                  Icon(Icons.workspace_premium_rounded,
                      color: AppColors.of(context).primary,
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
            child: ElevatedButton(
              onPressed: () {
                _tabController.animateTo(1);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.of(context).primary,
                foregroundColor: AppColors.of(context).surface,
                padding: const EdgeInsets.symmetric(vertical: 13),
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.button)),
                textStyle: Theme.of(context).textTheme.titleSmall!.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              child: Text(
                  'Làm bài tập mục này (${subtopic.questions.length} câu)'),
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
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.of(context).primary, width: 1.5),
      ),
      child: Text(
        content,
        style: Theme.of(context).textTheme.bodyMedium!.copyWith(
              color: AppColors.of(context).onSurface,
              height: 1.5,
            ),
      ),
    );
  }

  Widget _buildTheoryTableCard(GrammarTheoryTable table) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.of(context).primary, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.backgroundOf(context),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(12),
                topRight: Radius.circular(12),
              ),
              border: Border(
                  bottom:
                      BorderSide(color: AppColors.of(context).outlineVariant)),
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
              headingRowColor: WidgetStateProperty.all(
                  AppColors.of(context).primaryContainer),
              headingTextStyle:
                  Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).primary,
                      ),
              dataTextStyle: Theme.of(context).textTheme.bodySmall!.copyWith(
                    color: AppColors.of(context).onSurface,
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
                    rIdx.isEven
                        ? AppColors.of(context).surface
                        : AppColors.backgroundOf(context),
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
                                          ? AppColors.of(context).onSurface
                                          : AppColors.of(context).onSurface,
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
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.of(context).primary, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: rows.map((r) {
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.backgroundOf(context),
              borderRadius: BorderRadius.circular(8),
              border:
                  Border.all(color: AppColors.of(context).primary, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.title,
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).onSurface,
                      ),
                ),
                if (r.usage.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.s4),
                  Text(
                    r.usage,
                    style: Theme.of(context).textTheme.bodySmall!.copyWith(
                        color: AppColors.of(context).onSurfaceVariant),
                  ),
                ],
                if (r.formula.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.of(context).primaryContainer,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'Công thức: ${r.formula}',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.of(context).primary,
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
      return SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(children: [
          const Icon(Icons.menu_book_rounded, size: 48),
          const SizedBox(height: AppSpace.s12),
          const Text('Mục này tập trung vào phần lý thuyết',
              textAlign: TextAlign.center),
          TextButton(
              onPressed: () => _tabController.animateTo(0),
              child: const Text('Ôn lại lý thuyết')),
        ]),
      );
    }

    final questions = subtopic.questions;
    if (_currentQuestionIndex >= questions.length) {
      _currentQuestionIndex = questions.length - 1;
    }

    final q = _reviewQuestion(questions[_currentQuestionIndex]);
    final answers = _currentAnswers;
    final selectedOpt = answers[_currentQuestionIndex];
    final isAnswered =
        q.hasAnswerKey && selectedOpt != null && _reviewed(subtopic.id);
    final isCorrect = isAnswered && selectedOpt == q.correctIndex;

    int correctCount = 0;
    answers.forEach((qIdx, optIdx) {
      if (_reviewed(subtopic.id) &&
          qIdx < questions.length &&
          optIdx == _reviewQuestion(questions[qIdx]).correctIndex) {
        correctCount++;
      }
    });

    return SingleChildScrollView(
      key: ValueKey(
          (subtopic.id, _currentQuestionIndex, _reviewed(subtopic.id))),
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
                      color: AppColors.of(context).primary,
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
                      _reviewed(subtopic.id)
                          ? 'Đúng: $correctCount/${answers.length}'
                          : 'Đã chọn: ${answers.length}/${questions.length}',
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
                        color: AppColors.of(context).primaryContainer,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                            color: AppColors.of(context).primaryContainer),
                      ),
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Icon(Icons.grid_view_rounded,
                              size: AppDimensions.iconExtraSmall,
                              color: AppColors.of(context).primary),
                          const SizedBox(width: AppSpace.s4),
                          Text(
                            'Xem tất cả',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.of(context).primary,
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
              backgroundColor: AppColors.of(context).outlineVariant,
              valueColor:
                  AlwaysStoppedAnimation<Color>(AppColors.of(context).primary),
            ),
          ),
          const SizedBox(height: AppSpace.s12),

          // Horizontal Question Jumper (Auto-scrolling)
          if (CloudLearningCatalog.enabled && !_reviewed(subtopic.id)) ...[
            Text('Nộp đủ câu trong mục để xem đáp án và giải thích.',
                style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: AppSpace.s8),
            if (_submissionError != null)
              Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpace.s8),
                  child: Text(_submissionError!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error))),
            const SizedBox(height: AppSpace.s12),
          ],
          _buildQuestionJumper(questions.length, answers),
          const SizedBox(height: 14),

          // Question Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.of(context).surface,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border:
                  Border.all(color: AppColors.of(context).primary, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.help_outline_rounded,
                        size: AppDimensions.iconExtraSmall,
                        color: AppColors.of(context).onSurfaceVariant),
                    const SizedBox(width: 6),
                    Expanded(
                        child: Text(
                      'Chọn đáp án đúng nhất để hoàn thành câu:',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppColors.of(context).onSurfaceVariant,
                          ),
                    )),
                  ],
                ),
                const SizedBox(height: AppSpace.s12),
                Text(
                  q.questionText,
                  style: Theme.of(context).textTheme.titleMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).onSurface,
                        height: 1.45,
                      ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          if (!CloudLearningCatalog.enabled && !q.hasAnswerKey)
            const Text('Cần kết nối với kho bài học để kiểm tra câu này.'),
          // The lesson retains all scoring/answer state; options only render it.
          ...List.generate(
              q.options.length,
              (idx) => GrammarAnswerOption(
                    label: String.fromCharCode(65 + idx),
                    answer: q.options[idx],
                    answered: isAnswered,
                    selected: selectedOpt == idx,
                    correct: isAnswered && q.correctIndex == idx,
                    onTap: _submitting ||
                            _attemptIds.containsKey(subtopic.id) ||
                            (!CloudLearningCatalog.enabled && !q.hasAnswerKey)
                        ? null
                        : () => _onOptionSelected(_currentQuestionIndex, idx),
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
          final bool isAnswered = answers.containsKey(index) &&
              _reviewed(_currentSubtopic?.id ?? '');
          final questions = _currentSubtopic?.questions;
          final bool isCorrect = isAnswered &&
              questions != null &&
              index < questions.length &&
              answers[index] == _reviewQuestion(questions[index]).correctIndex;

          Color bgColor;
          Color borderColor;
          Color textColor;

          if (isCurrent) {
            bgColor = AppColors.of(context).primary;
            borderColor = AppColors.of(context).primary;
            textColor = AppColors.of(context).surface;
          } else if (isAnswered) {
            if (isCorrect) {
              bgColor = AppTheme.successContainer;
              borderColor = AppTheme.successContainer;
              textColor = AppTheme.success;
            } else {
              bgColor = AppColors.of(context).errorContainer;
              borderColor = AppColors.of(context).errorContainer;
              textColor = AppColors.of(context).error;
            }
          } else {
            bgColor = AppColors.backgroundOf(context);
            borderColor = AppColors.of(context).outlineVariant;
            textColor = AppColors.of(context).onSurfaceVariant;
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
          decoration: BoxDecoration(
            color: AppColors.of(context).surface,
            borderRadius: const BorderRadius.only(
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
                    color: AppColors.of(context).outlineVariant,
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
                          color: AppColors.of(context).onSurface,
                        ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: Icon(Icons.close_rounded,
                        size: AppDimensions.iconSmall,
                        color: AppColors.of(context).onSurfaceVariant),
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
                  _buildLegendItem(AppColors.of(context).errorContainer,
                      AppColors.of(context).error, 'Sai'),
                  _buildLegendItem(AppColors.of(context).primary,
                      AppColors.of(context).surface, 'Đang làm'),
                  _buildLegendItem(AppColors.backgroundOf(context),
                      AppColors.of(context).onSurfaceVariant, 'Chưa làm'),
                ],
              ),
              const SizedBox(height: AppSpace.s12),
              Divider(height: 1, color: AppColors.of(context).outlineVariant),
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
                    final bool isAnswered = answers.containsKey(idx) &&
                        _reviewed(_currentSubtopic?.id ?? '');
                    final bool isCorrect = isAnswered &&
                        answers[idx] ==
                            _reviewQuestion(questions[idx]).correctIndex;

                    Color bg;
                    Color border;
                    Color text;

                    if (isCurrent) {
                      bg = AppColors.of(context).primary;
                      border = AppColors.of(context).primary;
                      text = AppColors.of(context).surface;
                    } else if (isAnswered) {
                      if (isCorrect) {
                        bg = AppTheme.successContainer;
                        border = AppTheme.successContainer;
                        text = AppTheme.success;
                      } else {
                        bg = AppColors.of(context).errorContainer;
                        border = AppColors.of(context).errorContainer;
                        text = AppColors.of(context).error;
                      }
                    } else {
                      bg = AppColors.backgroundOf(context);
                      border = AppColors.of(context).outlineVariant;
                      text = AppColors.of(context).onSurfaceVariant;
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
            border: Border.all(
                color: AppColors.of(context).outlineVariant, width: 0.5),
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

  void _showResults(GrammarSubTopic sub) {
    final wrong = <GrammarQuestion>[];
    for (final (i, question) in sub.questions.indexed) {
      final reviewed = _reviewQuestion(question);
      if (!reviewed.hasAnswerKey) return;
      if (_currentAnswers[i] != reviewed.correctIndex) wrong.add(reviewed);
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      // Keep the reviewed answer behind the sheet out of sight during retry.
      barrierColor: AppColors.of(context).primary,
      useSafeArea: true,
      builder: (context) => _GrammarResults(
        total: sub.questions.length,
        wrong: wrong,
        onReturn: () {
          Navigator.pop(context);
          _tabController.animateTo(0);
        },
        onNext: _activeSubtopicIndex + 1 < _effectiveSubtopics.length
            ? () {
                Navigator.pop(context);
                _onSelectSubtopic(_activeSubtopicIndex + 1);
                _tabController.animateTo(0);
              }
            : null,
      ),
    );
  }

  Widget _buildBottomBar(GrammarSubTopic? sub) {
    if (sub == null) return const SizedBox.shrink();
    final questions = sub.questions;
    final theory = _tabController.index == 0;
    final answers = _currentAnswers;
    int missing = 0;
    while (missing < questions.length && answers.containsKey(missing)) {
      missing++;
    }
    final finished = missing == questions.length;
    final reviewed = _reviewed(sub.id);
    final last = _currentQuestionIndex + 1 == questions.length;
    void go(int index) {
      setState(() => _currentQuestionIndex = index);
      _scrollToActiveQuestion(index);
    }

    String label;
    VoidCallback? action;
    if (questions.isEmpty) {
      if (_activeSubtopicIndex + 1 < _effectiveSubtopics.length) {
        label = 'Mục tiếp theo';
        action = () {
          _onSelectSubtopic(_activeSubtopicIndex + 1);
          _tabController.animateTo(0);
        };
      } else {
        label = 'Về danh sách bài';
        action = () => context.pop();
      }
    } else if (theory) {
      label = 'Luyện tập (${questions.length} câu)';
      action = () => _tabController.animateTo(1);
    } else if (!reviewed && finished) {
      label = _submitting
          ? 'Đang kiểm tra…'
          : _attemptIds.containsKey(sub.id)
              ? 'Thử lại'
              : 'Nộp bài để kiểm tra';
      action = _submitSubtopic;
    } else if (!last) {
      label = 'Câu tiếp theo';
      action = () => go(_currentQuestionIndex + 1);
    } else if (!finished) {
      label = 'Câu chưa làm (${missing + 1})';
      if (missing != _currentQuestionIndex) action = () => go(missing);
    } else {
      label = 'Xem kết quả';
      action = () => _showResults(sub);
    }

    return SafeArea(
        child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(children: [
        if (!theory && _currentQuestionIndex > 0)
          IconButton(
              tooltip: 'Câu trước',
              onPressed:
                  _submitting ? null : () => go(_currentQuestionIndex - 1),
              icon: const Icon(AppIcons.back)),
        Expanded(
            child: FilledButton(
                onPressed: _submitting ? null : action,
                child: Text(label, textAlign: TextAlign.center))),
      ]),
    ));
  }
}

// Practice uses released keys only. The original answers and progress stay
// outside the sheet and are never mutated by a retry.
class _GrammarResults extends StatefulWidget {
  const _GrammarResults(
      {required this.total,
      required this.wrong,
      required this.onReturn,
      required this.onNext});
  final int total;
  final List<GrammarQuestion> wrong;
  final VoidCallback onReturn;
  final VoidCallback? onNext;

  @override
  State<_GrammarResults> createState() => _GrammarResultsState();
}

class _GrammarResultsState extends State<_GrammarResults> {
  int? index;
  int? choice;
  bool checked = false;

  void move(int? next) => setState(() {
        index = next;
        choice = null;
        checked = false;
      });

  @override
  Widget build(BuildContext context) {
    final i = index;
    final q = i == null ? null : widget.wrong[i];
    final last = i == widget.wrong.length - 1;
    return SafeArea(
        child: SingleChildScrollView(
      key: ValueKey(i),
      padding: const EdgeInsets.all(20),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (q == null) ...[
              Text('Kết quả của mục',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              Text(
                  'Đúng ${widget.total - widget.wrong.length}/${widget.total} câu',
                  style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 20),
              if (widget.wrong.isNotEmpty)
                FilledButton(
                    onPressed: () => move(0),
                    child: const Text('Làm lại câu sai')),
              if (widget.onNext != null)
                OutlinedButton(
                    onPressed: widget.onNext,
                    child: const Text('Mục tiếp theo')),
              TextButton(
                  onPressed: widget.onReturn, child: const Text('Về bài học')),
            ] else ...[
              Text('Ôn câu sai · ${i! + 1}/${widget.wrong.length}',
                  style: Theme.of(context).textTheme.titleLarge),
              const Text('Luyện lại không thay đổi kết quả đã ghi nhận.'),
              const SizedBox(height: 16),
              Text(q.questionText,
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              for (final (j, option) in q.options.indexed)
                GrammarAnswerOption(
                    label: String.fromCharCode(65 + j),
                    answer: option,
                    answered: checked,
                    selected: choice == j,
                    correct: checked && q.correctIndex == j,
                    onTap: () => setState(() => choice = j)),
              if (checked) ...[
                Text(choice == q.correctIndex ? 'Chính xác!' : 'Chưa đúng!',
                    style: Theme.of(context).textTheme.titleMedium),
                Text('Đáp án: ${q.options[q.correctIndex]}'),
                if (q.explanation.isNotEmpty) Text(q.explanation),
              ],
              FilledButton(
                  onPressed: choice == null
                      ? null
                      : checked
                          ? () => move(last ? null : i + 1)
                          : () => setState(() => checked = true),
                  child: Text(!checked
                      ? 'Kiểm tra'
                      : last
                          ? 'Về kết quả'
                          : 'Câu tiếp theo')),
            ],
          ]),
    ));
  }
}
