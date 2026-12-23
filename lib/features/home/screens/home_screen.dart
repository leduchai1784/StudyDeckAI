import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/theme.dart';
import '../../../shared/widgets/learn_hub.dart';
import '../../../core/network/supabase_service.dart';
import '../../../core/storage/user_scope.dart';
import '../../../services/flashcard_progress_service.dart';
import '../../../services/roadmap_progress_service.dart';
import '../../../services/user_service.dart';
import '../../../services/roadmap_preferences_service.dart';
import '../../../services/first_lesson_service.dart';
import '../../../services/entry_check_service.dart';
import '../../../services/recommendation_service.dart';
import '../../../shared/utils/avatar_helper.dart';
import '../../../models/user_deck_progress.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/entry_check_shortcut.dart';
import '../../release_pilot/screens/release_pilot_hub.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _users = UserService();
  final _progress = FlashcardProgressService();
  final _roadmap = RoadmapProgressService();
  final _preferences = RoadmapPreferencesService();
  final _lease = UserScope.instance.capture();
  StreamSubscription<AuthState>? _subscription;
  HomeSnapshot? _data;
  bool _loading = true;
  bool _error = false;
  int _version = 0;
  @override
  void initState() {
    super.initState();
    RoadmapPreferencesService.changes.addListener(_onRoadmapChanged);
    _load();
    _subscription = SupabaseService.instance.auth.onAuthStateChange.listen((
      state,
    ) {
      if (state.event == AuthChangeEvent.userUpdated && _lease.isCurrent) {
        _load();
      }
    }, onError: (Object _) {});
  }

  void _onRoadmapChanged() {
    if (mounted && _lease.isCurrent) _load();
  }

  @override
  void dispose() {
    RoadmapPreferencesService.changes.removeListener(_onRoadmapChanged);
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
      final preferences = await _preferences.load();
      final roadmap = await _roadmap.getDailyGoalSummary(
        preferences: preferences,
        includeNextLesson: false,
      );
      // Counts do not require preloading the entire vocabulary asset catalog.
      final due = await _progress.getGlobalDueFlashcardsSummary();
      final decks = await _progress.getAllDeckProgress();
      final active =
          decks.values.where((d) => d.status == DeckStatus.inProgress).toList()
            ..sort(
              (a, b) => (b.lastStudiedAt ?? DateTime(1970)).compareTo(
                a.lastStudiedAt ?? DateTime(1970),
              ),
            );
      final entryCheck = await EntryCheckService().load().catchError(
            (_) => null,
          );
      final priority = preferences.surveyPriority;
      final goal = preferences.goal;
      final suggestion = await RecommendationService().suggest(
        entryCheck: entryCheck,
        priority: priority,
        goal: goal,
        studyMinutes: preferences.minutes,
        roadmapSkills: preferences.savedSkills,
        hasContinuing: active.isNotEmpty,
        dueCount: due.totalDueCount,
      );
      if (!mounted || !_lease.isCurrent || version != _version) return;
      setState(
        () => _data = HomeSnapshot(
          name: name,
          avatar: avatar,
          goal: goal,
          warmup: entryCheck?.isComplete != true &&
              (goal == null || goal.trim().isEmpty) &&
              preferences.skills.isEmpty &&
              preferences.minutes == null,
          streak: streak,
          roadmap: roadmap,
          firstLesson: suggestion?.lesson,
          entryCheckReason: suggestion?.reason,
          entryCheckAvailable: entryCheck != null && !entryCheck.isComplete,
          dueCount: due.totalDueCount,
          continuingDeck: active.isEmpty ? null : active.first.deckId,
          continuingIndex: active.isEmpty ? 0 : active.first.lastStudiedIndex,
        ),
      );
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
                      : LearningStateKind.refreshing,
                ),
              ]
            : _error
                ? [
                    LearningStatePanel(
                        kind: LearningStateKind.error, onRetry: _load)
                  ]
                : _data == null
                    ? [const LearningStatePanel(kind: LearningStateKind.empty)]
                    : [HomeFoundation(data: _data!, onActivityReturned: _load)],
      );
}

class HomeSnapshot {
  const HomeSnapshot({
    this.name,
    this.avatar,
    this.goal,
    this.warmup = false,
    required this.streak,
    required this.roadmap,
    required this.dueCount,
    this.continuingDeck,
    this.firstLesson,
    this.entryCheckReason,
    this.entryCheckAvailable = false,
    this.continuingIndex = 0,
  });
  final String? name;
  final String? avatar, goal;
  final bool warmup;
  final int streak;
  final RoadmapDailyGoalSummary roadmap;
  final int dueCount;
  final String? continuingDeck;
  final int continuingIndex;
  final FirstLessonSuggestion? firstLesson;
  final String? entryCheckReason;
  final bool entryCheckAvailable;
}

class HomeFoundation extends StatelessWidget {
  const HomeFoundation({
    super.key,
    required this.data,
    this.onActivityReturned,
  });
  final HomeSnapshot data;
  final Future<void> Function()? onActivityReturned;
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
    final firstLesson = !hasContinuing && !hasReview ? data.firstLesson : null;
    final primaryAction = hasContinuing
        ? 'Học tiếp'
        : hasReview
            ? 'Ôn ngay'
            : firstLesson != null
                ? 'Học bài này'
                : 'Chọn bài';
    final showReviewShortcut = hasContinuing || !hasReview;

    Future<void> openCards({required bool due}) async {
      await context.push(
        '/flashcard-review',
        extra: {
          'level': due ? 'SM2_REVIEW' : data.continuingDeck!,
          'levelTitle': due ? 'Ôn đến hạn' : 'Bộ ${data.continuingDeck}',
          'mode': due ? 'smart_review' : 'study',
          'startIndex': due ? 0 : data.continuingIndex,
        },
      );
      if (context.mounted) await onActivityReturned?.call();
    }

    void startLearning() {
      if (hasContinuing) {
        openCards(due: false);
      } else if (hasReview) {
        openCards(due: true);
      } else if (firstLesson != null) {
        context.push(firstLesson.route, extra: firstLesson.extra).then((_) {
          if (context.mounted) onActivityReturned?.call();
        });
      } else {
        context.go('/learning');
      }
    }

    final colors = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LearningPageHeader(
          eyebrow: greeting,
          title: 'Xin chào, ${name?.isNotEmpty == true ? name : 'bạn'}!',
          action: IconButton(
            tooltip: 'Cài đặt',
            onPressed: () => context.push('/settings'),
            icon: CircleAvatar(
              radius: AppDimensions.avatarMedium / 2,
              backgroundColor: colors.surfaceContainerHighest,
              backgroundImage: image,
              child: image == null
                  ? Text(
                      name?.isNotEmpty == true
                          ? name!.characters.first.toUpperCase()
                          : 'S',
                      style: type.titleMedium!.copyWith(
                        color: colors.onSurface,
                      ),
                    )
                  : null,
            ),
          ),
        ),
        const ReleasePilotShortcut(),
        const SizedBox(height: AppSpace.s20),
        DecoratedBox(
          decoration: LearnHub.surface(context, depth: 5, radius: 20),
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.s20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: AppSpace.s8,
                  runSpacing: AppSpace.s8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(AppSpace.s8),
                      decoration: BoxDecoration(
                        color: LearnHub.gold,
                        borderRadius: BorderRadius.circular(AppRadius.small),
                      ),
                      child: const Icon(
                        Icons.wb_sunny_outlined,
                        color: LearnHub.ink,
                        size: 20,
                      ),
                    ),
                    Text(
                      'Hôm nay học gì?',
                      style: type.labelLarge!.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.s16),
                Text(
                  hasContinuing
                      ? 'Tiếp tục bộ thẻ đang học'
                      : hasReview
                          ? 'Ôn lại từ vựng đến hạn'
                          : firstLesson != null && data.warmup
                              ? 'Thử một bài khởi động'
                              : firstLesson?.title ??
                                  'Tự chọn bài trong Học tập',
                  style: type.headlineSmall!.copyWith(color: colors.onSurface),
                ),
                const SizedBox(height: AppSpace.s8),
                Text(
                  hasContinuing
                      ? 'Bộ ${data.continuingDeck} · Tiếp nối từ vị trí đã lưu.'
                      : hasReview
                          ? '${data.dueCount} thẻ đến hạn đang chờ bạn ôn lại.'
                          : data.entryCheckReason ??
                              (firstLesson != null
                                  ? 'Bắt đầu với một bài học trong thư viện.'
                                  : 'Khám phá học liệu và chọn nội dung bạn muốn học.'),
                  style: type.bodyMedium!.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                if (data.goal?.trim().isNotEmpty == true ||
                    r.targetLessons > 0) ...[
                  const SizedBox(height: AppSpace.s16),
                  Wrap(
                    spacing: AppSpace.s8,
                    runSpacing: AppSpace.s8,
                    children: [
                      if (data.goal?.trim().isNotEmpty == true)
                        _HomeLabel(
                          icon: Icons.track_changes_outlined,
                          text: data.goal!,
                        ),
                      if (r.targetLessons > 0)
                        _HomeLabel(
                          icon: Icons.schedule_outlined,
                          text: '${r.timeGoalLabel}/ngày',
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: AppSpace.s20),
                HubAction(primaryAction, onPressed: startLearning),
                if (!hasContinuing && !hasReview && firstLesson != null) ...[
                  const SizedBox(height: 12),
                  HubAction(
                    'Tự chọn bài',
                    secondary: true,
                    onPressed: () => context.go('/learning'),
                  ),
                ],
              ],
            ),
          ),
        ),
        const LearningSection('Hôm nay của bạn'),
        DecoratedBox(
          decoration: LearnHub.surface(context),
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.s16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LearningGrid(
                  compact: true,
                  children: [
                    _HomeMetric(
                      icon: Icons.task_alt_rounded,
                      color: LearnHub.ink,
                      backgroundColor: LearnHub.mint,
                      value: r.targetLessons > 0
                          ? '${r.completedLessons}/${r.targetLessons} bài'
                          : '${r.completedLessons} bài',
                      label: 'Hoàn thành hôm nay',
                    ),
                    _HomeMetric(
                      icon: Icons.local_fire_department_outlined,
                      color: LearnHub.ink,
                      backgroundColor: LearnHub.gold,
                      value: '${data.streak} ngày',
                      label: 'Chuỗi ngày học',
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.s16),
                if (r.targetLessons > 0)
                  Semantics(
                    label: 'Tiến độ mục tiêu bài học hôm nay',
                    value: '${r.completedLessons} trên ${r.targetLessons}',
                    child: LinearProgressIndicator(
                      value: r.progressPercent.clamp(0, 1),
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(AppRadius.small),
                      color: LearnHub.green,
                      backgroundColor: colors.surfaceContainerHighest,
                    ),
                  ),
              ],
            ),
          ),
        ),
        const LearningSection('Tiếp nối việc học'),
        LearningGrid(
          children: [
            if (showReviewShortcut)
              HubTile(
                icon: Icons.style_outlined,
                title: hasReview
                    ? '${data.dueCount} thẻ đến hạn'
                    : 'Chưa có thẻ đến hạn',
                description: hasReview
                    ? 'Củng cố những từ đã học bằng một lượt ôn.'
                    : 'Không có flashcard đến hạn hôm nay.',
                tint: LearnHub.mint,
                onTap: hasReview ? () => openCards(due: true) : null,
              ),
            HubTile(
              icon: Icons.auto_stories_outlined,
              title: 'Khám phá học liệu',
              description: 'Tìm bài học theo kỹ năng và mục tiêu của bạn.',
              tint: LearnHub.sky,
              onTap: () => context.go('/learning'),
            ),
          ],
        ),
        ...[
          const SizedBox(height: AppSpace.s16),
          EntryCheckShortcut(onReturned: onActivityReturned),
        ],
        const SizedBox(height: AppSpace.s24),
        HubTile(
          icon: Icons.auto_awesome_outlined,
          title: 'Không gian AI',
          description: 'Đề xuất cá nhân hóa chưa khả dụng.',
          tint: LearnHub.peach,
          onTap: () => context.go('/ai'),
        ),
      ],
    );
  }
}

class _HomeLabel extends StatelessWidget {
  const _HomeLabel({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.s12,
        vertical: AppSpace.s8,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Icon(icon, size: 16, color: colors.onSurfaceVariant),
            ),
            TextSpan(text: '  $text'),
          ],
        ),
        style: Theme.of(context)
            .textTheme
            .labelMedium!
            .copyWith(color: colors.onSurfaceVariant),
      ),
    );
  }
}

class _HomeMetric extends StatelessWidget {
  const _HomeMetric({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
    required this.backgroundColor,
  });
  final IconData icon;
  final String value;
  final String label;
  final Color color;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(AppSpace.s8),
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(AppRadius.small),
          ),
          child: Icon(icon, color: color, size: 20),
        ),
        const SizedBox(height: AppSpace.s8),
        Text(value, style: type.titleLarge),
        const SizedBox(height: AppSpace.s4),
        Text(label, style: type.bodySmall),
      ],
    );
  }
}
