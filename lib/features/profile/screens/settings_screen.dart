import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../services/auth_service.dart';
import '../../../shared/widgets/app_back_button.dart';
import '../../../shared/widgets/studydeck_policy.dart';
import '../../../shared/widgets/learning_ui.dart';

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
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Đăng Xuất',
            style: TextStyle(fontWeight: FontWeight.bold)),
        content: const Text(
            'Bạn có chắc chắn muốn đăng xuất khỏi tài khoản StudyDeck AI?'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy',
                style: TextStyle(color: AppTheme.brandTextMuted)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.brandError,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Đăng Xuất',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;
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

  void _showSupportModal() {
    showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) => SafeArea(
            child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpace.s24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const LearningStatePanel(
                      kind: LearningStateKind.unavailable,
                      title: 'Hỗ trợ & trợ giúp',
                      message:
                          'Kênh hỗ trợ chưa được xác nhận. Thông tin liên hệ sẽ được cập nhật khi sẵn sàng.'),
                  const SizedBox(height: AppSpace.s16),
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Đóng')),
                ]))));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.brandBackground,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Cài Đặt Tài Khoản',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        backgroundColor: AppTheme.brandSurface,
        foregroundColor: AppTheme.brandTextPrimary,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: AppTheme.brandBorder, height: 1),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // NHÓM 1: TÀI KHOẢN
                  _buildSectionHeader('TÀI KHOẢN'),
                  const SizedBox(height: 10),
                  _buildMenuItem(
                    icon: Icons.edit_note,
                    title: 'Thông Tin Hồ Sơ',
                    onTap: () => context.push('/edit-profile'),
                  ),
                  const SizedBox(height: 24),

                  // NHÓM 2: ỨNG DỤNG & HỖ TRỢ
                  _buildSectionHeader('CÀI ĐẶT ỨNG DỤNG & HỖ TRỢ'),
                  const SizedBox(height: 10),
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: AppTheme.brandSurface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.brandBorder),
                    ),
                    child: const ListTile(
                      leading: Icon(Icons.notifications_active_outlined,
                          color: AppTheme.brandTextPrimary),
                      title: Text('Thông Báo Học Tập',
                          style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                              color: AppTheme.brandTextPrimary)),
                      subtitle: Text(
                          'Nhắc học trên thiết bị chưa được triển khai.'),
                      trailing: Tooltip(
                          message: 'Chưa khả dụng',
                          child: Icon(Icons.notifications_off_outlined)),
                    ),
                  ),
                  _buildMenuItem(
                    icon: Icons.headset_mic_outlined,
                    title: 'Hỗ Trợ & Trợ Giúp',
                    onTap: _showSupportModal,
                  ),
                  _buildMenuItem(
                    icon: Icons.gavel_outlined,
                    title: 'Điều Khoản Sử Dụng',
                    onTap: () => StudyDeckPolicy.terms.show(context),
                  ),
                  _buildMenuItem(
                    icon: Icons.privacy_tip_outlined,
                    title: 'Chính Sách Bảo Mật',
                    onTap: () => StudyDeckPolicy.privacy.show(context),
                  ),
                  const SizedBox(height: 24),

                  // NHÓM 3: PHIÊN ĐĂNG NHẬP
                  _buildSectionHeader('PHIÊN ĐĂNG NHẬP'),
                  const SizedBox(height: 10),
                  _buildMenuItem(
                    icon: Icons.logout,
                    title: _isSigningOut
                        ? 'Đang đăng xuất…'
                        : 'Đăng Xuất Tài Khoản',
                    titleColor: AppTheme.brandError,
                    iconColor: AppTheme.brandError,
                    onTap: _isSigningOut ? null : _handleSignOut,
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.bold,
        color: AppTheme.brandTextMuted,
        letterSpacing: 0.8,
      ),
    );
  }

  Widget _buildMenuItem({
    required IconData icon,
    required String title,
    String? subtitle,
    required VoidCallback? onTap,
    Color? titleColor,
    Color? iconColor,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: AppTheme.brandSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppTheme.brandBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          onTap: onTap,
          leading: Icon(icon, color: iconColor ?? AppTheme.brandTextPrimary),
          title: Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 14,
              color: titleColor ?? AppTheme.brandTextPrimary,
            ),
          ),
          subtitle: subtitle != null
              ? Text(
                  subtitle,
                  style: const TextStyle(
                      fontSize: 12, color: AppTheme.brandTextSecondary),
                )
              : null,
          trailing: const Icon(Icons.chevron_right,
              size: 20, color: AppTheme.brandTextMuted),
        ),
      ),
    );
  }
}
