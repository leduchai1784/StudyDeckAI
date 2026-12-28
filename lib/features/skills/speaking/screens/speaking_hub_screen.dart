import 'dart:async';

import '../../../../shared/responsive/responsive_builder.dart';
import '../../../../app/routes/study_time_tracking.dart';
import '../../../../core/storage/user_scope.dart';
import '../../../../shared/widgets/learn_hub.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kDebugMode, visibleForTesting;
import 'package:go_router/go_router.dart';
import '../../../../app/theme.dart';
import '../data/speaking_forecast_repository.dart';
import '../services/speaking_completion_store.dart';
import '../services/speaking_mode_progress_controller.dart';
import 'speaking_practice_screen.dart';
import '../models/speaking_model.dart';
import 'speaking_part1_compulsory_screen.dart';
import 'speaking_part1_topics_screen.dart';
import 'speaking_part2_3_screen.dart';
import '../../../../shared/widgets/app_back_button.dart';

class SpeakingHubScreen extends StatefulWidget {
  const SpeakingHubScreen({super.key, this.archivedStarterFixture,
    this.archivedRouletteFixture, this.archivedShadowingFixture});
  @visibleForTesting
  final SpeakingTopic? archivedStarterFixture;
  @visibleForTesting
  final WidgetBuilder? archivedRouletteFixture, archivedShadowingFixture;

  @override
  State<SpeakingHubScreen> createState() => _SpeakingHubScreenState();
}

class _SpeakingHubScreenState extends State<SpeakingHubScreen> {
  late final Future<void> _catalog = SpeakingForecastRepository.ensureLoaded();
  bool _openingAi = false;
  bool _openingStarter = false;
  final _starterProgress = SpeakingModeProgressController<SpeakingCompletionCoverage>(
      (lease) => SpeakingCompletionStore(expectedLease: lease).readVerifiedStarterCoverage());

  @override
  void initState() {
    super.initState();
    if (kDebugMode && widget.archivedStarterFixture != null) {
      _starterProgress.addListener(_starterProgressChanged);
      unawaited(_starterProgress.refresh());
    }
  }

  void _starterProgressChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _starterProgress.dispose();
    super.dispose();
  }

  Future<void> _openStarter() async {
    final topic = widget.archivedStarterFixture;
    if (!kDebugMode || topic == null || _openingStarter || !mounted || ModalRoute.of(context)?.isCurrent != true) return;
    final lease = UserScope.instance.capture();
    _openingStarter = true;
    try {
      await Navigator.push<void>(context, MaterialPageRoute(
        settings: activeStudyRouteSettings,
        builder: (_) => SpeakingPracticeScreen(
          topic: topic,
          launchLease: lease,
        ),
      ));
    } finally {
      _openingStarter = false;
      if (mounted) await _starterProgress.refresh();
    }
  }

  String _starterSubtitle() {
    final value = _starterProgress.value;
    final total = widget.archivedStarterFixture?.questions.length ?? 0;
    if (value == null || value.total != total) return 'Chưa xác định · $total câu';
    return 'Đã xác nhận ${value.completed}/$total câu';
  }

  void _openAi() {
    if (!mounted || _openingAi) return;
    final router = GoRouter.of(context);
    final source = GoRouterState.of(context).matchedLocation;
    if (router.routerDelegate.currentConfiguration.last.matchedLocation !=
        source) {
      return;
    }
    // Unlike the native Navigator children, this GoRouter push can receive
    // another tap from the old hub before the destination frame is painted.
    _openingAi = true;
    try {
      router.push<void>('/ai/tools/speaking');
    } finally {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _openingAi = false;
      });
    }
  }

  String _part1Description(List<SpeakingTopic> topics, bool basic) {
    final group =
        topics.where((t) => t.partNumber == 1 && t.isCompulsory == basic);
    if (group.isEmpty) return 'Chưa tải chủ đề';
    final questions = group.fold<int>(0, (sum, t) => sum + t.questions.length);
    return '${group.length} chủ đề · $questions câu';
  }

  String _part23Description(List<SpeakingTopic> topics) {
    final count = topics.where((topic) => topic.partNumber == 2).length;
    return count == 0 ? 'Chưa tải chủ đề' : '$count Cue Card';
  }

  Future<void> _openPart1(Widget screen) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => screen),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    // Observe return from a child even if the initial catalog load failed.
    final routeIsCurrent = ModalRoute.isCurrentOf(context);
    return Scaffold(
      backgroundColor: AppColors.backgroundOf(context),
      appBar: AppBar(
        backgroundColor: AppColors.of(context).surface,
        elevation: 0,
        leading: const AppBackButton(),
        title: Text(
          'Luyện nói IELTS',
          style: Theme.of(context).textTheme.titleLarge!.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.of(context).onSurface,
              ),
        ),
      ),
      body: ResponsiveContent(
          child: SingleChildScrollView(
        padding: EdgeInsets.all(
            AppSpace.pagePadding(MediaQuery.sizeOf(context).width)),
        child: FutureBuilder<void>(
          key: ValueKey(routeIsCurrent),
          future: _catalog,
          builder: (context, _) {
            // A catalog retry can succeed after the hub's initial load failed.
            // Read only the repository's verified cache, including on return.
            final topics = SpeakingForecastRepository.getAllTopics();
            return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Section Title: Kho Đề Thi IELTS
            Text(
              'LUYỆN THEO PHẦN',
              style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurfaceVariant,
                    letterSpacing: 0.8,
                  ),
            ),
            const SizedBox(height: AppSpace.s12),

            // Explicit archived fixture only; never a catalogue lesson.
            if (kDebugMode && widget.archivedStarterFixture != null) ...[
            _buildActionTile(
              context,
              icon: Icons.record_voice_over_outlined,
              iconBgColor: LearnHub.mint,
              iconColor: LearnHub.ink,
              title: 'StudyDeck · Khởi động nói',
              subtitle: _starterSubtitle(),
              onTap: _openStarter,
            ),
            const SizedBox(height: AppSpace.s12),
            ],

            // 1. Part 1 Bắt Buộc Tile
            _buildActionTile(
              context,
              icon: Icons.push_pin_rounded,
              iconBgColor: LearnHub.peach,
              iconColor: AppTheme.tintAmberText,
              title: 'Part 1 · Chủ đề cơ bản',
              subtitle: _part1Description(topics, true),
              onTap: () => _openPart1(
                  const SpeakingPart1CompulsoryScreen()),
            ),
            const SizedBox(height: AppSpace.s12),

            // 2. Part 2 Chủ Đề Tile
            _buildActionTile(
              context,
              icon: Icons.record_voice_over_rounded,
              iconBgColor: LearnHub.sky,
              // Fixed light tint requires the stable dark ink in both themes.
              iconColor: LearnHub.ink,
              title: 'Part 1 · Luyện theo chủ đề',
              subtitle: _part1Description(topics, false),
              onTap: () => _openPart1(const SpeakingPart1TopicsScreen()),
            ),
            const SizedBox(height: AppSpace.s12),

            // 3. Part 3 Tile
            _buildActionTile(
              context,
              icon: Icons.timer_outlined,
              iconBgColor: AppColors.of(context).primaryContainer,
              iconColor: AppColors.of(context).onPrimaryContainer,
              title: 'Part 2–3 · Cue Card và thảo luận',
              subtitle: _part23Description(topics),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (context) => const SpeakingPart23Screen()),
                );
              },
            ),
            const SizedBox(height: AppSpace.s24),

            // 2. Section Title: Chế độ luyện tập
            Text(
              'CHẾ ĐỘ LUYỆN TẬP',
              style: Theme.of(context).textTheme.labelMedium!.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.of(context).onSurfaceVariant,
                    letterSpacing: 0.8,
                  ),
            ),
            const SizedBox(height: AppSpace.s12),

            // Archived modes are not in the live catalogue without a Cloud source.
            if (kDebugMode && widget.archivedRouletteFixture != null) ...[
            _buildActionTile(
              context,
              icon: Icons.casino_rounded,
              iconBgColor: AppColors.of(context).primaryContainer,
              iconColor: AppColors.of(context).primary,
              title: 'Vòng quay chủ đề',
              subtitle: 'Rút thẻ ngẫu nhiên',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: widget.archivedRouletteFixture!),
                );
              },
            ),
            const SizedBox(height: AppSpace.s12),
            ],

            if (kDebugMode && widget.archivedShadowingFixture != null) ...[
            _buildActionTile(
              context,
              icon: Icons.graphic_eq_rounded,
              iconBgColor: AppTheme.tintAmberBg,
              iconColor: AppTheme.tintAmberText,
              title: 'Luyện Shadowing',
              subtitle: 'Nghe và nói theo',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: widget.archivedShadowingFixture!),
                );
              },
            ),
            const SizedBox(height: AppSpace.s12),
            ],

            _buildActionTile(
              context,
              icon: Icons.psychology_rounded,
              iconBgColor: const Color(0xFFECFDF5),
              iconColor: AppTheme.tintGreenText,
              title: 'Chấm Speaking AI',
              subtitle: 'Chưa khả dụng',
              onTap: _openAi,
            ),
            const SizedBox(height: 36),
          ],
            );
          },
        ),
      )),
    );
  }

  Widget _buildActionTile(
    BuildContext context, {
    required IconData icon,
    required Color iconBgColor,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    return Semantics(
      button: true,
      child: Container(
        decoration: LearnHub.surface(context, radius: AppRadius.card),
        height: 20 + scaler.scale(16) * 2.8 + scaler.scale(13) * 1.4,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.card),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(children: [
                CircleAvatar(
                    backgroundColor: iconBgColor,
                    child: Icon(icon, color: iconColor)),
                const SizedBox(width: 10),
                Expanded(
                    child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.titleMedium!
                            .copyWith(fontSize: 16, height: 1.4)),
                    const SizedBox(height: 4),
                    Text(subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.bodyMedium!
                            .copyWith(fontSize: 13, height: 1.4)),
                  ],
                )),
                const Icon(Icons.chevron_right, size: 18),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
