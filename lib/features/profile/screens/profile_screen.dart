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
import '../../../shared/utils/avatar_helper.dart';
import '../../../shared/widgets/confirm_sign_out.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/custom_button.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _users = UserService();
  final _progress = FlashcardProgressService();
  final _lease = UserScope.instance.capture();
  StreamSubscription<AuthState>? _subscription;
  ProfileSnapshot? _data;
  bool _loading = true, _error = false, _saving = false;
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
    ++_version;
    _subscription?.cancel();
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
      final band = await _progress.getTargetBand();
      final streak = await _progress.getStreakDays();
      final favorites = await _progress.getFavoriteWordIds();
      final decks = await _progress.getAllDeckProgress();
      final history = await _progress.getQuizSessions('A1');
      final dates = await _progress.getActiveStudyDates();
      if (!mounted || !_lease.isCurrent || version != _version) return;
      setState(() => _data = ProfileSnapshot(
          user: user!,
          targetBand: band,
          streak: streak,
          favoriteCount: favorites.length,
          activityDays: dates.length,
          studyDates: Set.unmodifiable(dates),
          completedDecks: decks.values
              .where((d) => d.status == DeckStatus.completed)
              .length,
          history: history));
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

  Future<void> _setBand(double value) async {
    if (_saving || _data == null || !_lease.isCurrent) return;
    setState(() => _saving = true);
    try {
      await _progress.setTargetBand(value);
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
  Widget build(BuildContext context) => LearningPage(
      title: 'Cá nhân',
      onRefresh: _load,
      actions: [
        IconButton(
            tooltip: 'Cài đặt',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push('/settings'))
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
                  : [
                      ProfileFoundation(
                          data: _data!,
                          saving: _saving,
                          onTargetChanged: _setBand,
                          onEdit: () async {
                            await context.push('/edit-profile');
                            if (mounted) _load();
                          },
                          onLogout: () => confirmSignOut(context))
                    ]);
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
      this.studyDates = const {}});
  final UserProfileModel user;
  final double targetBand;
  final int streak, favoriteCount, activityDays, completedDecks;
  final List<QuizSession> history;
  final Set<String> studyDates;
  ProfileSnapshot withTarget(double value) => ProfileSnapshot(
      user: user,
      targetBand: value,
      streak: streak,
      favoriteCount: favoriteCount,
      activityDays: activityDays,
      completedDecks: completedDecks,
      history: history,
      studyDates: studyDates);
}

class ProfileFoundation extends StatelessWidget {
  const ProfileFoundation(
      {super.key,
      required this.data,
      this.onTargetChanged,
      this.onEdit,
      this.onLogout,
      this.saving = false});
  final ProfileSnapshot data;
  final ValueChanged<double>? onTargetChanged;
  final VoidCallback? onEdit, onLogout;
  final bool saving;
  @override
  Widget build(BuildContext context) {
    final bands = {
      for (double band = 5; band <= 9; band += .5) band,
      data.targetBand
    }.toList()
      ..sort();
    final image = AvatarHelper.imageProvider(data.user.avatar);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Card(
          child: Padding(
              padding: const EdgeInsets.all(AppSpace.s24),
              child: Column(children: [
                CircleAvatar(
                    radius: 32,
                    backgroundColor: AppTheme.primaryContainer,
                    backgroundImage: image,
                    child: image == null
                        ? const Icon(Icons.person_outline,
                            color: AppTheme.primary)
                        : null),
                const SizedBox(height: AppSpace.s16),
                Text(data.user.fullName,
                    style: Theme.of(context).textTheme.headlineSmall,
                    textAlign: TextAlign.center),
                if (data.user.email?.isNotEmpty == true)
                  Text(data.user.email!, textAlign: TextAlign.center),
                const SizedBox(height: AppSpace.s16),
                CustomButton(
                    label: 'Sửa hồ sơ',
                    secondary: true,
                    onPressed: onEdit,
                    icon: Icons.edit_outlined),
              ]))),
      const LearningSection('Mục tiêu học tập'),
      Card(
          child: Padding(
              padding: const EdgeInsets.all(AppSpace.s20),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<double>(
                        initialValue: data.targetBand,
                        isExpanded: true,
                        decoration: const InputDecoration(
                            labelText: 'Mục tiêu IELTS trên thiết bị'),
                        items: [
                          for (final band in bands)
                            DropdownMenuItem(
                                value: band,
                                child: Text('Band ${band.toStringAsFixed(1)}'))
                        ],
                        onChanged: saving || onTargetChanged == null
                            ? null
                            : (value) {
                                if (value != null) onTargetChanged!(value);
                              }),
                    const SizedBox(height: AppSpace.s12),
                    const Text(
                        'Đây là mục tiêu tự chọn, không phải điểm đánh giá. Chưa có kết quả placement được xác minh.'),
                    if (saving) const LinearProgressIndicator(),
                  ]))),
      const LearningSection('Dấu chân học tập'),
      LearningGrid(compact: true, children: [
        LearningStat(
            label: 'Chuỗi ngày học',
            value: '${data.streak}',
            icon: Icons.local_fire_department_outlined),
        LearningStat(
            label: 'Ngày có hoạt động đã lưu',
            value: '${data.activityDays}',
            icon: Icons.calendar_today_outlined),
        LearningStat(
            label: 'Từ yêu thích',
            value: '${data.favoriteCount}',
            icon: Icons.bookmark_outline),
        LearningStat(
            label: 'Bộ thẻ hoàn thành',
            value: '${data.completedDecks}',
            icon: Icons.task_alt),
      ]),
      if (data.studyDates.isNotEmpty)
        TextButton.icon(
            icon: const Icon(Icons.calendar_month_outlined),
            label: const Text('Xem ngày học đã lưu'),
            onPressed: () => _showStudyDates(context)),
      const LearningSection('Lịch sử Quiz bộ A1'),
      if (data.history.isEmpty)
        const LearningStatePanel(
            kind: LearningStateKind.empty,
            title: 'Chưa có lần luyện Quiz A1',
            message: 'Kết quả thật sẽ xuất hiện sau khi bạn luyện tập.')
      else ...[
        for (final quiz in data.history)
          Card(
              child: ListTile(
            leading: const Icon(Icons.fact_check_outlined),
            title:
                Text('${quiz.correctAnswers}/${quiz.totalQuestions} câu đúng'),
            subtitle: Text(
                quiz.completedAt.toLocal().toIso8601String().split('T').first),
          ))
      ],
      const LearningSection('Nội dung của bạn'),
      Card(
          child: Column(children: [
        ListTile(
            leading: const Icon(Icons.style_outlined),
            title: const Text('Bộ thẻ cá nhân'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/personal-decks')),
        const Divider(height: 1),
        ListTile(
            leading: const Icon(Icons.menu_book_outlined),
            title: const Text('Lộ trình & học liệu'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go('/learning')),
      ])),
      const SizedBox(height: AppSpace.s24),
      CustomButton(
          label: 'Đăng xuất',
          destructive: true,
          onPressed: onLogout,
          icon: Icons.logout),
    ]);
  }

  void _showStudyDates(BuildContext context) {
    final dates = data.studyDates.toList()..sort((a, b) => b.compareTo(a));
    showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) => SafeArea(
            child: SizedBox(
                height: MediaQuery.sizeOf(context).height * .7,
                child: Column(children: [
                  Padding(
                      padding: const EdgeInsets.all(AppSpace.s20),
                      child: Text('Hoạt động học tập đã lưu',
                          style: Theme.of(context).textTheme.titleLarge)),
                  Expanded(
                      child: ListView.builder(
                          itemCount: dates.length,
                          itemBuilder: (_, index) => ListTile(
                              leading:
                                  const Icon(Icons.event_available_outlined),
                              title: Text(dates[index])))),
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Đóng')),
                ]))));
  }
}
