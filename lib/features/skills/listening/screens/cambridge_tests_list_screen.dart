import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../app/routes/study_time_tracking.dart';
import '../../../../core/storage/user_scope.dart';
import '../../../../services/listening_service.dart';
import 'package:flutter/material.dart';
import '../../../../app/theme.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../models/listening_test_model.dart';
import 'listening_test_screen.dart';
import 'listening_full_exam_screen.dart';
import '../data/listening_full_exam_repository.dart';
import '../models/listening_full_exam.dart';

class CambridgeTestsListScreen extends StatelessWidget {
  final int volume;
  final List<ListeningTest> tests;

  const CambridgeTestsListScreen({
    super.key,
    required this.volume,
    required this.tests,
  });

  Color _getVolumeColor(int vol) {
    switch (vol % 6) {
      case 0:
        return const Color(0xFF293344); // Navy
      case 1:
        return const Color(0xFF0D9488); // Teal
      case 2:
        return const Color(0xFF2563EB); // Blue
      case 3:
        return const Color(0xFF136276); // Teal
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
        return const Color(0xFFD6EFF5);
      case 1:
        return const Color(0xFFF0FDFA);
      case 2:
        return const Color(0xFFEFF6FF);
      case 3:
        return const Color(0xFFD6EFF5);
      case 4:
        return const Color(0xFFFFFBEB);
      case 5:
      default:
        return const Color(0xFFFFF1F2);
    }
  }

  String _formatSubtitle(ListeningTest test) {
    switch (test.id) {
      case 'cam10_test1':
        return 'Part 1 - 4 • Du lịch California & CLB Thể thao LP';
      case 'cam10_test2':
        return 'Part 1 - 4 • Khảo sát giao thông & Thám hiểm Heyerdahl';
      case 'cam10_test3':
        return 'Part 1 - 4 • Nhà trẻ Early Learning & Bảo tồn cá heo';
      case 'cam10_test4':
        return 'Part 1 - 4 • Xây dựng Thorndyke & Công nghệ Nano';
      case 'cam11_test1':
        return 'Part 1 - 4 • Thuê hội trường Moonfleet & Nông trại Fiddy';
      case 'cam11_test2':
        return 'Part 1 - 4 • Hội đồng thanh niên & Thực địa Rocky Bay';
      case 'cam11_test3':
        return 'Part 1 - 4 • Hoạt động Burnham & Thị trấn Barford';
      case 'cam11_test4':
        return 'Part 1 - 4 • Lễ hội mùa hè & Giảm thiểu CO₂ trong đất';
      case 'cam20_test1':
        return 'Part 1 - 4 • Gợi ý nhà hàng & Xưởng gốm Adelman';
      default:
        return test.subtitle.isNotEmpty
            ? test.subtitle
            : 'Part 1 - 4 • Đầy đủ 40 câu hỏi tiêu chuẩn';
    }
  }

  String _getQuestionSummary(ListeningTest test) {
    final total = test.totalQuestions;
    return total > 0 ? '$total câu hỏi' : 'Bản nghe & câu hỏi';
  }

  @override
  Widget build(BuildContext context) {
    final themeColor = _getVolumeColor(volume);
    final themeBg = _getVolumeBgColor(volume);

    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0.5,
        leading: const AppBackButton(),
        title: Text(
          volume <= 0 ? 'Bài Nghe Bổ Trợ' : 'Cambridge IELTS $volume',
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
                Icon(Icons.assignment_outlined,
                    size: AppDimensions.iconExtraSmall, color: themeColor),
                const SizedBox(width: 5),
                Text(
                  '${tests.length} Bài Test',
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
          child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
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
                      Icons.headphones_rounded,
                      size: AppDimensions.iconSmall,
                      color: AppColors.of(context).primary,
                    ),
                    const SizedBox(width: AppSpace.s8),
                    Text(
                      'CÁC BÀI TEST TRONG BỘ',
                      style: Theme.of(context).textTheme.titleSmall!.copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppColors.of(context).onSurfaceVariant,
                            letterSpacing: 0.6,
                          ),
                    ),
                  ],
                ),
                Text(
                  '${tests.length} đề khả dụng',
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.w500,
                        color: AppColors.of(context).onSurfaceVariant,
                      ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s12),

            // Danh sách các bài test
            ...tests.map((test) => _buildTestCard(context, test)),
            const SizedBox(height: AppSpace.s24),
          ],
        ),
      )),
    );
  }

  Widget _buildTestCard(BuildContext context, ListeningTest test) {
    final formattedSubtitle = _formatSubtitle(test);
    final questionSummary = _getQuestionSummary(test);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: BorderRadius.circular(12),
        border:
            Border.all(color: AppColors.of(context).outlineVariant, width: 1.0),
        boxShadow: const [
          AppColors.cardShadow,
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Tags & View stats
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
                  'THAM KHẢO',
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF059669),
                      ),
                ),
              ),
              const SizedBox(width: AppSpace.s8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.of(context).primaryContainer,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  test.bandTarget,
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.of(context).primary,
                      ),
                ),
              ),
              Icon(Icons.quiz_outlined,
                  size: AppDimensions.iconExtraSmall,
                  color: AppColors.of(context).onSurfaceVariant),
              const SizedBox(width: AppSpace.s4),
              Text(
                questionSummary,
                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                      fontWeight: FontWeight.w500,
                      color: AppColors.of(context).onSurfaceVariant,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Title
          Text(
            test.title,
            style: Theme.of(context).textTheme.titleLarge!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.of(context).onSurface,
                ),
          ),
          const SizedBox(height: AppSpace.s4),

          // Subtitle
          Text(
            formattedSubtitle,
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
                  color: AppColors.of(context).onSurfaceVariant,
                  height: 1.3,
                ),
          ),
          const SizedBox(height: 14),

          // The public catalog is reference-only. The distinct secure route is
          // visible only for an exact authenticated server release.
          Row(
            children: [
              // Nút 1: Luyện tập (Outlined)
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        settings: activeStudyRouteSettings,
                        builder: (context) => ListeningTestScreen(
                          test: test,
                          isRealTest: false,
                        ),
                      ),
                    );
                  },
                  icon: Icon(
                    Icons.format_list_bulleted_rounded,
                    size: AppDimensions.iconExtraSmall,
                    color: AppColors.of(context).primary,
                  ),
                  label: Text(
                    'Luyện tập',
                    style: Theme.of(context).textTheme.titleSmall!.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppColors.of(context).primary,
                        ),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    backgroundColor: AppColors.of(context).surfaceContainerLow,
                    side: BorderSide(
                        color: AppColors.of(context).outline, width: 1.0),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.button),
                    ),
                    elevation: 0,
                  ),
                ),
              ),

            ],
          ),
          if (test.id == ListeningFullExam.candidate)
            _ListeningScoredEntry(key: ValueKey(test.id), title: test.title),
        ],
      ),
    );
  }
}


/// No scoreable CTA until the current learner's exact server release is
/// available. Public reference cards and their practice route are unchanged.
class _ListeningScoredEntry extends StatefulWidget {
  const _ListeningScoredEntry({super.key, required this.title});
  final String title;

  @override
  State<_ListeningScoredEntry> createState() => _ListeningScoredEntryState();
}

class _ListeningScoredEntryState extends State<_ListeningScoredEntry> {
  late Future<ListeningFullExamRepository?> _ready;

  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_ownerChanged);
    _ready = _check();
  }

  Future<ListeningFullExamRepository?> _check() async {
    if (UserScope.instance.owner == null) return null;
    try {
      final repository = ListeningFullExamRepository(ListeningService.effective.client);
      if (await repository.available() && repository.lease.isCurrent) {
        return repository;
      }
    } catch (_) {
      // Older backend or unavailable account: reference-only.
    }
    return null;
  }

  void _ownerChanged() {
    if (!mounted) return;
    final next = _check();
    setState(() {
      _ready = next;
    });
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_ownerChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<ListeningFullExamRepository?>(
        future: _ready,
        builder: (context, snapshot) {
          final repository = snapshot.data;
          if (snapshot.connectionState != ConnectionState.done ||
              repository == null || !repository.lease.isCurrent) {
            return const SizedBox.shrink();
          }
          return Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  if (!repository.lease.isCurrent) return;
                  Navigator.of(context).push(MaterialPageRoute<void>(
                    settings: activeStudyRouteSettings,
                    builder: (_) => ListeningFullExamScreen(
                      title: widget.title,
                      repository: repository,
                    ),
                  ));
                },
                child: const Text('Làm bài chấm điểm (40 câu)'),
              ),
            ),
          );
        },
      );
}
