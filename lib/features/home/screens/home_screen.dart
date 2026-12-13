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
import '../../../models/user_deck_progress.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/stitch_bento_card.dart';
import '../../../shared/widgets/custom_button.dart';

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
      String? name;
      final response = await _users.getUserInfo();
      if (response['success'] == true) {
        final profile = _users.parseUserData(response);
        name = (profile?['full_name'] ?? profile?['name']) as String?;
      } else {
        name = (await _users.cachedPresentation())['user_name'];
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
      onRefresh: _load,
      actions: [
        IconButton(
            tooltip: 'Cài đặt',
            onPressed: () => context.push('/settings'),
            icon: const Icon(Icons.settings_outlined))
      ],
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
      required this.streak,
      required this.roadmap,
      required this.dueCount,
      this.continuingDeck});
  final String? name;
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
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Chào, ${data.name ?? 'bạn'}',
          style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: AppSpace.s16),
      LearningHero(
          eyebrow: 'Mục tiêu thời gian',
          title: '${r.timeGoalLabel} cho việc học',
          description: 'Chọn một bài học vừa sức. Mỗi ngày, một bước tiến.',
          icon: Icons.school_outlined),
      const LearningSection('Hôm nay học gì?'),
      LearningGrid(compact: true, children: [
        LearningStat(
            label: 'Bài học hoàn thành hôm nay',
            value: '${r.completedLessons}/${r.targetLessons}',
            icon: Icons.task_alt),
        LearningStat(
            label: 'Chuỗi ngày học',
            value: '${data.streak}',
            icon: Icons.local_fire_department_outlined),
      ]),
      const SizedBox(height: AppSpace.s16),
      Semantics(
          label: 'Tiến độ mục tiêu bài học hôm nay',
          value: '${r.completedLessons} trên ${r.targetLessons}',
          child: LinearProgressIndicator(
              value: r.progressPercent.clamp(0, 1),
              minHeight: 6,
              borderRadius: BorderRadius.circular(AppRadius.small))),
      const SizedBox(height: AppSpace.s12),
      const Text(
          'Mục tiêu bài học là gợi ý theo thời gian đã chọn. Chưa có kế hoạch học tự động.'),
      if (data.continuingDeck != null) ...[
        const LearningSection('Tiếp tục học'),
        StitchBentoCard(
            icon: Icons.bookmark_outline,
            title: 'Bộ ${data.continuingDeck}',
            description: 'Tiếp tục từ tiến độ đã lưu của bạn.',
            iconBackgroundColor: AppTheme.primaryContainer,
            iconColor: AppTheme.primary,
            onTap: () => context.push('/flashcards'),
            showArrow: true),
      ],
      if (data.dueCount > 0) ...[
        const LearningSection('Đến giờ ôn tập'),
        StitchBentoCard(
            icon: Icons.style_outlined,
            title: '${data.dueCount} thẻ cần ôn',
            description: 'Mở bộ thẻ để ôn các từ đã học.',
            iconBackgroundColor: AppTheme.tintAmberBg,
            iconColor: AppTheme.tintAmberText,
            onTap: () => context.push('/flashcards'),
            showArrow: true),
      ],
      const LearningSection('Bắt đầu một bài học'),
      CustomButton(
          label: 'Khám phá học liệu',
          onPressed: () => context.go('/learning'),
          icon: Icons.menu_book_outlined),
      const SizedBox(height: AppSpace.s12),
      LearningGrid(children: [
        StitchBentoCard(
            icon: Icons.headphones_outlined,
            title: 'Listening',
            description: 'Luyện nghe',
            iconBackgroundColor: AppTheme.tintIndigoBg,
            iconColor: AppTheme.tintIndigoText,
            onTap: () => context.push('/listening'),
            showArrow: true),
        StitchBentoCard(
            icon: Icons.chrome_reader_mode_outlined,
            title: 'Reading',
            description: 'Luyện đọc hiểu',
            iconBackgroundColor: AppTheme.tintGreenBg,
            iconColor: AppTheme.tintGreenText,
            onTap: () => context.push('/reading'),
            showArrow: true),
      ]),
      const LearningSection('Công cụ hỗ trợ'),
      StitchBentoCard(
          icon: Icons.auto_awesome_outlined,
          title: 'Không gian AI',
          description:
              'Xem các công cụ và hội thoại đã lưu. AI hiện chưa khả dụng.',
          iconBackgroundColor: AppTheme.tintPurpleBg,
          iconColor: AppTheme.tintPurpleText,
          onTap: () => context.go('/ai'),
          showArrow: true),
    ]);
  }
}
