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
import '../../../services/first_lesson_service.dart';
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
      final firstLesson = await FirstLessonService().suggest(
          SurveyService().practicePriority,
          hasContinuing: active.isNotEmpty,
          dueCount: due.totalDueCount);
      if (!mounted || !_lease.isCurrent || version != _version) return;
      setState(() => _data = HomeSnapshot(
          name: name,
          avatar: avatar,
          goal: SurveyService().draft?.answers[SurveyStep.goal]?.title,
          streak: streak,
          roadmap: roadmap,
          firstLesson: firstLesson,
          dueCount: due.totalDueCount,
          continuingDeck: active.isEmpty ? null : active.first.deckId,
          continuingIndex: active.isEmpty ? 0 : active.first.lastStudiedIndex));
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
                  : [HomeFoundation(data: _data!, onActivityReturned: _load)]);
}

class HomeSnapshot {
  const HomeSnapshot(
      {this.name,
      this.avatar,
      this.goal,
      required this.streak,
      required this.roadmap,
      required this.dueCount,
      this.continuingDeck,
      this.firstLesson,
      this.continuingIndex = 0});
  final String? name;
  final String? avatar, goal;
  final int streak;
  final RoadmapDailyGoalSummary roadmap;
  final int dueCount;
  final String? continuingDeck;
  final int continuingIndex;
  final FirstLessonSuggestion? firstLesson;
}

class HomeFoundation extends StatelessWidget {
  const HomeFoundation(
      {super.key, required this.data, this.onActivityReturned});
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
    Future<void> openCards({required bool due}) async {
      await context.push('/flashcard-review', extra: {
        'level': due ? 'SM2_REVIEW' : data.continuingDeck!,
        'levelTitle': due ? 'Ôn đến hạn' : 'Bộ ${data.continuingDeck}',
        'mode': due ? 'smart_review' : 'study',
        'startIndex': due ? 0 : data.continuingIndex,
      });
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

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      LearningPageHeader(
        eyebrow: greeting,
        title: 'Xin chào, ${name?.isNotEmpty == true ? name : 'bạn'}!',
        description: 'Sẵn sàng cho một bước tiến hôm nay?',
        action: IconButton(
          tooltip: 'Cài đặt',
          onPressed: () => context.push('/settings'),
          icon: CircleAvatar(
            radius: AppDimensions.avatarMedium / 2,
            backgroundColor: AppColors.of(context).primaryContainer,
            backgroundImage: image,
            child: image == null
                ? Text(
                    name?.isNotEmpty == true
                        ? name!.characters.first.toUpperCase()
                        : 'S',
                    style: type.titleMedium!
                        .copyWith(color: AppColors.of(context).primary))
                : null,
          ),
        ),
      ),
      const SizedBox(height: AppSpace.s24),
      Card(
          child: Padding(
        padding: const EdgeInsets.all(AppSpace.s12),
        child: Row(children: [
          Icon(Icons.track_changes_outlined,
              size: AppDimensions.iconSmall,
              color: AppColors.of(context).primary),
          const SizedBox(width: AppSpace.s8),
          Expanded(
              child: Text(data.goal ?? 'Mục tiêu: ${r.targetLessons} bài/ngày',
                  style: type.titleSmall)),
          const SizedBox(width: AppSpace.s12),
          Expanded(
              child: Text('${r.timeGoalLabel}/ngày',
                  textAlign: TextAlign.end,
                  style: type.labelLarge!
                      .copyWith(color: AppColors.of(context).primary))),
        ]),
      )),
      const LearningSection('Hôm nay học gì?'),
      Card(
          color: AppColors.of(context).primary,
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.s16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Mục tiêu theo thời gian đã chọn',
                      style: type.labelMedium!
                          .copyWith(color: AppColors.of(context).onPrimary)),
                  const SizedBox(height: AppSpace.s8),
                  Text(
                      hasContinuing
                          ? 'Tiếp tục bộ thẻ đang học'
                          : hasReview
                              ? 'Ôn lại từ vựng đến hạn'
                              : firstLesson?.title ?? 'Tiếp tục hành trình học',
                      style: type.titleLarge!
                          .copyWith(color: AppColors.of(context).onPrimary)),
                  const SizedBox(height: AppSpace.s8),
                  Text(
                      '${r.completedLessons}/${r.targetLessons} bài học đã hoàn thành',
                      style: type.bodyMedium!
                          .copyWith(color: AppColors.of(context).onPrimary)),
                  const SizedBox(height: AppSpace.s12),
                  Semantics(
                      label: 'Tiến độ mục tiêu bài học hôm nay',
                      value: '${r.completedLessons} trên ${r.targetLessons}',
                      child: LinearProgressIndicator(
                          value: r.progressPercent.clamp(0, 1),
                          minHeight: 6,
                          color: AppColors.of(context).onPrimary,
                          backgroundColor: AppColors.of(context)
                              .onPrimary
                              .withValues(alpha: .25),
                          borderRadius:
                              BorderRadius.circular(AppRadius.small))),
                  const SizedBox(height: AppSpace.s16),
                  FilledButton(
                    onPressed: startLearning,
                    style: FilledButton.styleFrom(
                        backgroundColor: AppColors.of(context).surface,
                        foregroundColor: AppColors.of(context).primary),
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
              onPressed: () => context.push('/learning/vocabulary'),
              child: const Text('Xem tất cả'))),
      if (hasContinuing)
        StitchBentoCard(
            margin: EdgeInsets.zero,
            icon: Icons.bookmark_outline,
            title: 'Bộ ${data.continuingDeck}',
            description: 'Tiếp tục từ tiến độ đã lưu của bạn.',
            iconBackgroundColor: AppTheme.tintGreenBg,
            iconColor: AppTheme.tintGreenText,
            onTap: () => openCards(due: false),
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
            iconBackgroundColor: AppColors.of(context).primaryContainer,
            iconColor: AppColors.of(context).primary,
            onTap: () => openCards(due: true),
            showArrow: true)
      else
        Text('Không có flashcard đến hạn hôm nay.', style: type.bodyMedium),
      const LearningSection('AI đề xuất'),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.auto_awesome_outlined,
            size: AppDimensions.iconMedium,
            color: AppColors.of(context).primary),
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
