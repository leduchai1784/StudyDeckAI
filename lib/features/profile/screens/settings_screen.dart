import '../../../core/storage/user_scope.dart';
import '../../../core/widgets/custom_loading.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../services/auth_service.dart';
import '../../../services/roadmap_preferences_service.dart';
import '../../../shared/widgets/studydeck_policy.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/theme_mode_picker.dart';
import '../../notifications/services/study_reminder_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final AuthService _authService = AuthService();
  bool _isSigningOut = false;
  final _durationLease = UserScope.instance.capture();
  final _preferences = RoadmapPreferencesService();
  int? _minutes;
  bool _durationLoading = false, _durationReadFailed = false;
  bool _durationSaving = false, _durationRefreshPending = false;
  int _durationVersion = 0;

  bool get _canEditDuration =>
      _durationLease.isCurrent && _durationLease.owner != null;

  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_durationScopeChanged);
    RoadmapPreferencesService.changes.addListener(_preferencesChanged);
    _loadDuration();
  }

  void _durationScopeChanged() {
    if (!mounted || _durationLease.isCurrent) return;
    ++_durationVersion;
    setState(() {
      _minutes = null;
      _durationLoading = false;
      _durationReadFailed = false;
      _durationSaving = false;
      _durationRefreshPending = false;
    });
  }

  void _preferencesChanged() {
    if (!mounted || !_canEditDuration) return;
    if (_durationSaving) {
      _durationRefreshPending = true;
    } else {
      _loadDuration();
    }
  }

  @override
  void dispose() {
    ++_durationVersion;
    UserScope.instance.removeListener(_durationScopeChanged);
    RoadmapPreferencesService.changes.removeListener(_preferencesChanged);
    super.dispose();
  }

  Future<void> _loadDuration() async {
    if (!mounted || !_canEditDuration) return;
    final version = ++_durationVersion;
    setState(() {
      _durationLoading = true;
      _durationReadFailed = false;
    });
    bool current() =>
        mounted && _canEditDuration && version == _durationVersion;
    try {
      final plan = await _preferences.load();
      if (current()) setState(() => _minutes = plan.minutes);
    } catch (_) {
      if (current()) {
        setState(() {
          _minutes = null;
          _durationReadFailed = true;
        });
      }
    } finally {
      if (current()) setState(() => _durationLoading = false);
    }
  }

  String get _durationStatus {
    if (!_durationLease.isCurrent) return 'Phiên đăng nhập đã thay đổi';
    if (_durationLease.owner == null) return 'Đăng nhập để chỉnh';
    if (_durationSaving) return 'Đang lưu';
    if (_durationLoading) return 'Đang tải';
    if (_durationReadFailed) return 'Chưa đọc được · Thử lại';
    return _minutes == null ? 'Chưa đặt' : '$_minutes phút/ngày';
  }

  VoidCallback? get _durationAction {
    if (!_canEditDuration || _durationLoading || _durationSaving) return null;
    return _durationReadFailed ? _loadDuration : _editDuration;
  }

  Future<void> _editDuration() async {
    if (!_canEditDuration || _durationLoading || _durationSaving ||
        _durationReadFailed) {
      return;
    }
    final original = _minutes;
    int? selected = original;
    final picked = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: AppSpace.readingWidth),
      builder: (sheetContext) => ListenableBuilder(
        listenable: _durationLease.scope,
        builder: (context, _) {
          if (!_canEditDuration) {
            return SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Phiên đăng nhập đã thay đổi.'),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Đóng'),
                  ),
                ],
              ),
            );
          }
          return StatefulBuilder(
            builder: (context, setDraft) => SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                    AppSpace.s20, 0, AppSpace.s20, AppSpace.s20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Thời gian học mỗi ngày',
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: AppSpace.s8),
                    const Text(
                        'Mục tiêu tổng thời gian học thực tế trong ngày, không phải thời lượng tối thiểu của từng bài.'),
                    const SizedBox(height: AppSpace.s16),
                    Wrap(
                      spacing: AppSpace.s8,
                      runSpacing: AppSpace.s8,
                      children: [
                        for (final minutes in RoadmapPreferencesService.durations)
                          ChoiceChip(
                            label: Text('$minutes phút'),
                            selected: selected == minutes,
                            onSelected: (_) =>
                                setDraft(() => selected = minutes),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.s16),
                    FilledButton(
                      onPressed: selected == null || selected == original
                          ? null
                          : () {
                              if (_canEditDuration) {
                                Navigator.pop(context, selected);
                              }
                            },
                      child: const Text('Lưu mục tiêu'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Hủy'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    if (!mounted || !_canEditDuration || picked == null ||
        picked == original || _durationSaving) {
      return;
    }
    setState(() => _durationSaving = true);
    try {
      await _preferences.saveMinutes(picked);
      if (mounted && _canEditDuration) {
        setState(() => _minutes = picked);
      }
    } catch (_) {
      if (mounted && _canEditDuration) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Chưa lưu được mục tiêu. Vui lòng thử lại.')));
      }
    } finally {
      if (mounted && _canEditDuration) {
        setState(() => _durationSaving = false);
        if (_durationRefreshPending) {
          _durationRefreshPending = false;
          _loadDuration();
        }
      }
    }
  }

  Future<void> _handleSignOut() async {
    if (_isSigningOut) return;
    final lease = UserScope.instance.capture();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Đăng Xuất',
            style: Theme.of(context)
                .textTheme
                .titleSmall!
                .copyWith(fontWeight: FontWeight.bold)),
        content: const Text(
            'Bạn có chắc chắn muốn đăng xuất khỏi tài khoản StudyDeck AI?'),
        scrollable: true,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.hero)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Hủy',
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium!
                    .copyWith(color: AppColors.of(context).onSurfaceVariant)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.of(context).error,
              foregroundColor: AppColors.of(context).onError,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button)),
            ),
            child: Text('Đăng Xuất',
                style: Theme.of(context).textTheme.titleSmall!.copyWith(
                    color: AppColors.of(context).onError,
                    fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;
    // A token refresh keeps the lease, but signing out and back in does not.
    if (!lease.isCurrent || lease.owner == null) {
      if (_authService.currentSession?.isExpired == true) {
        context.go('/reauth');
      }
      return;
    }
    setState(() => _isSigningOut = true);
    try {
      await _authService.signOut();
      if (!mounted) return;
      if (_authService.currentSession == null) {
        context.go('/onboarding');
      } else {
        setState(() => _isSigningOut = false);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSigningOut = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chưa thể đăng xuất. Vui lòng thử lại.')),
      );
    }
  }

  // Current pubspec.yaml version; a release build can supply APP_VERSION.
  static const _appVersion =
      String.fromEnvironment('APP_VERSION', defaultValue: '1.0.0+1');

  void _showPrivacyAndData() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: AppSpace.readingWidth),
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
              AppSpace.s20, 0, AppSpace.s20, AppSpace.s20),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Quyền riêng tư & dữ liệu',
                    style: Theme.of(sheetContext).textTheme.titleLarge),
                const SizedBox(height: AppSpace.s16),
                _group([
                  _row(Icons.privacy_tip_outlined, 'Chính sách bảo mật',
                      onTap: () => StudyDeckPolicy.privacy.show(sheetContext)),
                  _row(Icons.storage_outlined, 'Quản lý dữ liệu',
                      status: 'Chưa hỗ trợ'),
                  _row(Icons.person_remove_outlined, 'Xóa tài khoản',
                      status: 'Chưa hỗ trợ', destructive: true),
                ]),
                const SizedBox(height: AppSpace.s12),
                TextButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    child: const Text('Đóng')),
              ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _isSigningOut
      ? const Scaffold(body: CustomLoading())
      : LearningPage(
          title: 'Cài đặt',
          showBackButton: true,
          children: [
            _heading('Tài khoản', first: true),
            _group([
              _row(Icons.person_outline_rounded, 'Thông tin hồ sơ',
                  onTap: () => context.push('/edit-profile')),
              _row(Icons.shield_outlined, 'Quyền riêng tư & dữ liệu',
                  onTap: _showPrivacyAndData),
            ]),
            _heading('Tùy chọn học tập'),
            _group([
              _row(Icons.flag_outlined, 'Mục tiêu & trình độ',
                  onTap: () => context.go('/profile')),
              _row(Icons.schedule_outlined, 'Thời gian học mỗi ngày',
                  status: _durationStatus, onTap: _durationAction),
              _row(Icons.notifications_none_rounded, 'Nhắc nhở học tập',
                  status: StudyReminderService.instance.supported
                      ? null
                      : 'Chỉ Android',
                  onTap: () => context.push('/settings/reminders')),
            ]),
            _heading('Ứng dụng'),
            _group([
              _row(Icons.language_outlined, 'Ngôn ngữ giao diện',
                  status: 'Tiếng Việt · cố định'),
              const ThemeModePicker(),
              _row(Icons.volume_up_outlined, 'Âm thanh học tập',
                  onTap: () => context.push('/settings/audio')),
            ]),
            _heading('Hỗ trợ & pháp lý'),
            _group([
              _row(Icons.help_outline_rounded, 'Trợ giúp & góp ý',
                  onTap: () => context.push('/settings/help')),
              _row(Icons.article_outlined, 'Điều khoản sử dụng',
                  onTap: () => StudyDeckPolicy.terms.show(context)),
              _row(Icons.privacy_tip_outlined, 'Chính sách bảo mật',
                  onTap: () => StudyDeckPolicy.privacy.show(context)),
            ]),
            const SizedBox(height: AppSpace.s20),
            _group([
              _row(Icons.logout_rounded,
                  _isSigningOut ? 'Đang đăng xuất…' : 'Đăng xuất',
                  onTap: _isSigningOut ? null : _handleSignOut,
                  destructive: true,
                  showChevron: false),
            ]),
            const SizedBox(height: AppSpace.s16),
            Text('StudyDeck AI · Phiên bản $_appVersion',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall),
          ],
        );

  Widget _heading(String title, {bool first = false}) => Padding(
        padding:
            EdgeInsets.only(top: first ? 0 : AppSpace.s20, bottom: AppSpace.s8),
        child: Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
      );

  Widget _group(List<Widget> rows) => Card(
        clipBehavior: Clip.antiAlias,
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              const Divider(
                  height: 1,
                  indent: AppSpace.s16 + AppDimensions.iconSmall + AppSpace.s12,
                  endIndent: AppSpace.s16),
            rows[i],
          ],
        ]),
      );

  Widget _row(IconData icon, String title,
          {String? status,
          VoidCallback? onTap,
          bool destructive = false,
          bool showChevron = true}) =>
      LayoutBuilder(builder: (context, constraints) {
        final type = Theme.of(context).textTheme;
        final inline = constraints.maxWidth >= 340 &&
            MediaQuery.textScalerOf(context).scale(14) <= 17;
        final foreground = destructive
            ? AppColors.of(context).error
            : AppColors.of(context).onSurface;
        return InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(minHeight: AppDimensions.touchTarget),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.s16, vertical: AppSpace.s12),
              child: Row(children: [
                Icon(icon,
                    size: AppDimensions.iconSmall,
                    color: destructive
                        ? AppColors.of(context).error
                        : AppColors.of(context).primary),
                const SizedBox(width: AppSpace.s12),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(title,
                            style: type.bodyMedium!.copyWith(
                                color: foreground,
                                fontWeight: destructive
                                    ? FontWeight.w600
                                    : FontWeight.w400)),
                        if (status != null && !inline) ...[
                          const SizedBox(height: AppSpace.s4),
                          Text(status, style: type.bodySmall),
                        ],
                      ]),
                ),
                if (status != null && inline) ...[
                  const SizedBox(width: AppSpace.s12),
                  ConstrainedBox(
                    constraints:
                        BoxConstraints(maxWidth: constraints.maxWidth * .38),
                    child: Text(status,
                        textAlign: TextAlign.end, style: type.bodySmall),
                  ),
                ],
                if (onTap != null && showChevron) ...[
                  const SizedBox(width: AppSpace.s8),
                  Icon(Icons.chevron_right_rounded,
                      size: AppDimensions.iconSmall,
                      color: AppColors.of(context).onSurfaceVariant),
                ],
              ]),
            ),
          ),
        );
      });
}
