import '../../../../core/widgets/custom_loading.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import '../../../ai_tutor/services/ai_error.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/theme.dart';
import '../models/reading_test_model.dart';
import '../models/reading_result_model.dart';
import '../widgets/reading_explanation_card.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../ai_tutor/services/gemini_ai_tutor_service.dart';

class ReadingResultScreen extends StatefulWidget {
  final ReadingTest test;
  final ReadingTestResult result;

  const ReadingResultScreen({
    super.key,
    required this.test,
    required this.result,
  });

  @override
  State<ReadingResultScreen> createState() => _ReadingResultScreenState();
}

class _ReadingResultScreenState extends State<ReadingResultScreen> {
  final GeminiAiTutorService _aiService = GeminiAiTutorService();
  int _selectedFilter = 0; // 0: Tất cả, 1: Câu sai & Bỏ qua, 2: Câu đúng
  bool _isLoadingAiAnalysis = false;
  ReadingDiagnosticResult? _aiDiagnostic;

  String _formatDuration(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '${m}m ${s}s';
  }

  @override
  Widget build(BuildContext context) {
    final allQuestions = widget.test.getAllQuestions();
    final correctCount = widget.result.correctCount;
    final totalCount = widget.test.totalQuestions;
    final int incorrectCount = allQuestions.where((q) {
      final ans = widget.result.userAnswers[q.number] ?? '';
      return ans.trim().isNotEmpty && !q.isAnswerCorrect(ans);
    }).length;
    final int skippedCount = allQuestions.where((q) {
      final ans = widget.result.userAnswers[q.number] ?? '';
      return ans.trim().isEmpty;
    }).length;

    List<ReadingQuestion> displayedQuestions = allQuestions;
    if (_selectedFilter == 1) {
      // Câu sai & Bỏ qua
      displayedQuestions = allQuestions.where((q) {
        final ans = widget.result.userAnswers[q.number] ?? '';
        return !q.isAnswerCorrect(ans);
      }).toList();
    } else if (_selectedFilter == 2) {
      // Câu đúng
      displayedQuestions = allQuestions.where((q) {
        final ans = widget.result.userAnswers[q.number] ?? '';
        return q.isAnswerCorrect(ans);
      }).toList();
    }

    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0.5,
        leading: const AppBackButton(),
        title: Text(
          'Kết Quả & Lời Giải Chi Tiết',
          style: Theme.of(context).textTheme.titleLarge!.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.of(context).onSurface,
              ),
        ),
      ),
      body: ResponsiveContent(
          reading: true,
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Hero Score Banner
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppColors.of(context).primary,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.of(context)
                            .primary
                            .withValues(alpha: 0.25),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      Text(
                        widget.test.title,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleSmall!.copyWith(
                              color: AppColors.of(context).primaryContainer,
                              fontWeight: FontWeight.w500,
                            ),
                      ),
                      const SizedBox(height: 10),
                      if (widget.test.bookSeries != 'StudyDeck')
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              'Band ',
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineSmall!
                                  .copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold),
                            ),
                            Text(
                              widget.result.bandScore.toStringAsFixed(1),
                              style: Theme.of(context)
                                  .textTheme
                                  .displayLarge!
                                  .copyWith(
                                    fontSize: 40,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                            ),
                          ],
                        ),
                      const SizedBox(height: AppSpace.s12),
                      // Quick stats pill row
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _buildMiniPill(
                              label: 'Đúng',
                              value: '$correctCount/$totalCount',
                              color: const Color(0xFF86EFAC)),
                          _buildMiniPill(
                              label: 'Sai',
                              value: '$incorrectCount',
                              color: const Color(0xFFFCA5A5)),
                          _buildMiniPill(
                              label: 'Bỏ qua',
                              value: '$skippedCount',
                              color: const Color(0xFFFDE68A)),
                          _buildMiniPill(
                              label: 'Thời gian',
                              value: _formatDuration(
                                  widget.result.durationSeconds),
                              color: Colors.white),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // 2. AI In-Depth Diagnostic Section
                if (widget.test.bookSeries != 'StudyDeck') ...[
                  _buildAiDiagnosticSection(),
                  const SizedBox(height: 18),
                ],

                // 3. Filter Chips
                Row(
                  children: [
                    _buildFilterButton(0, 'Tất cả (${allQuestions.length})'),
                    const SizedBox(width: AppSpace.s8),
                    _buildFilterButton(
                        1, 'Cần xem lại (${incorrectCount + skippedCount})'),
                    const SizedBox(width: AppSpace.s8),
                    _buildFilterButton(2, 'Đúng ($correctCount)'),
                  ],
                ),
                const SizedBox(height: 14),

                // 3. Questions Detailed Explanation List
                ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: displayedQuestions.length,
                  itemBuilder: (context, index) {
                    final q = displayedQuestions[index];
                    final userAns = widget.result.userAnswers[q.number] ?? '';
                    return ReadingExplanationCard(
                      question: q,
                      userAnswer: userAns,
                      initiallyExpanded: index == 0,
                    );
                  },
                ),
                const SizedBox(height: AppSpace.s20),

                // 4. Action Buttons
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          context.pushReplacement(
                            '/reading/practice',
                            extra: {'test': widget.test},
                          );
                        },
                        icon: const Icon(Icons.refresh_rounded,
                            size: AppDimensions.iconSmall),
                        label: const Text('Làm lại đề này'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.of(context).primary,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          side:
                              BorderSide(color: AppColors.of(context).primary),
                          shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppRadius.button)),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpace.s12),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () => context.pop(),
                        icon: const Icon(Icons.list_alt_rounded,
                            size: AppDimensions.iconSmall),
                        label: const Text('Danh sách đề'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.of(context).primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppRadius.button)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 30),
              ],
            ),
          )),
    );
  }

  Widget _buildMiniPill(
      {required String label, required String value, required Color color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        children: [
          Text(label,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall!
                  .copyWith(color: AppColors.of(context).outline)),
          Text(
            value,
            style: Theme.of(context)
                .textTheme
                .labelMedium!
                .copyWith(fontWeight: FontWeight.bold, color: color),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterButton(int index, String label) {
    final isSelected = _selectedFilter == index;
    return InkWell(
      onTap: () => setState(() => _selectedFilter = index),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.of(context).primary : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected
                ? AppColors.of(context).primary
                : AppColors.of(context).outlineVariant,
          ),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodySmall!.copyWith(
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected
                    ? Colors.white
                    : AppColors.of(context).onSurfaceVariant,
              ),
        ),
      ),
    );
  }

  Future<void> _generateAiAnalysis() async {
    if (_isLoadingAiAnalysis) return;
    setState(() => _isLoadingAiAnalysis = true);

    final allQuestions = widget.test.getAllQuestions();
    final questionSummaries = allQuestions.map((q) {
      final userAns = widget.result.userAnswers[q.number] ?? '';
      final isCorrect = q.isAnswerCorrect(userAns);
      return {
        'number': q.number,
        'type': q.type.name,
        'question': q.prompt,
        'user_answer': userAns.isEmpty ? '(Bỏ qua)' : userAns,
        'correct_answer': q.correctAnswer,
        'is_correct': isCorrect,
        'explanation': q.explanation.paraphraseExplanation,
      };
    }).toList();

    try {
      final diag = await _aiService.evaluateReadingDiagnostic(
        testTitle: widget.test.title,
        correctCount: widget.result.correctCount,
        totalCount: widget.test.totalQuestions,
        bandScore: widget.result.bandScore,
        questionSummaries: questionSummaries,
      );
      if (!mounted) return;
      setState(() {
        _aiDiagnostic = diag;
        _isLoadingAiAnalysis = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoadingAiAnalysis = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AiException.messageFor(e)),
          backgroundColor: const Color(0xFFEF4444),
        ),
      );
    }
  }

  Widget _buildAiDiagnosticSection() {
    if (_aiDiagnostic == null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFF0FDF4),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF86EFAC)),
          boxShadow: const [
            AppColors.cardShadow,
          ],
        ),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDCFCE7),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.psychology_rounded,
                      color: Color(0xFF16A34A), size: AppDimensions.iconMedium),
                ),
                const SizedBox(width: AppSpace.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'AI Báo Cáo Chuyên Sâu',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium!
                            .copyWith(
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFF14532D)),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Chẩn đoán bẫy nhận thức, phân loại dạng bài & đối chiếu paraphrase',
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall!
                            .copyWith(color: const Color(0xFF166534)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s12),
            ElevatedButton.icon(
              onPressed: _isLoadingAiAnalysis ? null : _generateAiAnalysis,
              icon: _isLoadingAiAnalysis
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CustomLoading(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.auto_awesome_rounded,
                      size: AppDimensions.iconExtraSmall),
              label: Text(
                _isLoadingAiAnalysis ? '' : 'Tạo Báo Cáo Phân Tích Với AI',
                style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF16A34A),
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 42),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.button)),
                elevation: 0,
              ),
            ),
          ],
        ),
      );
    }

    final diag = _aiDiagnostic!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF86EFAC), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF16A34A).withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.auto_awesome_rounded,
                    color: Color(0xFF16A34A), size: AppDimensions.iconSmall),
              ),
              const SizedBox(width: AppSpace.s8),
              Expanded(
                child: Text(
                  'Báo Cáo Phân Tích Chuyên Sâu (AI)',
                  style: Theme.of(context).textTheme.titleMedium!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF14532D)),
                ),
              ),
              IconButton(
                tooltip: 'Phân tích lại',
                icon: const Icon(Icons.refresh_rounded,
                    size: AppDimensions.iconSmall, color: Color(0xFF16A34A)),
                onPressed: _isLoadingAiAnalysis ? null : _generateAiAnalysis,
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Nhận xét tổng quan
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.of(context).surfaceContainerLow,
              borderRadius: BorderRadius.circular(8),
              border:
                  Border.all(color: AppColors.of(context).outline, width: 1.5),
            ),
            child: Text(
              diag.overallAssessment,
              style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                  height: 1.45, color: AppColors.of(context).onSurface),
            ),
          ),
          const SizedBox(height: 14),

          // Tỉ lệ chính xác theo dạng câu hỏi
          if (diag.accuracyByType.isNotEmpty) ...[
            Text(
              'Hiệu suất theo dạng bài:',
              style: Theme.of(context).textTheme.titleSmall!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.of(context).onSurface),
            ),
            const SizedBox(height: AppSpace.s8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: diag.accuracyByType.map((item) {
                final isStrong = item.percentage >= 70;
                return Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: isStrong
                        ? const Color(0xFFECFDF5)
                        : const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isStrong
                          ? const Color(0xFFA7F3D0)
                          : const Color(0xFFFDE68A),
                    ),
                  ),
                  child: Wrap(
                    runSpacing: AppSpace.s8,
                    children: [
                      Text(
                        item.type,
                        style: Theme.of(context)
                            .textTheme
                            .labelMedium!
                            .copyWith(
                                fontWeight: FontWeight.w600,
                                color: AppColors.of(context).onSurface),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${item.correct}/${item.total} (${item.percentage}%)',
                        style:
                            Theme.of(context).textTheme.labelMedium!.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: isStrong
                                      ? const Color(0xFF059669)
                                      : const Color(0xFFD97706),
                                ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
          ],

          // Bẫy nhận thức
          if (diag.cognitivePitfalls.isNotEmpty) ...[
            Wrap(
              runSpacing: AppSpace.s8,
              children: [
                const Icon(Icons.warning_amber_rounded,
                    size: AppDimensions.iconExtraSmall,
                    color: Color(0xFFD97706)),
                const SizedBox(width: 6),
                Text(
                  'Bẫy nhận thức & Điểm mù suy luận:',
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF92400E)),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Column(
                children: diag.cognitivePitfalls.map((pitfall) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('• ',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall!
                                .copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFFD97706))),
                        Expanded(
                          child: Text(
                            pitfall,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium!
                                .copyWith(
                                    height: 1.4,
                                    color: const Color(0xFF78350F)),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Đối chiếu Paraphrase giá trị
          if (diag.valuableParaphrasesItems.isNotEmpty) ...[
            Wrap(
              runSpacing: AppSpace.s8,
              children: [
                Icon(Icons.compare_arrows_rounded,
                    size: AppDimensions.iconExtraSmall,
                    color: AppColors.of(context).primary),
                const SizedBox(width: 6),
                Text(
                  'Cặp Paraphrase cốt lõi trong đề:',
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF1E3A8A)),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s8),
            ...diag.valuableParaphrasesItems.map((pair) {
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.of(context).surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                      color: AppColors.of(context).outline, width: 1.5),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '❓ Câu hỏi: "${pair.questionSnippet}"',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.of(context).onSurface),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '📖 Bài đọc: "${pair.passageSnippet}"',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF059669)),
                          ),
                        ),
                      ],
                    ),
                    if (pair.meaning.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        '💡 Ý nghĩa: ${pair.meaning}',
                        style: Theme.of(context).textTheme.bodySmall!.copyWith(
                            fontStyle: FontStyle.italic,
                            color: AppColors.of(context).onSurfaceVariant),
                      ),
                    ],
                  ],
                ),
              );
            }),
            const SizedBox(height: 14),
          ],

          // Lời khuyên hành động
          if (diag.actionableAdvice.isNotEmpty) ...[
            Text(
              'Chiến thuật cải thiện cho bài thi tiếp theo:',
              style: Theme.of(context).textTheme.titleSmall!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.of(context).onSurface),
            ),
            const SizedBox(height: AppSpace.s8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFA7F3D0)),
              ),
              child: Column(
                children: diag.actionableAdvice.map((advice) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.check_circle_rounded,
                            size: AppDimensions.iconExtraSmall,
                            color: Color(0xFF059669)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            advice,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium!
                                .copyWith(color: const Color(0xFF065F46)),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
