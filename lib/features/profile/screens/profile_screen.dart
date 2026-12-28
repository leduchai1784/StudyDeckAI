import '../../../core/widgets/custom_loading.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../app/theme.dart';
import '../../../core/network/supabase_service.dart';
import '../../../core/storage/user_scope.dart';
import '../../../models/user_deck_progress.dart';
import '../../../models/user_profile.dart';
import '../../../services/user_service.dart';
import '../../../services/flashcard_progress_service.dart';
import '../../../services/roadmap_preferences_service.dart';
import '../../../services/study_time_service.dart';
import '../../../services/study_activity_days_service.dart';
import '../../../shared/widgets/study_time_goal_progress.dart';
import '../../../shared/utils/avatar_helper.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/entry_check_shortcut.dart';
import '../widgets/skill_evidence_panel.dart';
import '../widgets/learning_goal_sheet.dart';
import '../widgets/study_calendar.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _users = UserService();
  final _progress = FlashcardProgressService();
  final _activityDays = StudyActivityDaysService();
  final _lease = UserScope.instance.capture();
  StreamSubscription<AuthState>? _subscription;
  GoRouter? _router;
  bool _visitedOtherTab = false;
  ProfileSnapshot? _data;
  bool _historyRouteOpen = false;
  bool _goalSheetOpen = false, _goalRefreshPending = false;
  bool _loading = true, _error = false, _saving = false;
  int _version = 0, _completedDeckVersion = 0, _quizHistoryVersion = 0;
  bool _checkingCompletedDecks = false, _quizHistoryRefreshPending = false;
  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_onScopeChanged);
    StudyTimeLedger.changes.addListener(_onStudyTimeChanged);
    RoadmapPreferencesService.changes.addListener(_onStudyTimeChanged);
    _load();
    _subscription =
        SupabaseService.instance.auth.onAuthStateChange.listen((state) {
      if (state.event == AuthChangeEvent.userUpdated && _lease.isCurrent) {
        _load();
      }
    }, onError: (Object _) {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final router = GoRouter.maybeOf(context);
    if (identical(_router, router)) return;
    _router?.routerDelegate.removeListener(_onRouteChanged);
    _router = router;
    router?.routerDelegate.addListener(_onRouteChanged);
  }

  void _onRouteChanged() {
    final path = _router?.routerDelegate.currentConfiguration.uri.path;
    if (path == '/profile' && _visitedOtherTab) {
      _visitedOtherTab = false;
      scheduleMicrotask(() {
        if (mounted &&
            _lease.isCurrent &&
            _router?.routerDelegate.currentConfiguration.uri.path == '/profile') {
          _load();
        }
      });
    } else if (path == '/' ||
        path == '/ai' ||
        path == '/learning' ||
        path == '/settings' ||
        path?.startsWith('/settings/') == true ||
        path?.startsWith('/learning/') == true ||
        path?.startsWith('/ai/') == true) {
      _visitedOtherTab = true;
    }
  }

  void _onScopeChanged() {
    if (!mounted || _lease.isCurrent) return;
    ++_version;
    ++_completedDeckVersion;
    ++_quizHistoryVersion;
    _quizHistoryRefreshPending = false;
    setState(() {
      // The persistent tab may outlive an account switch. Purge the cached
      // presentation and reject every completion from the previous lease.
      _data = null;
      _loading = false;
      _error = false;
      _saving = false;
      _checkingCompletedDecks = false;
    });
  }

  void _onStudyTimeChanged() {
    if (mounted && _lease.isCurrent &&
        _router?.routerDelegate.currentConfiguration.uri.path == '/profile') {
      if (_goalSheetOpen) {
        _goalRefreshPending = true;
      } else {
        _load();
      }
    }
  }

  Future<void> _openLearningGoal() async {
    if (_goalSheetOpen || !mounted || !_lease.isCurrent ||
        _lease.owner == null) {
      return;
    }
    _goalSheetOpen = true;
    LearningGoalResult? result;
    try {
      result = await showLearningGoalSheet(context);
    } finally {
      final refresh = result != null || _goalRefreshPending;
      _goalSheetOpen = false;
      _goalRefreshPending = false;
      // The shared sheet has already committed local preferences/band.
      // Refresh once (including deferred notifier), never write again.
      if (mounted && _lease.isCurrent && refresh) await _load();
    }
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_onScopeChanged);
    StudyTimeLedger.changes.removeListener(_onStudyTimeChanged);
    RoadmapPreferencesService.changes.removeListener(_onStudyTimeChanged);
    _router?.routerDelegate.removeListener(_onRouteChanged);
    ++_version;
    ++_completedDeckVersion;
    ++_quizHistoryVersion;
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (!_lease.isCurrent || _lease.owner == null) return;
    final version = ++_version;
    ++_completedDeckVersion;
    setState(() {
      _loading = true;
      _error = false;
      _checkingCompletedDecks = false;
    });
    try {
      UserProfileModel? user;
      final response = await _users.getUserInfo();
      if (response['success'] == true) {
        final map = _users.parseUserData(response);
        if (map != null) user = UserProfileModel.fromJson(map);
      }
      if (user == null) {
        final cache = await _users.cachedPresentation();
        if (cache['user_name'] != null) {
          user = UserProfileModel(
              name: cache['user_name'],
              email: cache['user_email'],
              avatar: cache['user_avatar']);
        }
      }
      if (user == null) throw StateError('Profile unavailable');
      final band = await _progress.getSavedTargetBand();
      final activity = await _activityDays.load();
      final favorites = await _progress.getFavoriteWordIds();
      var history = <QuizSession>[];
      var historyUnavailable = false;
      try {
        history = await _progress.getAllQuizSessions();
      } catch (_) {
        historyUnavailable = true;
      }
      final dates = activity.days;
      final preferences = await RoadmapPreferencesService().load();
      final studyTime = await StudyTimeLedger().today(goalMinutes: preferences.minutes);
      if (!mounted || !_lease.isCurrent || version != _version) return;
      setState(() => _data = ProfileSnapshot(
          user: user!,
          targetBand: band,
          studyTime: studyTime,
          streak: activity.streak,
          favoriteCount: favorites.length,
          activityDays: dates.length,
          studyDates: Set.unmodifiable(dates),
          completedDecks: null,
          history: history,
          historyUnavailable: historyUnavailable));
    } catch (_) {
      if (mounted && _lease.isCurrent && version == _version) {
        setState(() => _error = true);
      }
    } finally {
      if (mounted && _lease.isCurrent && version == _version) {
        setState(() => _loading = false);
        if (!_error && _data != null) {
          unawaited(_loadCompletedDeckCount());
          _drainQuizHistoryRefresh();
        }
      }
    }
  }

  Future<bool> _pushHistoryRoute(String path) async {
    if (_historyRouteOpen || !mounted || !_lease.isCurrent || _lease.owner == null) {
      return false;
    }
    // Reserve study-day and Quiz history entries before push, even across
    // foundation rebuilds; competing callbacks cannot stack another route.
    _historyRouteOpen = true;
    try {
      await context.push(path, extra: path.startsWith('/profile/history') ||
              path == '/profile/activity-history'
          ? {'launchLease': _lease}
          : null);
      return mounted && _lease.isCurrent;
    } finally {
      _historyRouteOpen = false;
    }
  }

  // History is a device-local read. Returning from its child routes must
  // update both the recent rows and skill evidence without a new profile
  // network request or a write to the Quiz ledger.
  Future<void> _refreshQuizHistory() async {
    if (!mounted || !_lease.isCurrent || _lease.owner == null || _data == null) {
      return;
    }
    if (_loading) {
      _quizHistoryRefreshPending = true;
      return;
    }
    final profileVersion = _version;
    final historyVersion = ++_quizHistoryVersion;
    var history = <QuizSession>[];
    var unavailable = false;
    try {
      history = await _progress.getAllQuizSessions();
    } catch (_) {
      unavailable = true;
    }
    if (!mounted ||
        !_lease.isCurrent ||
        historyVersion != _quizHistoryVersion ||
        _data == null) {
      return;
    }
    if (profileVersion != _version || _loading) {
      // An overlapping full refresh may have read an older snapshot.
      // Re-read after its result, never publish against a replaced profile.
      _quizHistoryRefreshPending = true;
      _drainQuizHistoryRefresh();
      return;
    }
    setState(() =>
        _data = _data!.withQuizHistory(history, unavailable: unavailable));
  }

  void _drainQuizHistoryRefresh() {
    if (!_quizHistoryRefreshPending || _loading || _error || _data == null) {
      return;
    }
    _quizHistoryRefreshPending = false;
    unawaited(_refreshQuizHistory());
  }

  // This tile has its own read lifecycle: corrupt or missing deck evidence
  // does not make the rest of the profile unavailable or imply a zero count.
  Future<void> _loadCompletedDeckCount() async {
    if (!mounted ||
        !_lease.isCurrent ||
        _lease.owner == null ||
        _data == null ||
        _loading ||
        _checkingCompletedDecks) {
      return;
    }
    final version = ++_completedDeckVersion;
    setState(() {
      _checkingCompletedDecks = true;
      _data = _data!.withCompletedDecks(null);
    });
    int? count;
    try {
      count = await _progress.getVerifiedCompletedDeckCount();
    } catch (_) {
      // A stale/failed read must never publish a value. The lease and version
      // checks below discard stale completions; a current failure stays null.
    }
    if (!mounted ||
        !_lease.isCurrent ||
        version != _completedDeckVersion ||
        _data == null) {
      return;
    }
    setState(() {
      _checkingCompletedDecks = false;
      _data = _data!.withCompletedDecks(count);
    });
  }

  Future<void> _setBand(double? value) async {
    if (_saving || _data == null || !_lease.isCurrent) return;
    setState(() => _saving = true);
    try {
      if (value == null) {
        await _progress.clearTargetBand();
      } else {
        await _progress.setTargetBand(value);
      }
      if (!mounted || !_lease.isCurrent) return;
      setState(() => _data = _data!.withTarget(value));
    } catch (_) {
      if (mounted && _lease.isCurrent) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Chưa lưu được mục tiêu. Vui lòng thử lại.')));
      }
    } finally {
      if (mounted && _lease.isCurrent) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_lease.isCurrent) {
      return LearningPage(
        title: 'Cá nhân',
        showAppBar: false,
        children: [
          LearningStatePanel(
            kind: LearningStateKind.error,
            title: 'Phiên đăng nhập đã thay đổi',
            message: 'Tải lại hồ sơ của tài khoản hiện tại.',
            onRetry: () => context.go('/entry'),
          ),
        ],
      );
    }
    if (_lease.owner == null) {
      return LearningPage(
        title: 'Cá nhân',
        showAppBar: false,
        children: [
          LearningStatePanel(
            kind: LearningStateKind.unauthorized,
            message: 'Đăng nhập để xem tiến độ học tập của bạn.',
            onRetry: () => context.go('/entry'),
          ),
        ],
      );
    }
    return LearningPage(
          title: 'Cá nhân',
          showAppBar: false,
          onRefresh: _load,
          children: [
            LearningPageHeader(
              title: 'Cá nhân',
              action: IconButton(
                  tooltip: 'Cài đặt',
                  color: AppColors.of(context).onSurface,
                  icon: const Icon(Icons.settings_outlined),
                  onPressed: () => context.push('/settings')),
            ),
            const SizedBox(height: AppSpace.s24),
            ...(_loading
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
                        ? [
                            const LearningStatePanel(
                                kind: LearningStateKind.empty)
                          ]
                        : [
                            ProfileFoundation(
                                data: _data!,
                                lease: _lease,
                                saving: _saving,
                                checkingCompletedDecks: _checkingCompletedDecks,
                                onCompletedDeckRetry: _loadCompletedDeckCount,
                                onActivityReturned: _load,
                                pushQuizHistory: _pushHistoryRoute,
                                onStudyHistory: () async {
                                  await _pushHistoryRoute('/profile/study-history');
                                },
                                onQuizHistoryReturned: _refreshQuizHistory,
                                onTargetChanged: _setBand,
                                onEditLearningGoal: _openLearningGoal,
                                onEdit: () async {
                                  await context.push('/edit-profile');
                                  if (mounted) _load();
                                })
                          ]),
          ]);
  }
}

class ProfileSnapshot {
  const ProfileSnapshot(
      {required this.user,
      required this.targetBand,
      required this.streak,
      required this.favoriteCount,
      required this.activityDays,
      required this.completedDecks,
      required this.history,
      this.studyTime = const DailyStudyTime(),
      this.studyDates = const {},
      this.historyUnavailable = false});
  final UserProfileModel user;
  final double? targetBand;
  final DailyStudyTime studyTime;
  final int streak, favoriteCount, activityDays;
  final int? completedDecks;
  final List<QuizSession> history;
  final Set<String> studyDates;
  final bool historyUnavailable;
  ProfileSnapshot withTarget(double? value) => ProfileSnapshot(
      user: user,
      targetBand: value,
      studyTime: studyTime,
      streak: streak,
      favoriteCount: favoriteCount,
      activityDays: activityDays,
      completedDecks: completedDecks,
      history: history,
      studyDates: studyDates,
      historyUnavailable: historyUnavailable);
  ProfileSnapshot withQuizHistory(List<QuizSession> value,
          {required bool unavailable}) =>
      ProfileSnapshot(
          user: user,
          targetBand: targetBand,
          studyTime: studyTime,
          streak: streak,
          favoriteCount: favoriteCount,
          activityDays: activityDays,
          completedDecks: completedDecks,
          history: value,
          studyDates: studyDates,
          historyUnavailable: unavailable);

  ProfileSnapshot withCompletedDecks(int? value) => ProfileSnapshot(
      user: user,
      targetBand: targetBand,
      studyTime: studyTime,
      streak: streak,
      favoriteCount: favoriteCount,
      activityDays: activityDays,
      completedDecks: value,
      history: history,
      studyDates: studyDates,
      historyUnavailable: historyUnavailable);
}

class ProfileFoundation extends StatelessWidget {
  const ProfileFoundation(
      {super.key,
      required this.data,
      this.lease,
      this.onTargetChanged,
      this.onEditLearningGoal,
      this.onEdit,
      this.onActivityReturned,
      this.pushQuizHistory,
      this.onStudyHistory,
      this.onQuizHistoryReturned,
      this.onCompletedDeckRetry,
      this.checkingCompletedDecks = false,
      this.saving = false});
  final ProfileSnapshot data;
  final UserLease? lease;
  final ValueChanged<double?>? onTargetChanged;
  final VoidCallback? onEdit, onEditLearningGoal, onStudyHistory;
  final Future<bool> Function(String path)? pushQuizHistory;
  final Future<void> Function()? onActivityReturned, onQuizHistoryReturned;
  final VoidCallback? onCompletedDeckRetry;
  final bool saving, checkingCompletedDecks;
  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final image = AvatarHelper.imageProvider(data.user.avatar);
    final VoidCallback? editGoal = saving
        ? null
        : onEditLearningGoal ??
            (onTargetChanged == null
                ? null
                : () => _showTargetPicker(context));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s16),
          child: Row(children: [
            CircleAvatar(
                radius: AppDimensions.iconContainerExtraLarge / 2,
                backgroundColor: AppColors.of(context).surfaceContainerHighest,
                backgroundImage: image,
                child: image == null
                    ? Icon(Icons.person_outline,
                        color: AppColors.of(context).onSurfaceVariant)
                    : null),
            const SizedBox(width: AppSpace.s12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(data.user.fullName, style: type.titleMedium),
                    if (data.user.email?.isNotEmpty == true) ...[
                      const SizedBox(height: AppSpace.s4),
                      Text(data.user.email!, style: type.bodySmall),
                    ],
                  ]),
            ),
            const SizedBox(width: AppSpace.s4),
            IconButton(
                tooltip: 'Sửa hồ sơ',
                onPressed: onEdit,
                color: AppColors.of(context).onSurfaceVariant,
                icon: const Icon(Icons.edit_outlined,
                    size: AppDimensions.iconSmall)),
          ]),
        ),
      ),
      const SizedBox(height: AppSpace.s12),
      Card(
        margin: EdgeInsets.zero,
        color: AppColors.of(context).surface,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: editGoal,
          child: Padding(
          padding: const EdgeInsets.all(AppSpace.s16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Mục tiêu học tập', style: type.titleSmall),
                      const SizedBox(height: AppSpace.s4),
                      Wrap(
                        spacing: AppSpace.s12,
                        runSpacing: AppSpace.s4,
                        children: [
                          Text(
                            data.targetBand == null
                                ? 'Chưa đặt mục tiêu'
                                : 'Band ${data.targetBand!.toStringAsFixed(1)}',
                            style: type.titleMedium,
                          ),
                          Text(
                            data.studyTime.goalMinutes == null
                                ? 'Chưa chọn thời lượng'
                                : '${data.studyTime.goalMinutes} phút/ngày',
                            style: type.bodyMedium,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Chỉnh sửa mục tiêu',
                  onPressed: editGoal,
                  color: AppColors.of(context).primary,
                  icon: const Icon(Icons.edit_outlined,
                      size: AppDimensions.iconSmall),
                ),
              ]),
              if (saving) ...[
                const SizedBox(height: AppSpace.s8),
                const CustomLoading(),
              ],
            ],
          ),
          ),
        ),
      ),
      const SizedBox(height: AppSpace.s12),
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StudyTimeGoalProgress(time: data.studyTime),
              const SizedBox(height: AppSpace.s12),
              const Divider(height: 1),
              const SizedBox(height: AppSpace.s8),
              StudyWeekStrip(
                calendar: StudyCalendarDates(data.studyDates, DateTime.now()),
                embedded: true,
                onCalendar: () => _showStudyDates(context),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: AppSpace.s12),
      Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          _libraryItem(context, Icons.insights_outlined, 'Tiến độ học tập',
              onTap: () async {
            if (lease?.isCurrent != true || lease?.owner == null) return;
            await context.push('/profile/progress');
          }),
          _libraryDivider(),
          _libraryItem(context, Icons.history_rounded, 'Lịch sử bài làm',
              onTap: () =>
                  _openQuizHistory(context, '/profile/activity-history')),
        ]),
      ),
      const SizedBox(height: AppSpace.s12),
      Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          _libraryItem(context, Icons.style_outlined, 'Bộ thẻ cá nhân',
              onTap: () async {
            if (lease?.isCurrent == false) return;
            await context.push('/personal-decks');
            if (context.mounted && lease?.isCurrent != false) {
              await onActivityReturned?.call();
            }
          }),
        ]),
      ),
      const SizedBox(height: AppSpace.s12),
      EntryCheckShortcut(onReturned: onActivityReturned),
      const SizedBox(height: AppSpace.s12),
      // Preserve access to the current skill evidence, day history, roadmap
      // and exact deck metric until their dedicated destinations are ready.
      // They are not duplicated in the default compact landing.
      Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          key: const ValueKey('profile-legacy-more'),
          title: Text('Xem thêm', style: type.titleSmall),
          childrenPadding: const EdgeInsets.only(bottom: AppSpace.s12),
          children: [
            _libraryItem(context, Icons.route_outlined, 'Lộ trình & học liệu',
                onTap: () async {
              if (lease?.isCurrent == false) return;
              await context.push('/profile/roadmap');
              if (context.mounted && lease?.isCurrent != false) {
                await onActivityReturned?.call();
              }
            }),
            _libraryDivider(),
            _libraryItem(context, Icons.event_note_outlined, 'Lịch sử ngày học',
                onTap: lease?.isCurrent == false ? null : onStudyHistory),
            _libraryDivider(),
            _libraryItem(context, Icons.history_rounded,
                'Xem tất cả kết quả Quiz',
                onTap: () => _openQuizHistory(context, '/profile/history')),
            const SizedBox(height: AppSpace.s8),
            _stat(context, 'Bộ thẻ hoàn tất', data.completedDecks,
                Icons.task_alt_rounded,
                color: AppTheme.tintGreenText,
                backgroundColor: AppTheme.tintGreenBg,
                missingLabel: checkingCompletedDecks
                    ? 'Đang kiểm tra'
                    : 'Chưa đọc được',
                onRetry: checkingCompletedDecks ? null : onCompletedDeckRetry),
            _section(context, 'Điểm luyện tập theo kỹ năng'),
            SkillEvidencePanel(
                history: data.history,
                historyUnavailable: data.historyUnavailable),
            if (data.historyUnavailable)
              Text('Chưa đọc được lịch sử Quiz. Mở lịch sử để thử lại.',
                  style: type.bodySmall)
            else if (data.history.isEmpty)
              Text('Chưa có kết quả luyện Quiz.', style: type.bodySmall)
            else
              Card(
                margin: EdgeInsets.zero,
                child: Column(children: [
                  for (var i = 0; i < data.history.length.clamp(0, 3); i++) ...[
                    if (i > 0) _libraryDivider(),
                    ListTile(
                      leading: Icon(Icons.fact_check_outlined,
                          color: AppColors.of(context).onSurfaceVariant,
                          size: AppDimensions.iconSmall),
                      title: Text('Quiz ${data.history[i].deckId}',
                          style: type.titleSmall),
                      onTap: () => _openQuizHistory(context,
                          '/profile/history/${Uri.encodeComponent(data.history[i].deckId)}/${Uri.encodeComponent(data.history[i].id)}'),
                      subtitle: Text(
                          data.history[i].completedAt
                              .toLocal()
                              .toIso8601String()
                              .split('T')
                              .first,
                          style: type.bodySmall),
                      trailing: Text(
                          '${data.history[i].correctAnswers}/${data.history[i].totalQuestions}',
                          style: type.titleSmall),
                    ),
                  ],
                ]),
              ),
          ],
        ),
      ),
    ]);
  }

  Future<void> _openQuizHistory(BuildContext context, String path) async {
    if (lease?.isCurrent == false) return;
    final push = pushQuizHistory;
    if (push == null) {
      await context.push(path, extra: {'launchLease': lease});
    } else if (!await push(path)) {
      return;
    }
    if (lease?.isCurrent == false) return;
    final refresh = onQuizHistoryReturned;
    if (refresh != null) {
      // The owner-backed callback checks its State and lease itself; the
      // original foundation widget may have rebuilt while history was open.
      await refresh();
    } else if (context.mounted) {
      await onActivityReturned?.call();
    }
  }

  Widget _section(BuildContext context, String title) => LearningSection(title);

  Widget _stat(BuildContext context, String label, int? value, IconData icon,
      {Color? color,
      Color? backgroundColor,
      String? missingLabel,
      VoidCallback? onRetry,
      VoidCallback? onTap}) {
    final type = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.small),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.s12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.all(AppSpace.s8),
                  decoration: BoxDecoration(
                      border: Border.all(
                          color: AppColors.of(context).outline, width: 1.5),
                      color: backgroundColor ??
                          AppColors.of(context).surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(AppRadius.small)),
                  child: Icon(icon,
                      color: color ?? AppColors.of(context).onSurfaceVariant,
                      size: AppDimensions.iconSmall),
                ),
                const SizedBox(width: AppSpace.s8),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (value == null)
                          Text(missingLabel ?? 'Chưa đọc được',
                              style: type.bodyMedium)
                        else
                          Text('$value', style: type.titleLarge),
                        Text(label, style: type.bodySmall),
                      ]),
                ),
              ]),
              if (value == null && onRetry != null)
                TextButton(onPressed: onRetry, child: const Text('Thử lại')),
            ],
          ),
        ),
      ),
    );
  }

  Widget _libraryDivider() =>
      const Divider(height: 1, indent: AppSpace.s16, endIndent: AppSpace.s16);

  Widget _libraryItem(BuildContext context, IconData icon, String title,
          {VoidCallback? onTap, int? count}) =>
      ListTile(
        dense: true,
        minTileHeight: AppDimensions.touchTarget,
        minLeadingWidth: AppDimensions.iconSmall,
        minVerticalPadding: AppSpace.s8,
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.s16),
        leading: Icon(icon,
            size: AppDimensions.iconSmall,
            color: AppColors.of(context).onSurfaceVariant),
        title: Text(title,
            style: Theme.of(context)
                .textTheme
                .bodyMedium!
                .copyWith(color: AppColors.of(context).onSurface)),
        trailing: onTap != null
            ? Row(mainAxisSize: MainAxisSize.min, children: [
                if (count != null)
                  Text('$count',
                      style: Theme.of(context).textTheme.labelMedium),
                Icon(Icons.chevron_right_rounded,
                    size: AppDimensions.iconSmall,
                    color: AppColors.of(context).onSurfaceVariant),
              ])
            : count == null
                ? null
                : Text('$count', style: Theme.of(context).textTheme.labelMedium),
        onTap: onTap,
      );

  Widget _currentScopeSheet(Widget child) {
    final scope = lease;
    if (scope == null) return child;
    return ListenableBuilder(
      listenable: scope.scope,
      builder: (context, _) {
        if (scope.isCurrent) return child;
        // A pushed sheet can outlive the tab that originally opened it.
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Phiên đăng nhập đã thay đổi.'),
              TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Đóng')),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showTargetPicker(BuildContext context) async {
    if (lease?.isCurrent == false) return;
    final bands = {
      for (double band = 5; band <= 9; band += .5) band,
      if (data.targetBand != null) data.targetBand!,
    }.toList()
      ..sort();
    // A null sheet result means dismiss; an explicit choice with a null band
    // means remove the saved target.
    final selected = await showModalBottomSheet<({double? band})>(
        context: context,
        showDragHandle: true,
        builder: (context) => _currentScopeSheet(SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                    AppSpace.s16, 0, AppSpace.s16, AppSpace.s16),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Mục tiêu IELTS',
                          style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: AppSpace.s4),
                      Text('Mục tiêu tự chọn, không phải điểm đánh giá.',
                          style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: AppSpace.s12),
                      for (final band in bands)
                        ListTile(
                          title: Text('Band ${band.toStringAsFixed(1)}'),
                          selected: band == data.targetBand,
                          trailing: band == data.targetBand
                              ? Icon(Icons.check_rounded,
                                  color: AppColors.of(context).primary)
                              : null,
                          onTap: () => Navigator.pop(context, (band: band)),
                        ),
                      if (data.targetBand != null)
                        ListTile(
                          leading: const Icon(Icons.clear_rounded),
                          title: const Text('Bỏ mục tiêu IELTS'),
                          onTap: () => Navigator.pop(context, (band: null)),
                        ),
                    ]),
              ),
            )));
    if (context.mounted &&
        lease?.isCurrent != false &&
        selected != null &&
        selected.band != data.targetBand) {
      onTargetChanged?.call(selected.band);
    }
  }

  void _showStudyDates(BuildContext context) {
    if (lease?.isCurrent == false) return;
    final calendar = StudyCalendarDates(data.studyDates, DateTime.now());
    final hasRouter = GoRouter.maybeOf(context) != null;
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        final sheet = _currentScopeSheet(
          StudyCalendarSheet(calendar: calendar),
        );
        // The shell's system Back switches tabs. The visible calendar must
        // close first without leaving Profile; plain Navigator fixtures use
        // their ordinary modal Back behaviour.
        if (!hasRouter) return sheet;
        return BackButtonListener(
          onBackButtonPressed: () async {
            if (ModalRoute.of(sheetContext)?.isCurrent != true) return false;
            Navigator.of(sheetContext).pop();
            return true;
          },
          child: sheet,
        );
      },
    );
  }
}
