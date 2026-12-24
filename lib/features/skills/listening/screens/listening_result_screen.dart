import '../../../../app/routes/study_time_tracking.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../app/theme.dart';
import '../models/listening_test_model.dart';
import '../../../../shared/widgets/app_back_button.dart';
import 'listening_test_screen.dart';

enum QuestionFilter { all, incorrect, unanswered, correct }

class ListeningResultScreen extends StatefulWidget {
  final ListeningTest test;
  final Map<int, String> userAnswers;
  final int? timeSpentSeconds;

  const ListeningResultScreen({
    super.key,
    required this.test,
    required this.userAnswers,
    this.timeSpentSeconds,
  });

  @override
  State<ListeningResultScreen> createState() => _ListeningResultScreenState();
}

class _ListeningResultScreenState extends State<ListeningResultScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final FlutterTts _flutterTts = FlutterTts();
  int? _playingQuestionAudio; // question number currently playing
  int? _playingSectionNumber; // part number currently playing full transcript
  QuestionFilter _currentFilter = QuestionFilter.all;
  String _selectedAccent = 'en-GB'; // 'en-GB' or 'en-US'

  int _correctCount = 0;
  int _incorrectCount = 0;
  int _unansweredCount = 0;
  double _bandScore = 0.0;

  // Breakdown by question type
  final Map<QuestionType, ({int correct, int total})> _typeStats = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _calculateStats();
    _initTts();
  }

  void _calculateStats() {
    int correct = 0;
    int incorrect = 0;
    int unanswered = 0;

    final Map<QuestionType, int> typeCorrect = {};
    final Map<QuestionType, int> typeTotal = {};

    for (final sec in widget.test.sections) {
      for (final q in sec.questions) {
        typeTotal[q.type] = (typeTotal[q.type] ?? 0) + 1;

        final ans = widget.userAnswers[q.questionNumber];
        if (ans == null || ans.trim().isEmpty) {
          unanswered++;
        } else if (q.checkAnswer(ans)) {
          correct++;
          typeCorrect[q.type] = (typeCorrect[q.type] ?? 0) + 1;
        } else {
          incorrect++;
        }
      }
    }

    _correctCount = correct;
    _incorrectCount = incorrect;
    _unansweredCount = unanswered;
    _bandScore =
        ListeningTest.calculateBandScore(correct, widget.test.totalQuestions);

    for (final type in typeTotal.keys) {
      _typeStats[type] = (
        correct: typeCorrect[type] ?? 0,
        total: typeTotal[type] ?? 0,
      );
    }
  }

  Future<void> _initTts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('studydeck_listening_accent');
      if (saved != null && (saved == 'en-GB' || saved == 'en-US')) {
        _selectedAccent = saved;
      }
    } catch (_) {}

    await _flutterTts.setLanguage(_selectedAccent);
    await _flutterTts.setPitch(1.0);
    await _flutterTts.setSpeechRate(0.48);

    _flutterTts.setCompletionHandler(() {
      if (mounted) {
        setState(() {
          _playingQuestionAudio = null;
          _playingSectionNumber = null;
        });
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _flutterTts.stop();
    super.dispose();
  }

  void _replayEvidenceAudio(ListeningQuestion q) async {
    if (_playingQuestionAudio == q.questionNumber) {
      await _flutterTts.stop();
      setState(() => _playingQuestionAudio = null);
    } else {
      await _flutterTts.stop();
      setState(() => _playingQuestionAudio = q.questionNumber);
      await _flutterTts.setLanguage(_selectedAccent);
      await _flutterTts.speak(q.transcriptEvidence);
    }
  }

  String _formatTime(int? seconds) {
    if (seconds == null || seconds <= 0) return '00:00';
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  String _getEncouragementMessage() {
    if (_bandScore >= 8.0) {
      return 'Xuất sắc! Khả năng nghe và phản xạ IELTS của bạn rất vững vàng!';
    } else if (_bandScore >= 6.5) {
      return 'Khá tốt! Bạn chỉ cần luyện thêm bẫy từ nối để bứt phá lên 8.0+!';
    } else if (_bandScore >= 5.0) {
      return 'Khởi đầu tốt! Tập trung nghe từ khóa và đọc trước câu hỏi để nâng điểm!';
    } else {
      return 'Không sao đâu, ai giỏi IELTS cũng từng "lụm" điểm như này!';
    }
  }

  String _getTypeTitle(QuestionType type) {
    switch (type) {
      case QuestionType.gapFill:
        return 'Điền bảng / Ghi chú';
      case QuestionType.multipleChoice:
        return 'Trắc nghiệm (Multiple Choice)';
      case QuestionType.matching:
        return 'Nối thông tin (Matching)';
    }
  }

  String _getTypeStrategy(QuestionType type) {
    switch (type) {
      case QuestionType.gapFill:
        return 'Cách xử lý: Đi theo cột hoặc theo dòng thông tin; chú ý giới hạn số từ (NO MORE THAN X WORDS) và đuôi số nhiều (-s).';
      case QuestionType.multipleChoice:
        return 'Cách xử lý: Đọc lướt phương án trước khi audio chạy; trong lúc nghe chỉ gạch bỏ phương án nhiễu, không phân vân.';
      case QuestionType.matching:
        return 'Cách xử lý: Ghi ký hiệu tốc ký khi nghe, nối lại sau — nối ngay trong lúc nghe dễ bị mất nhịp câu kế tiếp.';
    }
  }

  List<ListeningQuestion> _getFilteredQuestions(
      List<ListeningQuestion> questions) {
    switch (_currentFilter) {
      case QuestionFilter.all:
        return questions;
      case QuestionFilter.incorrect:
        return questions.where((q) {
          final ans = widget.userAnswers[q.questionNumber];
          return ans != null && ans.trim().isNotEmpty && !q.checkAnswer(ans);
        }).toList();
      case QuestionFilter.unanswered:
        return questions.where((q) {
          final ans = widget.userAnswers[q.questionNumber];
          return ans == null || ans.trim().isEmpty;
        }).toList();
      case QuestionFilter.correct:
        return questions.where((q) {
          final ans = widget.userAnswers[q.questionNumber];
          return ans != null && ans.trim().isNotEmpty && q.checkAnswer(ans);
        }).toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    final allQuestions =
        widget.test.sections.expand((sec) => sec.questions).toList();
    final filteredQuestions = _getFilteredQuestions(allQuestions);

    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: const AppBackButton(),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'BÁO CÁO KẾT QUẢ',
              style: Theme.of(context).textTheme.titleSmall!.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.of(context).onSurface,
                    letterSpacing: 0.5,
                  ),
            ),
            Text(
              widget.test.title,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall!
                  .copyWith(color: AppColors.of(context).onSurfaceVariant),
            ),
          ],
        ),
      ),
      body: ResponsiveContent(
          child: Column(
        children: [
          // Tab bar on top
          Container(
            color: AppColors.of(context).surface,
            child: TabBar(
              controller: _tabController,
              indicatorColor: AppColors.of(context).primary,
              indicatorWeight: 3,
              labelColor: AppColors.of(context).primary,
              unselectedLabelColor: AppColors.of(context).onSurfaceVariant,
              labelStyle: Theme.of(context).textTheme.titleSmall!.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
              tabs: const [
                Tab(text: 'Bài giải chi tiết'),
                Tab(text: 'Toàn bộ Script'),
              ],
            ),
          ),

          // Main Content
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                // TAB 1: BÁO CÁO & BÀI GIẢI CHI TIẾT
                ListView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                  children: [
                    // 1. Overall Score & Stats Card
                    _buildOverallScoreCard(),
                    const SizedBox(height: 14),

                    // 2. Section "DẠNG BẠN ĐANG YẾU"
                    _buildWeakTypeAnalysisCard(),
                    const SizedBox(height: AppSpace.s16),

                    // 3. Filter Row for Questions
                    _buildQuestionFilterChips(allQuestions.length),
                    const SizedBox(height: 14),

                    // 4. Questions List
                    if (filteredQuestions.isEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 36),
                        alignment: Alignment.center,
                        child: Text(
                          'Không có câu hỏi nào theo bộ lọc này.',
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium!
                              .copyWith(
                                  color:
                                      AppColors.of(context).onSurfaceVariant),
                        ),
                      )
                    else
                      ...filteredQuestions.map((q) => _buildSolutionCard(q)),
                  ],
                ),

                // TAB 2: TOÀN BỘ TRANSCRIPT
                ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                  itemCount: widget.test.sections.length,
                  itemBuilder: (ctx, idx) =>
                      _buildTranscriptCard(widget.test.sections[idx]),
                ),
              ],
            ),
          ),

          // Bottom Action Bar
          _buildBottomActionBar(),
        ],
      )),
    );
  }

  // 1. Overall Score Card
  Widget _buildOverallScoreCard() {
    final totalQ = widget.test.totalQuestions;
    final correctPct =
        totalQ > 0 ? (_correctCount / totalQ * 100).toStringAsFixed(1) : '0';
    final incorrectPct =
        totalQ > 0 ? (_incorrectCount / totalQ * 100).toStringAsFixed(1) : '0';
    final unansweredPct =
        totalQ > 0 ? (_unansweredCount / totalQ * 100).toStringAsFixed(1) : '0';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.of(context).outline, width: 1.5),
        boxShadow: const [
          AppColors.cardShadow,
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Motivation Quote
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.auto_awesome,
                  size: AppDimensions.iconSmall, color: Color(0xFFF59E0B)),
              const SizedBox(width: AppSpace.s8),
              Expanded(
                child: Text(
                  _getEncouragementMessage(),
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.of(context).onSurface,
                        fontStyle: FontStyle.italic,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: AppColors.of(context).surfaceContainerHigh),
          const SizedBox(height: 14),

          // Band Score & Stats
          Row(
            children: [
              // Band Score Badge
              Container(
                width: 84,
                constraints: const BoxConstraints(minHeight: 84),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppColors.of(context).primary,
                      const Color(0xFF3B82F6)
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color:
                          AppColors.of(context).primary.withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'BAND IELTS',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                            color: Colors.white70,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.8,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _bandScore.toStringAsFixed(1),
                      style:
                          Theme.of(context).textTheme.headlineLarge!.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                height: 1.1,
                              ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),

              // 4 Stat Badges
              Expanded(
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _buildMetricTile(
                            label: 'câu đúng',
                            value: '$_correctCount',
                            subValue: '$correctPct%',
                            color: const Color(0xFF10B981),
                            icon: Icons.check_circle_rounded,
                          ),
                        ),
                        const SizedBox(width: AppSpace.s8),
                        Expanded(
                          child: _buildMetricTile(
                            label: 'câu sai',
                            value: '$_incorrectCount',
                            subValue: '$incorrectPct%',
                            color: const Color(0xFFEF4444),
                            icon: Icons.cancel_rounded,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.s8),
                    Row(
                      children: [
                        Expanded(
                          child: _buildMetricTile(
                            label: 'bỏ qua',
                            value: '$_unansweredCount',
                            subValue: '$unansweredPct%',
                            color: AppColors.of(context).onSurfaceVariant,
                            icon: Icons.remove_circle_outline_rounded,
                          ),
                        ),
                        const SizedBox(width: AppSpace.s8),
                        Expanded(
                          child: _buildMetricTile(
                            label: 'thời gian',
                            value: _formatTime(widget.timeSpentSeconds),
                            subValue: 'phút',
                            color: AppColors.of(context).primary,
                            icon: Icons.timer_outlined,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetricTile({
    required String label,
    required String value,
    required String subValue,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: AppDimensions.iconExtraSmall, color: color),
              const SizedBox(width: AppSpace.s4),
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context)
                      .textTheme
                      .labelMedium!
                      .copyWith(color: color, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: Theme.of(context)
                    .textTheme
                    .titleSmall!
                    .copyWith(fontWeight: FontWeight.bold, color: color),
              ),
              const SizedBox(width: AppSpace.s4),
              Text(
                subValue,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall!
                    .copyWith(color: color.withValues(alpha: 0.8)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // 2. Weak Type Analysis Card
  Widget _buildWeakTypeAnalysisCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.of(context).outline, width: 1.5),
        boxShadow: const [
          AppColors.cardShadow,
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            runSpacing: AppSpace.s8,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.of(context).primaryContainer,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(Icons.analytics_outlined,
                    size: AppDimensions.iconExtraSmall,
                    color: AppColors.of(context).primary),
              ),
              const SizedBox(width: AppSpace.s8),
              Text(
                'DẠNG BẠN ĐANG YẾU',
                style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.of(context).onSurface,
                      letterSpacing: 0.5,
                    ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s12),

          // Types breakdown list
          ..._typeStats.entries.map((entry) {
            final type = entry.key;
            final correct = entry.value.correct;
            final total = entry.value.total;
            final ratio = total > 0 ? (correct / total) : 0.0;
            final isWeak = ratio < 0.7;

            return Padding(
              padding: const EdgeInsets.only(bottom: 12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    runSpacing: AppSpace.s8,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Text(
                        _getTypeTitle(type),
                        style: Theme.of(context).textTheme.titleSmall!.copyWith(
                              fontWeight: FontWeight.bold,
                              color: AppColors.of(context).onSurface,
                            ),
                      ),
                      Text(
                        '$correct/$total',
                        style: Theme.of(context).textTheme.titleSmall!.copyWith(
                              fontWeight: FontWeight.bold,
                              color: isWeak
                                  ? const Color(0xFFEF4444)
                                  : const Color(0xFF10B981),
                            ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 6,
                      backgroundColor: AppColors.of(context).outlineVariant,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        isWeak
                            ? const Color(0xFFEF4444)
                            : const Color(0xFF10B981),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Bạn đúng $correct/$total ở dạng này — ${isWeak ? 'thấp hơn mặt bằng chung của bài.' : 'vững vàng, tiếp tục phát huy!'}',
                    style: Theme.of(context).textTheme.bodySmall!.copyWith(
                        color: AppColors.of(context).onSurfaceVariant),
                  ),
                  const SizedBox(height: AppSpace.s4),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.of(context).surfaceContainerLow,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                          color: AppColors.of(context).outline, width: 1.5),
                    ),
                    child: Text(
                      _getTypeStrategy(type),
                      style: Theme.of(context).textTheme.bodySmall!.copyWith(
                          color: AppColors.of(context).onSurfaceVariant,
                          height: 1.35),
                    ),
                  ),
                ],
              ),
            );
          }),

          // Unanswered Alert if any
          if (_unansweredCount > 0)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline,
                      size: AppDimensions.iconExtraSmall,
                      color: Color(0xFFD97706)),
                  const SizedBox(width: AppSpace.s8),
                  Expanded(
                    child: Text(
                      'Bạn bỏ trống $_unansweredCount câu. Lần sau đến những phút cuối hãy điền hết những câu còn trống rồi mới quay lại câu khó — câu trống chắc chắn 0 điểm, câu đoán thì không!',
                      style: Theme.of(context).textTheme.bodySmall!.copyWith(
                          color: const Color(0xFFB45309), height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // 3. Question Filter Chips
  Widget _buildQuestionFilterChips(int totalCount) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _buildFilterChip('Tất cả ($totalCount)', QuestionFilter.all),
          const SizedBox(width: AppSpace.s8),
          _buildFilterChip(
              'Câu sai ($_incorrectCount)', QuestionFilter.incorrect,
              color: const Color(0xFFEF4444)),
          const SizedBox(width: AppSpace.s8),
          _buildFilterChip(
              'Chưa làm ($_unansweredCount)', QuestionFilter.unanswered,
              color: AppColors.of(context).onSurfaceVariant),
          const SizedBox(width: AppSpace.s8),
          _buildFilterChip('Câu đúng ($_correctCount)', QuestionFilter.correct,
              color: const Color(0xFF10B981)),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, QuestionFilter filter, {Color? color}) {
    final isSelected = _currentFilter == filter;
    final activeColor = color ?? AppColors.of(context).primary;

    return InkWell(
      onTap: () => setState(() => _currentFilter = filter),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? activeColor : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color:
                isSelected ? activeColor : AppColors.of(context).outlineVariant,
          ),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelMedium!.copyWith(
                fontWeight: FontWeight.bold,
                color: isSelected
                    ? Colors.white
                    : AppColors.of(context).onSurfaceVariant,
              ),
        ),
      ),
    );
  }

  // 4. Solution Card for each question
  Widget _buildSolutionCard(ListeningQuestion q) {
    final userAns = widget.userAnswers[q.questionNumber];
    final isUnanswered = userAns == null || userAns.trim().isEmpty;
    final isCorrect = !isUnanswered && q.checkAnswer(userAns);
    final isPlaying = _playingQuestionAudio == q.questionNumber;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isCorrect
              ? const Color(0xFFA7F3D0)
              : (isUnanswered
                  ? AppColors.of(context).outlineVariant
                  : const Color(0xFFFECACA)),
          width: 1.2,
        ),
        boxShadow: const [
          AppColors.cardShadow,
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Question Number Badge & Question Text
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 32,
                constraints: const BoxConstraints(minHeight: 32),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isCorrect
                      ? const Color(0xFF10B981)
                      : (isUnanswered
                          ? AppColors.of(context).onSurfaceVariant
                          : const Color(0xFFEF4444)),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Q${q.questionNumber}',
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      q.questionText,
                      style: Theme.of(context).textTheme.titleSmall!.copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppColors.of(context).onSurface,
                            height: 1.35,
                          ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _getTypeTitle(q.type),
                      style: Theme.of(context).textTheme.bodySmall!.copyWith(
                          color: AppColors.of(context).onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s12),

          // User Answer vs Correct Answer
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.of(context).surfaceContainerLow,
              borderRadius: BorderRadius.circular(8),
              border:
                  Border.all(color: AppColors.of(context).outline, width: 1.5),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Câu bạn chọn/điền:',
                        style: Theme.of(context).textTheme.bodySmall!.copyWith(
                            color: AppColors.of(context).onSurfaceVariant),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Icon(
                            isCorrect
                                ? Icons.check_circle_rounded
                                : (isUnanswered
                                    ? Icons.remove_circle_outline_rounded
                                    : Icons.cancel_rounded),
                            size: AppDimensions.iconExtraSmall,
                            color: isCorrect
                                ? const Color(0xFF059669)
                                : (isUnanswered
                                    ? AppColors.of(context).onSurfaceVariant
                                    : const Color(0xFFDC2626)),
                          ),
                          const SizedBox(width: AppSpace.s4),
                          Expanded(
                            child: Text(
                              isUnanswered ? '(Chưa trả lời)' : userAns,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall!
                                  .copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: isCorrect
                                        ? const Color(0xFF059669)
                                        : (isUnanswered
                                            ? AppColors.of(context)
                                                .onSurfaceVariant
                                            : const Color(0xFFDC2626)),
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Container(
                    height: 30,
                    width: 1,
                    color: AppColors.of(context).outlineVariant),
                const SizedBox(width: AppSpace.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Đáp án chuẩn IELTS:',
                        style: Theme.of(context).textTheme.bodySmall!.copyWith(
                            color: AppColors.of(context).onSurfaceVariant),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        q.correctAnswer,
                        style: Theme.of(context).textTheme.titleSmall!.copyWith(
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF059669),
                            ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.s12),

          // 3-Step Explanation
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.of(context).primaryContainer,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  runSpacing: AppSpace.s8,
                  children: [
                    Icon(Icons.lightbulb_outline_rounded,
                        size: AppDimensions.iconExtraSmall,
                        color: AppColors.of(context).primary),
                    const SizedBox(width: 6),
                    Text(
                      'Phân tích & Lời giải 3 bước:',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF1E40AF),
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  q.explanation,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall!
                      .copyWith(color: const Color(0xFF1E3A8A), height: 1.45),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Audio Timestamp Replay Button
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _replayEvidenceAudio(q),
              icon: Icon(
                isPlaying
                    ? Icons.stop_rounded
                    : Icons.play_circle_outline_rounded,
                size: AppDimensions.iconSmall,
                color: AppColors.of(context).primary,
              ),
              label: Text(
                isPlaying
                    ? 'Đang phát bằng chứng...'
                    : 'Nghe lại đoạn audio chứa đáp án (~${q.audioTimestampSeconds}s)',
                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.of(context).primary,
                    ),
              ),
              style: OutlinedButton.styleFrom(
                backgroundColor: isPlaying
                    ? AppColors.of(context).primaryContainer
                    : Colors.transparent,
                side: BorderSide(color: AppColors.of(context).outline),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.button)),
                padding: const EdgeInsets.symmetric(vertical: 9),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _getDisplayTranscript(ListeningSection sec) {
    return sec.cleanTranscript;
  }

  void _replaySectionAudio(ListeningSection sec) async {
    if (_playingSectionNumber == sec.partNumber) {
      await _flutterTts.stop();
      setState(() => _playingSectionNumber = null);
    } else {
      await _flutterTts.stop();
      setState(() {
        _playingQuestionAudio = null;
        _playingSectionNumber = sec.partNumber;
      });
      await _flutterTts.setLanguage(_selectedAccent);
      final text = sec.cleanTranscript;
      final textToSpeak = text.length > 3500 ? text.substring(0, 3500) : text;
      await _flutterTts.speak(textToSpeak);
    }
  }

  // 5. Full Transcript Card
  Widget _buildTranscriptCard(ListeningSection sec) {
    final transcriptText = _getDisplayTranscript(sec);
    final isPlaying = _playingSectionNumber == sec.partNumber;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isPlaying
              ? const Color(0xFFADD8E3)
              : AppColors.of(context).outlineVariant,
          width: isPlaying ? 1.5 : 1.0,
        ),
        boxShadow: const [
          AppColors.cardShadow,
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.of(context).primaryContainer,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'PART ${sec.partNumber}',
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.of(context).primary,
                        letterSpacing: 0.5,
                      ),
                ),
              ),
              const SizedBox(width: AppSpace.s8),
              Expanded(
                child: Text(
                  sec.sectionTitle.replaceAll(RegExp(r'^Part \d+:\s*'), ''),
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).onSurface,
                      ),
                ),
              ),
              IconButton(
                icon: Icon(
                  isPlaying
                      ? Icons.stop_circle_rounded
                      : Icons.play_circle_fill_rounded,
                  color: AppColors.of(context).primary,
                  size: AppDimensions.iconLarge,
                ),
                tooltip: isPlaying ? 'Dừng đọc' : 'Nghe toàn bộ Part này (TTS)',
                onPressed: () => _replaySectionAudio(sec),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(height: 1, color: AppColors.of(context).surfaceContainerHigh),
          const SizedBox(height: AppSpace.s12),
          SelectableText(
            transcriptText,
            style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                  height: 1.65,
                  color: AppColors.of(context).onSurface,
                  letterSpacing: 0.15,
                ),
          ),
        ],
      ),
    );
  }

  // 6. Bottom Action Bar
  Widget _buildBottomActionBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        border: Border(
            top: BorderSide(color: AppColors.of(context).outlineVariant)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            // Button 1: Return to Hub
            Expanded(
              flex: 1,
              child: OutlinedButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: Icon(AppIcons.back,
                    size: AppDimensions.navigationIcon,
                    color: AppColors.of(context).onSurfaceVariant),
                label: Text(
                  'Danh sách đề',
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).onSurfaceVariant,
                      ),
                ),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: AppColors.of(context).outlineVariant),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.button)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            const SizedBox(width: 10),

            // Button 2: Retake test in practice mode
            Expanded(
              flex: 2,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(
                      settings: activeStudyRouteSettings,
                      builder: (context) => ListeningTestScreen(
                        test: widget.test,
                        isRealTest: false,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.refresh_rounded,
                    size: AppDimensions.iconExtraSmall, color: Colors.white),
                label: Text(
                  'Làm lại đề này (Luyện tập)',
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.of(context).primary,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.button)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  elevation: 0,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
