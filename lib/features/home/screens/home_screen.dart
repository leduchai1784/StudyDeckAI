import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../app/theme.dart';
import '../../../core/network/supabase_service.dart';
import '../../../core/storage/user_scope.dart';
import '../../../services/flashcard_progress_service.dart';
import '../../../services/roadmap_progress_service.dart';
import '../../../services/user_service.dart';
import '../../../services/survey_service.dart';
import '../../../shared/utils/avatar_helper.dart';
import '../../../models/user_deck_progress.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/stitch_bento_card.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _users = UserService();
  final _progress = FlashcardProgressService();
  final _roadmap = RoadmapProgressService();
  final _lease = UserScope.instance.capture();
  StreamSubscription<AuthState>? _subscription;
  HomeSnapshot? _data;
  bool _loading = true;
  bool _error = false;
  int _version = 0;
  @override
  void initState() {
    super.initState();
    _load();
    _subscription =
        SupabaseService.instance.auth.onAuthStateChange.listen((state) {
      if (state.event == AuthChangeEvent.userUpdated && _lease.isCurrent) {
        _load();
      }
    }, onError: (Object _) {});
  }

  @override
  void dispose() {
    _subscription?.cancel();
    ++_version;
    super.dispose();
  }

  Future<void> _load() async {
    if (!_lease.isCurrent) return;
    final version = ++_version;
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      String? name, avatar;
      final response = await _users.getUserInfo();
      if (response['success'] == true) {
        final profile = _users.parseUserData(response);
        name = (profile?['full_name'] ?? profile?['name']) as String?;
        avatar = profile?['avatar'] as String?;
      } else {
        final cached = await _users.cachedPresentation();
        name = cached['user_name'];
        avatar = cached['user_avatar'];
      }
      final streak = await _progress.getStreakDays();
      final roadmap =
          await _roadmap.getDailyGoalSummary(includeNextLesson: false);
      // Counts do not require preloading the entire vocabulary asset catalog.
      final due = await _progress.getGlobalDueFlashcardsSummary();
      final decks = await _progress.getAllDeckProgress();
      final active = decks.values
          .where((d) => d.status == DeckStatus.inProgress)
          .toList()
        ..sort((a, b) => (b.lastStudiedAt ?? DateTime(1970))
            .compareTo(a.lastStudiedAt ?? DateTime(1970)));
      if (!mounted || !_lease.isCurrent || version != _version) return;
      setState(() => _data = HomeSnapshot(
          name: name,
          avatar: avatar,
          goal: SurveyService().draft?.answers[SurveyStep.goal]?.title,
          streak: streak,
          roadmap: roadmap,
          dueCount: due.totalDueCount,
          continuingDeck: active.isEmpty ? null : active.first.deckId));
    } catch (_) {
      if (mounted && _lease.isCurrent && version == _version) {
        setState(() => _error = true);
      }
    } finally {
      if (mounted && _lease.isCurrent && version == _version) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => LearningPage(
      title: 'Trang chủ',
      showAppBar: false,
      onRefresh: _load,
      children: _loading
          ? [
              LearningStatePanel(
                  kind: _data == null
                      ? LearningStateKind.loading
                      : LearningStateKind.refreshing)
            ]
          : _error
              ? [
                  LearningStatePanel(
                      kind: LearningStateKind.error, onRetry: _load)
                ]
              : _data == null
                  ? [const LearningStatePanel(kind: LearningStateKind.empty)]
                  : [HomeFoundation(data: _data!)]);
}

class HomeSnapshot {
  const HomeSnapshot(
      {this.name,
      this.avatar,
      this.goal,
      required this.streak,
      required this.roadmap,
      required this.dueCount,
      this.continuingDeck});
  final String? name;
  final String? avatar, goal;
  final int streak;
  final RoadmapDailyGoalSummary roadmap;
  final int dueCount;
  final String? continuingDeck;
}

class HomeFoundation extends StatelessWidget {
  const HomeFoundation({super.key, required this.data});
  final HomeSnapshot data;
  @override
  Widget build(BuildContext context) {
    final r = data.roadmap;
    final type = Theme.of(context).textTheme;
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Chào buổi sáng'
        : hour < 18
            ? 'Chào buổi chiều'
            : 'Chào buổi tối';
    final name = data.name?.trim();
    final image = AvatarHelper.imageProvider(data.avatar);
    final hasContinuing = data.continuingDeck != null;
    final hasReview = data.dueCount > 0;
    void startLearning() {
      if (hasContinuing || hasReview) {
        context.push('/flashcards');
      } else {
        context.go('/learning');
      }
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(greeting, style: type.bodyMedium),
          const SizedBox(height: AppSpace.s4),
          Text('Xin chào, ${name?.isNotEmpty == true ? name : 'bạn'}!',
              style: type.headlineSmall),
        ])),
        const SizedBox(width: AppSpace.s12),
        IconButton(
          tooltip: 'Cài đặt',
          onPressed: () => context.push('/settings'),
          icon: CircleAvatar(
            radius: AppDimensions.avatarMedium / 2,
            backgroundColor: AppTheme.primaryContainer,
            backgroundImage: image,
            child: image == null
                ? Text(
                    name?.isNotEmpty == true
                        ? name!.characters.first.toUpperCase()
                        : 'S',
                    style: type.titleMedium!.copyWith(color: AppTheme.primary))
                : null,
          ),
        ),
      ]),
      const SizedBox(height: AppSpace.s16),
      Card(
          child: Padding(
        padding: const EdgeInsets.all(AppSpace.s12),
        child: Row(children: [
          const Icon(Icons.track_changes_outlined,
              size: AppDimensions.iconSmall, color: AppTheme.primary),
          const SizedBox(width: AppSpace.s8),
          Expanded(
              child: Text(data.goal ?? 'Mục tiêu: ${r.targetLessons} bài/ngày',
                  style: type.titleSmall)),
          const SizedBox(width: AppSpace.s12),
          Expanded(
              child: Text('${r.timeGoalLabel}/ngày',
                  textAlign: TextAlign.end,
                  style: type.labelLarge!.copyWith(color: AppTheme.primary))),
        ]),
      )),
      const LearningSection('Hôm nay học gì?'),
      Card(
          color: AppTheme.primary,
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.s16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Mục tiêu theo thời gian đã chọn',
                      style: type.labelMedium!
                          .copyWith(color: AppTheme.onPrimary)),
                  const SizedBox(height: AppSpace.s8),
                  Text(
                      hasContinuing
                          ? 'Tiếp tục bộ thẻ đang học'
                          : hasReview
                              ? 'Ôn lại từ vựng đến hạn'
                              : 'Tiếp tục hành trình học',
                      style:
                          type.titleLarge!.copyWith(color: AppTheme.onPrimary)),
                  const SizedBox(height: AppSpace.s8),
                  Text(
                      '${r.completedLessons}/${r.targetLessons} bài học đã hoàn thành',
                      style:
                          type.bodyMedium!.copyWith(color: AppTheme.onPrimary)),
                  const SizedBox(height: AppSpace.s12),
                  Semantics(
                      label: 'Tiến độ mục tiêu bài học hôm nay',
                      value: '${r.completedLessons} trên ${r.targetLessons}',
                      child: LinearProgressIndicator(
                          value: r.progressPercent.clamp(0, 1),
                          minHeight: 6,
                          color: AppTheme.onPrimary,
                          backgroundColor:
                              AppTheme.onPrimary.withValues(alpha: .25),
                          borderRadius:
                              BorderRadius.circular(AppRadius.small))),
                  const SizedBox(height: AppSpace.s16),
                  FilledButton(
                    onPressed: startLearning,
                    style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.surface,
                        foregroundColor: AppTheme.primary),
                    child: const Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: AppSpace.s8,
                        children: [
                          Text('Bắt đầu học'),
                          Icon(Icons.arrow_forward_rounded,
                              size: AppDimensions.iconSmall)
                        ]),
                  ),
                ]),
          )),
      LearningSection('Tiếp tục học',
          action: TextButton(
              onPressed: () => context.push('/flashcards'),
              child: const Text('Xem tất cả'))),
      if (hasContinuing)
        StitchBentoCard(
            margin: EdgeInsets.zero,
            icon: Icons.bookmark_outline,
            title: 'Bộ ${data.continuingDeck}',
            description: 'Tiếp tục từ tiến độ đã lưu của bạn.',
            iconBackgroundColor: AppTheme.tintGreenBg,
            iconColor: AppTheme.tintGreenText,
            onTap: () => context.push('/flashcards'),
            showArrow: true)
      else
        Text('Bạn chưa có bộ thẻ đang học dở.', style: type.bodyMedium),
      const LearningSection('Ôn tập hôm nay'),
      if (hasReview)
        StitchBentoCard(
            margin: EdgeInsets.zero,
            icon: Icons.style_outlined,
            title: 'Flashcards đến hạn',
            description: '${data.dueCount} thẻ cần ôn tập',
            iconBackgroundColor: AppTheme.primaryContainer,
            iconColor: AppTheme.primary,
            onTap: () => context.push('/flashcards'),
            showArrow: true)
      else
        Text('Không có flashcard đến hạn hôm nay.', style: type.bodyMedium),
      const LearningSection('AI đề xuất'),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.auto_awesome_outlined,
            size: AppDimensions.iconMedium, color: AppTheme.primary),
        const SizedBox(width: AppSpace.s12),
        Expanded(
            child: Text(
                'Chưa có đề xuất cá nhân hóa. Tính năng AI hiện chưa khả dụng.',
                style: type.bodyMedium)),
      ]),
      Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
              onPressed: () => context.go('/ai'),
              child: const Text('Không gian AI'))),
      const LearningSection('Tiến độ của bạn'),
      LearningGrid(compact: true, children: [
        LearningStat(
            compact: true,
            label: 'Chuỗi ngày học',
            value: '${data.streak} ngày',
            icon: Icons.local_fire_department_outlined),
        LearningStat(
            compact: true,
            label: 'Mục tiêu hôm nay',
            value: '${r.completedLessons}/${r.targetLessons} bài',
            icon: Icons.task_alt),
      ]),
    ]);
  }
}
