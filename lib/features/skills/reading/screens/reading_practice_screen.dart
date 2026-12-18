import '../../../../shared/responsive/responsive_builder.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/theme.dart';
import '../models/reading_test_model.dart';
import '../models/reading_result_model.dart';
import '../services/reading_progress_service.dart';
import '../widgets/reading_passage_view.dart';
import '../widgets/reading_question_item.dart';
import '../widgets/reading_matrix_jump_modal.dart';
import '../../../../shared/widgets/app_back_button.dart';

class ReadingPracticeScreen extends StatefulWidget {
  final ReadingTest test;

  const ReadingPracticeScreen({super.key, required this.test});

  @override
  State<ReadingPracticeScreen> createState() => _ReadingPracticeScreenState();
}

class _ReadingPracticeScreenState extends State<ReadingPracticeScreen>
    with SingleTickerProviderStateMixin {
  final ReadingProgressService _progressService = ReadingProgressService();

  late TabController _tabController;
  int _currentPartIndex = 0; // 0: Passage 1, 1: Passage 2, 2: Passage 3
  double _fontSize = 15.0;
  final Map<int, String> _userAnswers = {};

  Timer? _timer;
  late int _remainingSeconds;
  late int _elapsedSeconds;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _remainingSeconds = widget.test.durationMinutes * 60;
    _elapsedSeconds = 0;
    _startTimer();
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() {
        _elapsedSeconds++;
        if (_remainingSeconds > 0) {
          _remainingSeconds--;
        }
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _tabController.dispose();
    super.dispose();
  }

  String _formatTime(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  void _openMatrixJumpModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ReadingMatrixJumpModal(
        totalQuestions: widget.test.totalQuestions,
        answers: _userAnswers,
        currentQuestionNumber: _getCurrentFirstQuestionNumber(),
        onSelectQuestion: (qNum) {
          _jumpToQuestion(qNum);
        },
        onSubmit: _confirmSubmit,
      ),
    );
  }

  int _getCurrentFirstQuestionNumber() {
    final currentPassage = widget.test.passages[_currentPartIndex];
    final qs = currentPassage.getAllQuestions();
    return qs.isNotEmpty ? qs.first.number : 1;
  }

  void _jumpToQuestion(int qNum) {
    // Find which passage contains this question
    for (int i = 0; i < widget.test.passages.length; i++) {
      final p = widget.test.passages[i];
      for (final q in p.getAllQuestions()) {
        if (q.number == qNum) {
          setState(() {
            _currentPartIndex = i;
          });
          // Switch tab to questions
          _tabController.animateTo(1);
          return;
        }
      }
    }
  }

  void _confirmSubmit() {
    final allQuestions = widget.test.getAllQuestions();
    int unansweredCount = 0;
    for (final q in allQuestions) {
      if ((_userAnswers[q.number] ?? '').trim().isEmpty) {
        unansweredCount++;
      }
    }

    if (unansweredCount > 0) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Wrap(
            runSpacing: AppSpace.s8,
            children: [
              const Icon(Icons.warning_amber_rounded,
                  color: Color(0xFFF59E0B), size: AppDimensions.iconMedium),
              const SizedBox(width: AppSpace.s8),
              Text('Chưa làm hết câu hỏi',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium!
                      .copyWith(fontWeight: FontWeight.bold)),
            ],
          ),
          content: Text(
            'Bạn vẫn còn $unansweredCount / ${widget.test.totalQuestions} câu chưa điền đáp án. Bạn có chắc chắn muốn nộp bài thi không?',
            style: Theme.of(context)
                .textTheme
                .bodyMedium!
                .copyWith(color: AppColors.of(context).onSurfaceVariant),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                _openMatrixJumpModal();
              },
              child: Text('Xem lại câu trống',
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      color: AppColors.of(context).primary,
                      fontWeight: FontWeight.bold)),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                _processSubmission();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEF4444),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.button)),
              ),
              child: const Text('Vẫn nộp bài'),
            ),
          ],
        ),
      );
    } else {
      _processSubmission();
    }
  }

  Future<void> _processSubmission() async {
    _timer?.cancel();

    final allQuestions = widget.test.getAllQuestions();
    int correctCount = 0;

    for (final q in allQuestions) {
      final userAns = _userAnswers[q.number] ?? '';
      if (q.isAnswerCorrect(userAns)) {
        correctCount++;
      }
    }

    final bandScore = widget.test.bookSeries == 'StudyDeck'
        ? 0.0
        : ReadingTestResult.calculateBandScore(correctCount);

    final result = ReadingTestResult(
      testId: widget.test.id,
      testTitle: widget.test.title,
      completedAt: DateTime.now(),
      durationSeconds: _elapsedSeconds,
      correctCount: correctCount,
      totalQuestions: widget.test.totalQuestions,
      bandScore: bandScore,
      userAnswers: _userAnswers,
    );

    await _progressService.saveTestResult(result);

    if (mounted) {
      context.pushReplacement(
        '/reading/result',
        extra: {
          'test': widget.test,
          'result': result,
        },
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentPassage = widget.test.passages[_currentPartIndex];
    final passageQuestions = currentPassage.getAllQuestions();
    final firstQ =
        passageQuestions.isNotEmpty ? passageQuestions.first.number : 1;
    final lastQ =
        passageQuestions.isNotEmpty ? passageQuestions.last.number : 13;

    int answeredCount = 0;
    for (int i = 1; i <= widget.test.totalQuestions; i++) {
      if ((_userAnswers[i] ?? '').trim().isNotEmpty) {
        answeredCount++;
      }
    }

    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0.5,
        leading: AppBackButton(
          onPressed: () {
            showDialog(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text('Thoát bài thi?',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium!
                        .copyWith(fontWeight: FontWeight.bold)),
                content: const Text(
                    'Tiến độ làm bài của bài thi hiện tại sẽ không được lưu nếu bạn thoát bây giờ.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Ở lại')),
                  TextButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      Navigator.pop(context);
                    },
                    child: Text('Thoát',
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium!
                            .copyWith(color: AppColors.of(ctx).error)),
                  ),
                ],
              ),
            );
          },
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.test.title,
              style: Theme.of(context).textTheme.titleMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurface,
                  ),
            ),
            Wrap(
              runSpacing: AppSpace.s8,
              children: [
                Icon(Icons.timer_outlined,
                    size: AppDimensions.iconExtraSmall,
                    color: AppColors.of(context).primary),
                const SizedBox(width: AppSpace.s4),
                Text(
                  _formatTime(_remainingSeconds),
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).primary,
                      ),
                ),
                const SizedBox(width: AppSpace.s8),
                Text(
                  '• Đã làm: $answeredCount/${widget.test.totalQuestions}',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall!
                      .copyWith(color: AppColors.of(context).onSurfaceVariant),
                ),
              ],
            ),
          ],
        ),
        actions: [
          // Matrix Jump icon button
          IconButton(
            tooltip: 'Xem danh sách câu hỏi',
            constraints: const BoxConstraints.tightFor(
              width: AppDimensions.touchTarget,
              height: AppDimensions.touchTarget,
            ),
            icon: Icon(Icons.grid_view_rounded,
                color: AppColors.of(context).primary,
                size: AppDimensions.iconMedium),
            onPressed: _openMatrixJumpModal,
          ),
          // Submit Button
          Padding(
            padding: const EdgeInsets.only(right: 12, top: 8, bottom: 8),
            child: ElevatedButton(
              onPressed: _confirmSubmit,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.of(context).primary,
                foregroundColor: AppColors.of(context).onPrimary,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.button)),
              ),
              child: Text('Nộp bài',
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall!
                      .copyWith(fontWeight: FontWeight.bold)),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(84),
          child: Column(
            children: [
              // 1. Passage Selector (Part 1, Part 2, Part 3)
              Container(
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: AppColors.of(context).surfaceContainerHighest,
                  border: Border(
                      bottom: BorderSide(
                          color: AppColors.of(context).outlineVariant)),
                ),
                child: Row(
                  children: List.generate(widget.test.passages.length, (idx) {
                    final isCurrent = idx == _currentPartIndex;
                    return Expanded(
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            _currentPartIndex = idx;
                          });
                        },
                        child: Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: isCurrent
                                    ? AppColors.of(context).primary
                                    : Colors.transparent,
                                width: 2.5,
                              ),
                            ),
                          ),
                          child: Text(
                            'Part ${idx + 1}',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium!
                                .copyWith(
                                  fontWeight: isCurrent
                                      ? FontWeight.bold
                                      : FontWeight.w500,
                                  color: isCurrent
                                      ? AppColors.of(context).primary
                                      : AppColors.of(context).onSurfaceVariant,
                                ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),

              // 2. Dual Tab (Bài đọc vs Câu hỏi)
              TabBar(
                controller: _tabController,
                indicatorColor: AppColors.of(context).primary,
                indicatorWeight: 2.5,
                labelColor: AppColors.of(context).primary,
                unselectedLabelColor: AppColors.of(context).onSurfaceVariant,
                labelStyle: Theme.of(context).textTheme.titleSmall!.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                tabs: [
                  const Tab(
                    child: Wrap(
                      runSpacing: AppSpace.s8,
                      alignment: WrapAlignment.center,
                      children: [
                        Icon(Icons.article_outlined,
                            size: AppDimensions.iconExtraSmall),
                        SizedBox(width: 6),
                        Text('Bài Đọc (Passage)'),
                      ],
                    ),
                  ),
                  Tab(
                    child: Wrap(
                      runSpacing: AppSpace.s8,
                      alignment: WrapAlignment.center,
                      children: [
                        const Icon(Icons.help_outline_rounded,
                            size: AppDimensions.iconExtraSmall),
                        const SizedBox(width: 6),
                        Text('Câu Hỏi (Q$firstQ - Q$lastQ)'),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      body: ResponsiveContent(
          reading: true,
          child: TabBarView(
            controller: _tabController,
            children: [
              // TAB 1: PASSAGE VIEW
              ReadingPassageView(
                passage: currentPassage,
                fontSize: _fontSize,
                onZoomIn: () {
                  if (_fontSize < 22) setState(() => _fontSize += 1);
                },
                onZoomOut: () {
                  if (_fontSize > 12) setState(() => _fontSize -= 1);
                },
              ),

              // TAB 2: QUESTIONS LIST
              SingleChildScrollView(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final group in currentPassage.questionGroups) ...[
                      // Group Instructions Callout
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.of(context).primaryContainer,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                              color: AppColors.of(context)
                                  .primary
                                  .withValues(alpha: 0.2)),
                        ),
                        child: Text(
                          group.instructions,
                          style:
                              Theme.of(context).textTheme.titleSmall!.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.of(context).primary,
                                    height: 1.4,
                                  ),
                        ),
                      ),

                      // Questions in group
                      for (final q in group.questions)
                        ReadingQuestionItem(
                          question: q,
                          currentAnswer: _userAnswers[q.number] ?? '',
                          onAnswerChanged: (val) {
                            setState(() {
                              _userAnswers[q.number] = val;
                            });
                          },
                        ),
                    ],
                    const SizedBox(height: 50),
                  ],
                ),
              ),
            ],
          )),
      // Floating switch pill between Passage & Questions
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          final nextIdx = _tabController.index == 0 ? 1 : 0;
          _tabController.animateTo(nextIdx);
        },
        backgroundColor: AppColors.of(context).primary,
        icon: Icon(
          _tabController.index == 0
              ? Icons.help_outline_rounded
              : Icons.article_outlined,
          color: Colors.white,
          size: AppDimensions.iconSmall,
        ),
        label: Text(
          _tabController.index == 0
              ? 'Xem câu hỏi (Q$firstQ-Q$lastQ)'
              : 'Xem lại bài đọc',
          style: Theme.of(context)
              .textTheme
              .titleSmall!
              .copyWith(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}
