import '../../../core/widgets/custom_loading.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../app/theme.dart';
import '../../../models/user_profile.dart';
import '../../../services/user_service.dart';
import '../../../shared/utils/avatar_helper.dart';
import '../../../shared/utils/date_formatter.dart';
import '../widgets/avatar_editor_dialog.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/custom_button.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final UserService _userService = UserService();
  final ImagePicker _picker = ImagePicker();

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _dobController = TextEditingController();

  String? _avatarUrl;
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isUpdatingAvatar = false;

  @override
  void initState() {
    super.initState();
    _loadUserInfo();
  }

  Future<void> _loadUserInfo() async {
    // 1. Pre-fill from SharedPreferences for instant UI rendering
    final prefs = await _userService.cachedPresentation();
    final cachedName = prefs['user_name'];
    final cachedEmail = prefs['user_email'];
    final cachedAvatar = prefs['user_avatar'];

    if (cachedName != null && cachedName.isNotEmpty) {
      _nameController.text = cachedName;
    }
    if (cachedEmail != null && cachedEmail.isNotEmpty) {
      _emailController.text = cachedEmail;
    }
    if (cachedAvatar != null && cachedAvatar.isNotEmpty) {
      _avatarUrl = cachedAvatar;
    }

    // 2. Fetch fresh user info from API
    final res = await _userService.getUserInfo();
    final u = _userService.parseUserData(res);
    if (u != null) {
      final profile = UserProfileModel.fromJson(u);

      final first =
          (u['firstname'] as String? ?? u['first_name'] as String? ?? '')
              .trim();
      final last =
          (u['lastname'] as String? ?? u['last_name'] as String? ?? '').trim();
      final combined = '$first $last'.trim();

      if (combined.isNotEmpty) {
        _nameController.text = combined;
      } else if (profile.fullName.isNotEmpty &&
          profile.fullName != 'Thành viên StudyDeck') {
        _nameController.text = profile.fullName;
      }
      if (profile.email != null && profile.email!.isNotEmpty) {
        _emailController.text = profile.email!;
      }
      if (profile.displayDob.isNotEmpty) {
        _dobController.text = profile.displayDob;
      }
      if (profile.avatar != null && profile.avatar!.isNotEmpty) {
        _avatarUrl = profile.avatar;
      }
    }

    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _pickAndUploadAvatar(ImageSource source) async {
    try {
      final XFile? image = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 92,
      );

      if (image != null) {
        final bytes = await image.readAsBytes();
        if (!mounted) return;

        await AvatarEditorDialog.show(
          context,
          imageBytes: bytes,
          onConfirm: (croppedBytes) async {
            setState(() {
              _isUpdatingAvatar = true;
            });

            final base64String =
                'data:image/png;base64,${base64Encode(croppedBytes)}';
            final res =
                await _userService.updateAvatar(base64Avatar: base64String);

            if (!mounted) return false;

            setState(() {
              _isUpdatingAvatar = false;
            });

            if (res['success'] == true) {
              final u = _userService.parseUserData(res);
              final newAvatar =
                  u?['avatar'] as String? ?? u?['avatar_url'] as String?;
              if (newAvatar != null && mounted) {
                setState(() {
                  _avatarUrl = newAvatar;
                });
              }
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('🎉 Cập nhật ảnh đại diện thành công!'),
                    backgroundColor: Colors.green,
                  ),
                );
              }
              return true;
            } else {
              final msg =
                  res['message'] as String? ?? 'Cập nhật avatar thất bại.';
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                      content: Text('❌ $msg'), backgroundColor: Colors.red),
                );
              }
              return false;
            }
          },
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isUpdatingAvatar = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Lỗi tải/chụp ảnh: $e'), backgroundColor: Colors.red),
      );
    }
  }

  void _showAvatarPickerModal() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(AppRadius.hero)),
      ),
      builder: (context) => Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.of(context).outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: AppSpace.s16),
            Text(
              'Thay Đổi Ảnh Đại Diện',
              style: Theme.of(context).textTheme.titleMedium!.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.of(context).onSurface),
            ),
            const SizedBox(height: AppSpace.s16),
            ListTile(
              leading: Icon(Icons.camera_alt_outlined,
                  color: AppColors.of(context).primary),
              title: Text('Chụp ảnh mới bằng Camera',
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      color: AppColors.of(context).onSurface,
                      fontWeight: FontWeight.w600)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: AppColors.of(context).outlineVariant),
              ),
              tileColor: AppColors.backgroundOf(context),
              onTap: () {
                Navigator.pop(context);
                _pickAndUploadAvatar(ImageSource.camera);
              },
            ),
            const SizedBox(height: AppSpace.s8),
            ListTile(
              leading: Icon(Icons.photo_library_outlined,
                  color: AppColors.of(context).primary),
              title: Text('Chọn ảnh từ Thư viện ảnh',
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(
                      color: AppColors.of(context).onSurface,
                      fontWeight: FontWeight.w600)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: AppColors.of(context).outlineVariant),
              ),
              tileColor: AppColors.backgroundOf(context),
              onTap: () {
                Navigator.pop(context);
                _pickAndUploadAvatar(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleSave() async {
    final fullName = _nameController.text.trim();

    if (fullName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng nhập Họ và Tên của bạn.'),
          backgroundColor: AppTheme.brandAccent,
        ),
      );
      return;
    }

    final parts = fullName.split(RegExp(r'\s+'));
    final String firstname;
    final String lastname;
    if (parts.length == 1) {
      firstname = parts.first;
      lastname = parts.first;
    } else {
      firstname = parts.first;
      lastname = parts.sublist(1).join(' ');
    }

    setState(() {
      _isSaving = true;
    });

    final res = await _userService.updateUserInfo(
      firstname: firstname,
      lastname: lastname,
      dob: DateFormatter.toApiDate(_dobController.text.trim()),
    );

    if (!mounted) return;

    setState(() {
      _isSaving = false;
    });

    if (res['success'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🎉 Cập nhật thông tin hồ sơ thành công!'),
          backgroundColor: AppTheme.brandSuccess,
        ),
      );
      context.pop();
    } else {
      final msg =
          res['message'] as String? ?? 'Cập nhật thất bại. Vui lòng thử lại.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('❌ $msg'),
          backgroundColor: AppColors.of(context).error,
        ),
      );
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _dobController.dispose();
    super.dispose();
  }

  InputDecoration _buildInputDecoration({
    required String hintText,
    IconData? trailingIcon,
    bool readOnly = false,
  }) =>
      InputDecoration(
        hintText: hintText,
        suffixIcon: trailingIcon == null
            ? null
            : Icon(trailingIcon,
                size: AppDimensions.iconSmall,
                color: AppColors.of(context).onSurfaceVariant),
        filled: true,
        fillColor: readOnly
            ? AppColors.backgroundOf(context)
            : AppColors.of(context).surface,
        contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpace.s16, vertical: AppSpace.s12),
      );

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.s8),
        child: Text(text, style: Theme.of(context).textTheme.titleSmall),
      );

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final image = AvatarHelper.imageProvider(_avatarUrl);
    final avatarBusy = _isSaving || _isUpdatingAvatar;
    return LearningPage(
      title: 'Chỉnh sửa hồ sơ',
      showBackButton: true,
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: _isLoading
                ? const LearningStatePanel(kind: LearningStateKind.loading)
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Semantics(
                          button: true,
                          label: 'Đổi ảnh đại diện',
                          child: InkWell(
                            onTap: avatarBusy ? null : _showAvatarPickerModal,
                            customBorder: const CircleBorder(),
                            child: Stack(children: [
                              CircleAvatar(
                                radius: AppDimensions.avatarProfile / 2,
                                backgroundColor:
                                    AppColors.of(context).primaryContainer,
                                backgroundImage: image,
                                onBackgroundImageError:
                                    image == null ? null : (_, __) {},
                                child: image == null
                                    ? Icon(Icons.person_outline_rounded,
                                        size: AppDimensions.iconExtraLarge,
                                        color: AppColors.of(context).primary)
                                    : null,
                              ),
                              Positioned(
                                bottom: 0,
                                right: 0,
                                child: Container(
                                  padding: const EdgeInsets.all(AppSpace.s4),
                                  decoration: BoxDecoration(
                                      color: AppColors.of(context).primary,
                                      shape: BoxShape.circle),
                                  child: Icon(Icons.camera_alt_outlined,
                                      color: AppColors.of(context).onPrimary,
                                      size: AppDimensions.iconSmall),
                                ),
                              ),
                              if (_isUpdatingAvatar)
                                Positioned.fill(
                                  child: DecoratedBox(
                                    decoration: const BoxDecoration(
                                        color: Colors.black45,
                                        shape: BoxShape.circle),
                                    child: Center(
                                        child: CustomLoading(
                                            color: AppColors.of(context)
                                                .onPrimary)),
                                  ),
                                ),
                            ]),
                          ),
                        ),
                      ),
                      Center(
                        child: TextButton(
                            onPressed:
                                avatarBusy ? null : _showAvatarPickerModal,
                            child: const Text('Đổi ảnh đại diện')),
                      ),
                      const SizedBox(height: AppSpace.s12),
                      _label('Họ và tên'),
                      TextField(
                        controller: _nameController,
                        style: type.bodyMedium!
                            .copyWith(color: AppColors.of(context).onSurface),
                        keyboardType: TextInputType.name,
                        textInputAction: TextInputAction.next,
                        decoration: _buildInputDecoration(
                            hintText: 'Nhập họ và tên đầy đủ'),
                      ),
                      const SizedBox(height: AppSpace.s16),
                      _label('Email tài khoản'),
                      TextField(
                        controller: _emailController,
                        readOnly: true,
                        style: type.bodyMedium!
                            .copyWith(color: AppColors.of(context).onSurface),
                        decoration: _buildInputDecoration(
                            hintText: 'Email đăng nhập',
                            trailingIcon: Icons.lock_outline_rounded,
                            readOnly: true),
                      ),
                      const SizedBox(height: AppSpace.s16),
                      _label('Ngày sinh'),
                      TextField(
                        controller: _dobController,
                        keyboardType: TextInputType.datetime,
                        textInputAction: TextInputAction.done,
                        style: type.bodyMedium!
                            .copyWith(color: AppColors.of(context).onSurface),
                        decoration: _buildInputDecoration(
                            hintText: 'dd/mm/yyyy',
                            trailingIcon: Icons.calendar_today_outlined),
                      ),
                      const SizedBox(height: AppSpace.s16),
                      CustomButton(
                          label: 'Lưu thay đổi',
                          loading: _isSaving,
                          onPressed: avatarBusy ? null : _handleSave),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}
