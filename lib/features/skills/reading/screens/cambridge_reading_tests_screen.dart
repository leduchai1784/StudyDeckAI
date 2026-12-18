import '../../../../core/widgets/custom_loading.dart';
import '../../../../shared/responsive/responsive_builder.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/theme.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../models/reading_test_model.dart';
import '../models/reading_result_model.dart';
import '../services/reading_progress_service.dart';

class CambridgeReadingTestsScreen extends StatefulWidget {
  final int volume;
  final List<ReadingTest> tests;

  const CambridgeReadingTestsScreen({
    super.key,
    required this.volume,
    required this.tests,
  });

  @override
  State<CambridgeReadingTestsScreen> createState() =>
      _CambridgeReadingTestsScreenState();
}

class _CambridgeReadingTestsScreenState
    extends State<CambridgeReadingTestsScreen> {
  final ReadingProgressService _progressService = ReadingProgressService();
  Map<String, ReadingTestResult> _resultsMap = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadResults();
  }

  Future<void> _loadResults() async {
    final allResults = await _progressService.getAllResults();
    final Map<String, ReadingTestResult> map = {};
    for (final r in allResults) {
      map[r.testId] = r;
    }
    if (mounted) {
      setState(() {
        _resultsMap = map;
        _isLoading = false;
      });
    }
  }

  Color _getVolumeColor(int vol) {
    switch (vol % 6) {
      case 0:
        return AppColors.of(context).primary; // Navy
      case 1:
        return const Color(0xFF0D9488); // Teal
      case 2:
        return AppColors.of(context).primary; // Blue
      case 3:
        return AppColors.of(context).primary; // Teal
      case 4:
        return const Color(0xFFD97706); // Amber
      case 5:
      default:
        return const Color(0xFFE11D48); // Rose
    }
  }

  Color _getVolumeBgColor(int vol) {
    switch (vol % 6) {
      case 0:
        return AppColors.of(context).primaryContainer;
      case 1:
        return const Color(0xFFF0FDFA);
      case 2:
        return AppColors.of(context).primaryContainer;
      case 3:
        return AppColors.of(context).primaryContainer;
      case 4:
        return const Color(0xFFFFFBEB);
      case 5:
      default:
        return const Color(0xFFFFF1F2);
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeColor = _getVolumeColor(widget.volume);
    final themeBg = _getVolumeBgColor(widget.volume);

    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0.5,
        leading: const AppBackButton(),
        title: Text(
          'Cambridge IELTS ${widget.volume}',
          style: Theme.of(context).textTheme.titleLarge!.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.of(context).onSurface,
              ),
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 14),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: themeBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: themeColor.withValues(alpha: 0.2)),
            ),
            child: Wrap(
              runSpacing: AppSpace.s8,
              children: [
                Icon(Icons.menu_book_rounded,
                    size: AppDimensions.iconExtraSmall, color: themeColor),
                const SizedBox(width: 5),
                Text(
                  '${widget.tests.length} Bài Test',
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: themeColor,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: ResponsiveContent(
          reading: true,
          child: _isLoading
              ? Center(
                  child: CustomLoading(color: AppColors.of(context).primary),
                )
              : SingleChildScrollView(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header danh sách đề thi
                      Wrap(
                        runSpacing: AppSpace.s8,
                        alignment: WrapAlignment.spaceBetween,
                        children: [
                          Wrap(
                            runSpacing: AppSpace.s8,
                            children: [
                              Icon(
                                Icons.menu_book_rounded,
                                size: AppDimensions.iconSmall,
                                color: AppColors.of(context).primary,
                              ),
                              const SizedBox(width: AppSpace.s8),
                              Text(
                                'CÁC BÀI TEST TRONG BỘ',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall!
                                    .copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.of(context)
                                          .onSurfaceVariant,
                                      letterSpacing: 0.6,
                                    ),
                              ),
                            ],
                          ),
                          Text(
                            '${widget.tests.length} đề khả dụng',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.of(context).onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpace.s12),

                      // Danh sách các bài test
                      ...widget.tests.map((test) => _buildTestCard(test)),
                      const SizedBox(height: AppSpace.s24),
                    ],
                  ),
                )),
    );
  }

  Widget _buildTestCard(ReadingTest test) {
    final result = _resultsMap[test.id];
    final bool isCompleted = result != null;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isCompleted
              ? const Color(0xFF86EFAC)
              : AppColors.of(context).outlineVariant,
          width: isCompleted ? 1.4 : 1.0,
        ),
        boxShadow: const [
          AppColors.cardShadow,
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header badges
          Wrap(
            runSpacing: AppSpace.s8,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F8F0),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'THI THẬT',
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF059669),
                      ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: AppTheme.tintIndigoBg,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  test.bookSeries.toUpperCase(),
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).primary,
                      ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.of(context).surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  test.bandTarget,
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.of(context).onSurfaceVariant,
                      ),
                ),
              ),
              if (isCompleted)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDCFCE7),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Wrap(
                    runSpacing: AppSpace.s8,
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        size: AppDimensions.iconExtraSmall,
                        color: Color(0xFF16A34A),
                      ),
                      const SizedBox(width: AppSpace.s4),
                      Text(
                        'Band ${result.bandScore.toStringAsFixed(1)}',
                        style:
                            Theme.of(context).textTheme.labelMedium!.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFF15803D),
                                ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),

          // Title
          Text(
            test.title,
            style: Theme.of(context).textTheme.titleMedium!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.of(context).onSurface,
                ),
          ),
          const SizedBox(height: AppSpace.s8),

          // Passages preview
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: List.generate(test.passages.length, (pIdx) {
              final p = test.passages[pIdx];
              return Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Row(
                  children: [
                    Text(
                      'Part ${p.partNumber}: ',
                      style: Theme.of(context).textTheme.labelMedium!.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.of(context).onSurfaceVariant,
                          ),
                    ),
                    Expanded(
                      child: Text(
                        p.title,
                        style: Theme.of(context).textTheme.bodySmall!.copyWith(
                              color: AppColors.of(context).onSurfaceVariant,
                            ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
          const SizedBox(height: AppSpace.s12),
          Divider(height: 1, color: AppColors.of(context).surfaceContainerHigh),
          const SizedBox(height: AppSpace.s12),

          // Bottom Stats & Action Button
          Wrap(
            runSpacing: AppSpace.s8,
            children: [
              Icon(Icons.help_outline_rounded,
                  size: AppDimensions.iconExtraSmall,
                  color: AppColors.of(context).onSurfaceVariant),
              const SizedBox(width: AppSpace.s4),
              Text(
                '${test.totalQuestions} câu',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall!
                    .copyWith(color: AppColors.of(context).onSurfaceVariant),
              ),
              const SizedBox(width: AppSpace.s12),
              Icon(Icons.timer_outlined,
                  size: AppDimensions.iconExtraSmall,
                  color: AppColors.of(context).onSurfaceVariant),
              const SizedBox(width: AppSpace.s4),
              Text(
                '${test.durationMinutes} phút',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall!
                    .copyWith(color: AppColors.of(context).onSurfaceVariant),
              ),
              ElevatedButton.icon(
                onPressed: () async {
                  await context.push(
                    '/reading/practice',
                    extra: {'test': test},
                  );
                  _loadResults();
                },
                icon: Icon(
                  isCompleted
                      ? Icons.refresh_rounded
                      : Icons.play_arrow_rounded,
                  size: AppDimensions.iconExtraSmall,
                ),
                label: Text(isCompleted ? 'Làm lại' : 'Làm bài ngay'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.of(context).primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.button),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
