import '../../../../core/widgets/custom_loading.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import 'package:flutter/material.dart';
import '../../../../app/theme.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../data/writing_translation_repository.dart';
import '../models/writing_translation_model.dart';
import 'writing_translation_topics_screen.dart';

class WritingTranslationHubScreen extends StatefulWidget {
  final int initialStep;
  final WritingTranslationRepository? repository;

  const WritingTranslationHubScreen({
    super.key,
    this.initialStep = 1,
    this.repository,
  });

  @override
  State<WritingTranslationHubScreen> createState() =>
      _WritingTranslationHubScreenState();
}

class _WritingTranslationHubScreenState
    extends State<WritingTranslationHubScreen> {
  final Map<int, int> _completedCounts = {};
  final Map<int, int> _totalCounts = {};
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _loadProgress();
  }

  Future<void> _loadProgress() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    final comp = <int, int>{};
    final tot = <int, int>{};
    try {
      final repository =
          widget.repository ?? WritingTranslationRepository.instance;
      for (final meta in WritingTranslationStepMeta.allSteps) {
        final list = await repository.getExercisesByStep(meta.step);
        int done = 0;
        int total = 0;
        for (final ex in list) {
          total += ex.sentences.length;
          final c = await repository
              .getCompletedCountForExercise(ex.exerciseId);
          done += c;
        }
        comp[meta.step] = done;
        tot[meta.step] = total;
      }

      if (mounted) {
        setState(() {
          _completedCounts.addAll(comp);
          _totalCounts.addAll(tot);
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _loading = false;
        });
      }
    }
  }

  // Visual styling for each step
  Map<String, dynamic> _getStepStyle(int step) {
    switch (step) {
      case 1:
        return {
          'icon': Icons.format_shapes_rounded,
          'color': AppColors.of(context).primary,
          'bg': AppColors.of(context).primaryContainer,
          'badgeBg': AppColors.of(context).primaryContainer,
          'badgeColor': AppColors.of(context).primary,
        };
      case 2:
        return {
          'icon': Icons.auto_awesome_rounded,
          'color': const Color(0xFF059669),
          'bg': const Color(0xFFDCFCE7),
          'badgeBg': const Color(0xFFDCFCE7),
          'badgeColor': const Color(0xFF15803D),
        };
      case 3:
        return {
          'icon': Icons.view_agenda_rounded,
          'color': const Color(0xFFD97706),
          'bg': const Color(0xFFFEF3C7),
          'badgeBg': const Color(0xFFFEF3C7),
          'badgeColor': const Color(0xFFB45309),
        };
      case 4:
        return {
          'icon': Icons.trending_up_rounded,
          'color': AppColors.of(context).primary,
          'bg': AppColors.of(context).primaryContainer,
          'badgeBg': AppColors.of(context).primaryContainer,
          'badgeColor': AppColors.of(context).primary,
        };
      case 5:
      default:
        return {
          'icon': Icons.school_rounded,
          'color': const Color(0xFFDC2626),
          'bg': const Color(0xFFFEE2E2),
          'badgeBg': const Color(0xFFFEE2F2),
          'badgeColor': const Color(0xFFBE123C),
        };
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0.5,
        leading: const AppBackButton(),
        title: Text(
          'Luyện Dịch IELTS (Song Ngữ)',
          style: Theme.of(context).textTheme.titleLarge!.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.of(context).onSurface,
              ),
        ),
      ),
      body: _loading
          ? const Center(child: CustomLoading())
          : _failed
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('Chưa tải được nội dung luyện dịch.'),
                  TextButton(
                      onPressed: _loadProgress, child: const Text('Thử lại')),
                ]))
              : ResponsiveContent(
                  child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1. Section Header
                      Wrap(
                        runSpacing: AppSpace.s8,
                        alignment: WrapAlignment.spaceBetween,
                        children: [
                          Text(
                            '5 PHẦN LUYỆN DỊCH',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.of(context).onSurfaceVariant,
                                  letterSpacing: 0.6,
                                ),
                          ),
                          Text(
                            '51 chủ đề • 1.700+ câu',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.of(context).primary,
                                ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpace.s12),

                      // 3. Step Cards List (Tap to open exercises for that step)
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: WritingTranslationStepMeta.allSteps.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: AppSpace.s12),
                        itemBuilder: (context, idx) {
                          final meta = WritingTranslationStepMeta.allSteps[idx];
                          final style = _getStepStyle(meta.step);
                          final done = _completedCounts[meta.step] ?? 0;
                          final total = _totalCounts[meta.step] ?? 0;
                          final isCompleted = done > 0 && done >= total;

                          return _buildStepCard(
                            meta: meta,
                            style: style,
                            doneCount: done,
                            totalCount: total,
                            isCompleted: isCompleted,
                          );
                        },
                      ),
                    ],
                  ),
                )),
    );
  }

  Widget _buildStepCard({
    required WritingTranslationStepMeta meta,
    required Map<String, dynamic> style,
    required int doneCount,
    required int totalCount,
    required bool isCompleted,
  }) {
    final IconData icon = style['icon'] as IconData;
    final Color color = style['color'] as Color;
    final Color bg = style['bg'] as Color;
    final Color badgeBg = style['badgeBg'] as Color;
    final Color badgeColor = style['badgeColor'] as Color;
    final double progress =
        totalCount > 0 ? (doneCount / totalCount).clamp(0.0, 1.0) : 0.0;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isCompleted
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
                builder: (context) => WritingTranslationTopicsScreen(
                  stepMeta: meta,
                ),
              ),
            );
            // Reload progress when returning to hub
            _loadProgress();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row: Icon Box + Badges & Stats
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Step Number Icon Box
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(icon,
                          color: color, size: AppDimensions.iconMedium),
                    ),
                    const SizedBox(width: AppSpace.s12),

                    // Title & Badge
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            runSpacing: AppSpace.s8,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2.5),
                                decoration: BoxDecoration(
                                  color: badgeBg,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  meta.badge.toUpperCase(),
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium!
                                      .copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: badgeColor,
                                        letterSpacing: 0.4,
                                      ),
                                ),
                              ),
                              Text(
                                meta.subtitle,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium!
                                    .copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.of(context)
                                          .onSurfaceVariant,
                                    ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            meta.title,
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium!
                                .copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.of(context).onSurface,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Description (Short 1-line)
                Text(
                  meta.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                        color: AppColors.of(context).onSurfaceVariant,
                        height: 1.35,
                      ),
                ),
                const SizedBox(height: AppSpace.s12),

                // Bottom Row: Progress info & CTA Button
                Row(
                  children: [
                    // Progress text
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            runSpacing: AppSpace.s8,
                            children: [
                              Icon(
                                isCompleted
                                    ? Icons.check_circle_rounded
                                    : Icons.edit_note_rounded,
                                size: AppDimensions.iconExtraSmall,
                                color: isCompleted
                                    ? const Color(0xFF16A34A)
                                    : AppColors.of(context).onSurfaceVariant,
                              ),
                              const SizedBox(width: AppSpace.s4),
                              Text(
                                doneCount > 0
                                    ? 'Đã học $doneCount / $totalCount ${meta.step == 5 ? 'đoạn' : 'câu'}'
                                    : '$totalCount ${meta.step == 5 ? 'đoạn essay' : 'câu dịch'}',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall!
                                    .copyWith(
                                      fontWeight: doneCount > 0
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                      color: isCompleted
                                          ? const Color(0xFF16A34A)
                                          : AppColors.of(context)
                                              .onSurfaceVariant,
                                    ),
                              ),
                            ],
                          ),
                          if (totalCount > 0) ...[
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(3),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 4,
                                backgroundColor:
                                    AppColors.of(context).surfaceContainerHigh,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  isCompleted ? const Color(0xFF16A34A) : color,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpace.s16),

                    // Action Button
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: isCompleted ? const Color(0xFFDCFCE7) : bg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Wrap(
                        runSpacing: AppSpace.s8,
                        children: [
                          Text(
                            isCompleted ? 'Ôn lại' : 'Vào học',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: isCompleted
                                      ? const Color(0xFF15803D)
                                      : color,
                                ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: AppDimensions.iconExtraSmall,
                            color:
                                isCompleted ? const Color(0xFF15803D) : color,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
