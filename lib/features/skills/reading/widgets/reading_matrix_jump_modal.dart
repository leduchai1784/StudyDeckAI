import 'package:flutter/material.dart';
import '../../../../app/theme.dart';

class ReadingMatrixJumpModal extends StatelessWidget {
  final int totalQuestions;
  final Map<int, String> answers;
  final int currentQuestionNumber;
  final ValueChanged<int> onSelectQuestion;
  final VoidCallback onSubmit;

  const ReadingMatrixJumpModal({
    super.key,
    required this.totalQuestions,
    required this.answers,
    required this.currentQuestionNumber,
    required this.onSelectQuestion,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    int answeredCount = 0;
    for (int i = 1; i <= totalQuestions; i++) {
      if ((answers[i] ?? '').trim().isNotEmpty) {
        answeredCount++;
      }
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius:
            const BorderRadius.vertical(top: Radius.circular(AppRadius.hero)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag Handle
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.of(context).outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: AppSpace.s12),

          // Title & Status
          Wrap(
            runSpacing: AppSpace.s8,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                'Danh Sách Câu Hỏi',
                style: Theme.of(context).textTheme.titleMedium!.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.of(context).onSurface,
                    ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: answeredCount == totalQuestions
                      ? const Color(0xFFDCFCE7)
                      : AppColors.of(context).surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Đã làm: $answeredCount/$totalQuestions',
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: answeredCount == totalQuestions
                            ? const Color(0xFF15803D)
                            : AppColors.of(context).onSurfaceVariant,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s12),

          // Legend
          Wrap(
            spacing: AppSpace.s12,
            runSpacing: AppSpace.s8,
            children: [
              _buildLegend(context,
                  color: const Color(0xFF10B981), label: 'Đã làm'),
              const SizedBox(width: 14),
              _buildLegend(context,
                  color: AppColors.of(context).outlineVariant,
                  label: 'Chưa làm'),
              const SizedBox(width: 14),
              _buildLegend(context,
                  color: AppColors.of(context).primary, label: 'Đang xem'),
            ],
          ),
          const SizedBox(height: 14),

          // Grid of numbers 1 to totalQuestions
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280),
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: List.generate(totalQuestions, (index) {
                  final qNum = index + 1;
                  final isAnswered = (answers[qNum] ?? '').trim().isNotEmpty;
                  final isCurrent = qNum == currentQuestionNumber;

                  Color bg = AppColors.of(context).surfaceContainerHigh;
                  Color text = AppColors.of(context).onSurfaceVariant;
                  Border? border;

                  if (isCurrent) {
                    bg = AppColors.of(context).primary;
                    text = Colors.white;
                  } else if (isAnswered) {
                    bg = const Color(0xFFDCFCE7);
                    text = const Color(0xFF15803D);
                    border = Border.all(color: const Color(0xFF86EFAC));
                  }

                  return InkWell(
                    onTap: () {
                      Navigator.pop(context);
                      onSelectQuestion(qNum);
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      width: AppDimensions.touchTarget,
                      constraints: const BoxConstraints(
                          minHeight: AppDimensions.touchTarget),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(8),
                        border: border,
                      ),
                      child: Text(
                        '$qNum',
                        style: Theme.of(context).textTheme.titleSmall!.copyWith(
                              fontWeight: FontWeight.bold,
                              color: text,
                            ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
          const SizedBox(height: 18),

          // Submit button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(context);
                onSubmit();
              },
              icon: const Icon(Icons.check_circle_outline,
                  size: AppDimensions.iconSmall),
              label: Text(
                answeredCount == totalQuestions
                    ? 'Nộp bài ngay'
                    : 'Nộp bài (Còn ${totalQuestions - answeredCount} câu trống)',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.of(context).primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLegend(BuildContext context,
      {required Color color, required String label}) {
    return Wrap(
      runSpacing: AppSpace.s8,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: Theme.of(context)
              .textTheme
              .bodySmall!
              .copyWith(color: AppColors.of(context).onSurfaceVariant),
        ),
      ],
    );
  }
}
