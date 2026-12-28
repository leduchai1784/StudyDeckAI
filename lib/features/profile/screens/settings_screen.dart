import '../../../core/storage/user_scope.dart';
import '../../../core/widgets/custom_loading.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../services/auth_service.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show appBuildName, appBuildNumber;
import '../../../shared/widgets/studydeck_policy.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/theme_mode_picker.dart';
import '../../notifications/services/study_reminder_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  final AuthService _authService = AuthService();
  bool _isSigningOut = false;
  final _lease = UserScope.instance.capture();
  final _reminders = StudyReminderService.instance;
  // A slow passive read must not hold the shared service's synchronization
  // future hostage when opening the full reminder route. Writes and owner
  // changes stay on the application singleton.
  final _reader = StudyReminderService();
  int _request = 0;
  StudyReminderStatus? _status;
  bool _busy = false;
  bool _detailsOpen = false;
  String? _notice;

  bool get _current => _lease.isCurrent && _lease.owner != null;

  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_ownerChanged);
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_ownerChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _ownerChanged() {
    if (!mounted || _lease.isCurrent) return;
    setState(() {
      _status = null;
      _notice = null;
      _busy = false;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_detailsOpen) _refresh();
  }

  Future<void> _refresh() => _updateReminder();

  Future<void> _updateReminder({bool? enable}) async {
    if (!mounted || !_current || !_reminders.supported || _busy ||
        _detailsOpen || (enable != null && _status == null)) {
      return;
    }
    final request = ++_request;
    setState(() {
      _busy = true;
      _notice = null;
      if (enable == null) _status = null;
    });
    try {
      // Use the same initial local time as StudyReminderScreen. Only an
      // explicit switch action may request notification permission.
      final result = await (switch (enable) {
        null => _reader.status(_lease),
        true => _reminders.enableAt(_lease, 19 * 60),
        false => _reminders.disable(_lease),
      });
      if (!mounted || !_current || request != _request) return;
      setState(() {
        _status = result;
        if (enable == true && !result.enabled) {
          _notice = 'Chưa bật được. Kiểm tra quyền thông báo trên Android.';
        }
      });
    } catch (_) {
      if (!mounted || !_current || request != _request) return;
      setState(() {
        _status = null;
        _notice = 'Chưa xác nhận được trạng thái nhắc nhở.';
      });
    } finally {
      if (mounted && _current && request == _request) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _openReminder() async {
    // A passive status read must not block the detail route. A pending
    // switch write still owns the controls until Android confirms it.
    if (!mounted || !_current || (_busy && _status != null) ||
        _detailsOpen || kIsWeb) {
      return;
    }
    ++_request;
    _busy = false;
    _detailsOpen = true;
    try {
      await context.push('/settings/reminders');
    } finally {
      _detailsOpen = false;
      if (mounted && _current) await _refresh();
    }
  }

  List<Widget> _reminderRows() {
    const title = 'Nhắc nhở học tập';
    const icon = Icons.notifications_none_rounded;
    if (!_reminders.supported) {
      return [
        _row(icon, title, status: 'Chỉ Android',
            onTap: !kIsWeb && _current ? _openReminder : null,
            trailing: kIsWeb ? const Switch(value: false, onChanged: null) : null),
      ];
    }
    if (!_current) {
      return [_row(icon, title, status: 'Đăng nhập để sử dụng')];
    }
    final status = _status;
    if (status == null) {
      return [
        _row(icon, title,
            status: _busy ? 'Đang kiểm tra…' : _notice,
            onTap: _openReminder),
        if (!_busy)
          TextButton(onPressed: _refresh, child: const Text('Thử lại')),
      ];
    }
    final minute = status.minuteOfDay;
    return [
      MergeSemantics(
        child: _row(icon, title, status: _notice,
            trailing: Switch(
              value: status.enabled,
              onChanged: _busy ? null : (value) => _updateReminder(enable: value),
            )),
      ),
      if (status.enabled && minute != null)
        _row(Icons.schedule_outlined, 'Giờ nhắc mỗi ngày',
            status: TimeOfDay(hour: minute ~/ 60, minute: minute % 60)
                .format(context),
            onTap: _busy ? null : _openReminder),
    ];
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

  String get _version {
    const name = appBuildName;
    const number = appBuildNumber;
    // Flutter tests may omit both build defines. The fixture checks this
    // fallback against pubspec.yaml so a release bump cannot silently drift.
    if (name == null || name.isEmpty) return 'StudyDeck AI · Phiên bản 1.0.0+1';
    final suffix = number == null || number.isEmpty ? '' : '+$number';
    return 'StudyDeck AI · Phiên bản $name$suffix';
  }

  void _showPolicies() {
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
                Row(children: [
                  Expanded(
                    child: Text('Điều khoản & chính sách',
                        style: Theme.of(sheetContext).textTheme.titleLarge),
                  ),
                  IconButton(
                    tooltip: 'Đóng',
                    onPressed: () => Navigator.pop(sheetContext),
                    icon: const Icon(Icons.close),
                  ),
                ]),
                const SizedBox(height: AppSpace.s16),
                _group([
                  _row(Icons.article_outlined, StudyDeckPolicy.terms.label,
                      onTap: () => StudyDeckPolicy.terms.show(sheetContext)),
                  _row(Icons.privacy_tip_outlined, StudyDeckPolicy.privacy.label,
                      onTap: () => StudyDeckPolicy.privacy.show(sheetContext)),
                  _row(Icons.storage_outlined, 'Quản lý dữ liệu',
                      status: 'Chưa hỗ trợ'),
                  _row(Icons.person_remove_outlined, 'Xóa tài khoản',
                      status: 'Chưa hỗ trợ', destructive: true),
                ]),
              ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isSigningOut) return const Scaffold(body: CustomLoading());
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cài đặt'),
        automaticallyImplyLeading: false,
        leading: const AppBackButton(),
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(builder: (context, constraints) {
          // Normal page scrolling: only scroll when the rows actually
          // exceed the viewport. Never vertically center the content.
          return ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(overscroll: false),
            child: SingleChildScrollView(
              key: const ValueKey('settings-content-scroll'),
              primary: false,
              physics: const ClampingScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: Align(
                alignment: Alignment.topCenter,
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: AppSpace.pageWidth),
                  child: Padding(
                    padding: EdgeInsets.all(
                        AppSpace.pagePadding(constraints.maxWidth)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _heading('Tùy chỉnh', first: true),
                        _group([
                          const ThemeModePicker(),
                          _row(Icons.volume_up_outlined, 'Âm thanh học tập',
                              onTap: () => context.push('/settings/audio')),
                          ..._reminderRows(),
                        ]),
                        _heading('Tài khoản & hỗ trợ'),
                        _group([
                          _row(Icons.help_outline_rounded, 'Trợ giúp & góp ý',
                              onTap: () => context.push('/settings/help')),
                          _row(Icons.shield_outlined, 'Điều khoản & chính sách',
                              onTap: _showPolicies),
                          _row(Icons.logout_rounded,
                              _isSigningOut ? 'Đang đăng xuất…' : 'Đăng xuất',
                              onTap: _isSigningOut ? null : _handleSignOut,
                              destructive: true,
                              showChevron: false),
                        ]),
                        const SizedBox(height: AppSpace.s16),
                        Text(_version,
                            key: const ValueKey('settings-build-version'),
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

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
          Widget? trailing,
          VoidCallback? onTap,
          bool destructive = false,
          bool showChevron = true}) =>
      LayoutBuilder(builder: (context, constraints) {
        final type = Theme.of(context).textTheme;
        final inline = trailing == null && constraints.maxWidth >= 340 &&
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
                if (trailing != null) trailing,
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
