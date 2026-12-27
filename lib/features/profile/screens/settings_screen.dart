import '../../../core/storage/user_scope.dart';
import '../../../core/widgets/custom_loading.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../services/auth_service.dart';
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
                  status: 'Chưa hỗ trợ chỉnh'),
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
