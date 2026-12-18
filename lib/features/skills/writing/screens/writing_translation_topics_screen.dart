import '../../../../core/widgets/custom_loading.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import 'package:flutter/material.dart';
import '../../../../app/theme.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../data/writing_translation_repository.dart';
import '../models/writing_translation_model.dart';
import 'writing_translation_practice_screen.dart';

class WritingTranslationTopicsScreen extends StatefulWidget {
  final WritingTranslationStepMeta stepMeta;

  const WritingTranslationTopicsScreen({
    super.key,
    required this.stepMeta,
  });

  @override
  State<WritingTranslationTopicsScreen> createState() =>
      _WritingTranslationTopicsScreenState();
}

class _WritingTranslationTopicsScreenState
    extends State<WritingTranslationTopicsScreen> {
  bool _isLoading = true;
  bool _failed = false;
  List<WritingTranslationExercise> _exercises = [];
  Map<String, int> _completedCounts = {};

  @override
  void initState() {
    super.initState();
    _loadExercises();
  }

  Future<void> _loadExercises() async {
    setState(() {
      _isLoading = true;
      _failed = false;
    });
    try {
      final list = await WritingTranslationRepository.instance
          .getExercisesByStep(widget.stepMeta.step);
      final counts = <String, int>{};
      for (final ex in list) {
        final c = await WritingTranslationRepository.instance
            .getCompletedCountForExercise(ex.exerciseId);
        counts[ex.exerciseId] = c;
      }

      if (mounted) {
        setState(() {
          _exercises = list;
          _completedCounts = counts;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final meta = widget.stepMeta;

    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0.5,
        leading: const AppBackButton(),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              meta.title,
              style: Theme.of(context).textTheme.titleMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurface,
                  ),
            ),
            Text(
              meta.subtitle,
              style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    color: AppColors.of(context).onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
            ),
          ],
        ),
      ),
      body: ResponsiveContent(
          child: _isLoading
              ? Center(
                  child: CustomLoading(color: AppColors.of(context).primary),
                )
              : _failed
                  ? Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('Chưa tải được bài luyện dịch.'),
                      TextButton(
                          onPressed: _loadExercises,
                          child: const Text('Thử lại')),
                    ]))
                  : _exercises.isEmpty
                      ? const Center(child: Text('Chưa có bài luyện dịch.'))
                      : SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Topic List Header
                              Wrap(
                                runSpacing: AppSpace.s8,
                                alignment: WrapAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '${_exercises.length} CHỦ ĐỀ LUYỆN TẬP',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium!
                                        .copyWith(
                                          fontWeight: FontWeight.bold,
                                          color: AppColors.of(context)
                                              .onSurfaceVariant,
                                          letterSpacing: 0.6,
                                        ),
                                  ),
                                  Text(
                                    'Chạm chủ đề để bắt đầu',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall!
                                        .copyWith(
                                          color: AppColors.of(context)
                                              .onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),

                              // 3. Exercises List
                              if (_exercises.isEmpty)
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                      vertical: 36, horizontal: 16),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                        color: AppColors.of(context)
                                            .outlineVariant),
                                  ),
                                  child: Column(
                                    children: [
                                      Icon(Icons.inbox_rounded,
                                          size: 36,
                                          color: AppColors.of(context)
                                              .onSurfaceVariant),
                                      const SizedBox(height: AppSpace.s8),
                                      Text(
                                        'Đang cập nhật bài học cho phần này...',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium!
                                            .copyWith(
                                                color: AppColors.of(context)
                                                    .onSurfaceVariant),
                                      ),
                                    ],
                                  ),
                                )
                              else
                                ListView.separated(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  itemCount: _exercises.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(height: AppSpace.s12),
                                  itemBuilder: (context, idx) {
                                    final ex = _exercises[idx];
                                    final completed =
                                        _completedCounts[ex.exerciseId] ?? 0;
                                    final totalSentences = ex.sentences.length;

                                    return _buildExerciseCard(
                                      exercise: ex,
                                      index: idx + 1,
                                      completedSentences: completed,
                                      totalSentences: totalSentences,
                                      stepNum: meta.step,
                                    );
                                  },
                                ),
                            ],
                          ),
                        )),
    );
  }

  Widget _buildExerciseCard({
    required WritingTranslationExercise exercise,
    required int index,
    required int completedSentences,
    required int totalSentences,
    required int stepNum,
  }) {
    final isFullyDone =
        completedSentences > 0 && completedSentences >= totalSentences;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isFullyDone
              ? const Color(0xFF86EFAC)
              : AppColors.of(context).outlineVariant,
        ),
        boxShadow: const [
          AppColors.cardShadow,
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) =>
                    WritingTranslationPracticeScreen(exercise: exercise),
              ),
            );
            // Reload progress when returning from practice
            _loadExercises();
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Index badge
                Container(
                  width: 38,
                  constraints: const BoxConstraints(minHeight: 38),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isFullyDone
                        ? const Color(0xFFDCFCE7)
                        : AppColors.of(context).primaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$index',
                    style: Theme.of(context).textTheme.titleSmall!.copyWith(
                          fontWeight: FontWeight.bold,
                          color: isFullyDone
                              ? const Color(0xFF16A34A)
                              : AppColors.of(context).primary,
                        ),
                  ),
                ),
                const SizedBox(width: AppSpace.s12),

                // Content
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        exercise.title,
                        style:
                            Theme.of(context).textTheme.titleMedium!.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.of(context).onSurface,
                                ),
                      ),
                      const SizedBox(height: AppSpace.s4),
                      Row(
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color:
                                    AppColors.of(context).surfaceContainerHigh,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                stepNum == 5
                                    ? 'BƯỚC 5 • DỊCH ESSAY THEO ĐOẠN'
                                    : 'BƯỚC $stepNum • NHẤN TỪ ĐỂ XEM GỢI Ý',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium!
                                    .copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.of(context)
                                          .onSurfaceVariant,
                                    ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),

                      // Progress or count indicator
                      Row(
                        children: [
                          Icon(
                            isFullyDone
                                ? Icons.check_circle_rounded
                                : Icons.edit_note_rounded,
                            size: AppDimensions.iconExtraSmall,
                            color: isFullyDone
                                ? const Color(0xFF16A34A)
                                : AppColors.of(context).onSurfaceVariant,
                          ),
                          const SizedBox(width: AppSpace.s4),
                          Expanded(
                            child: Text(
                              completedSentences > 0
                                  ? 'Đã làm $completedSentences / $totalSentences ${stepNum == 5 ? 'đoạn' : 'câu'}'
                                  : '$totalSentences ${stepNum == 5 ? 'đoạn essay' : 'câu dịch'}',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall!
                                  .copyWith(
                                    color: isFullyDone
                                        ? const Color(0xFF16A34A)
                                        : AppColors.of(context)
                                            .onSurfaceVariant,
                                    fontWeight: isFullyDone
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),

                // Action button chip
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: AppColors.of(context).primaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Wrap(
                    runSpacing: AppSpace.s8,
                    children: [
                      Text(
                        'Thử ngay',
                        style:
                            Theme.of(context).textTheme.labelMedium!.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.of(context).primary,
                                ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: AppDimensions.iconExtraSmall,
                        color: AppColors.of(context).primary,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
