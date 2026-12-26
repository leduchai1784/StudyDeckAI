import '../../../core/widgets/custom_loading.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../app/theme.dart';
import '../../../core/storage/user_scope.dart';
import '../../../models/user_profile.dart';
import '../../../services/user_service.dart';
import '../../../shared/utils/avatar_helper.dart';
import '../../../shared/utils/date_formatter.dart';
import '../widgets/avatar_editor_dialog.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/custom_button.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key, this.pickAvatar});

  // Inject a synthetic picker in widget tests; production opens the platform picker.
  final Future<XFile?> Function(ImageSource source)? pickAvatar;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final UserService _userService = UserService();
  final _lease = UserScope.instance.capture();
  final ImagePicker _picker = ImagePicker();

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  String _initialDob = '';
  final _dobController = TextEditingController();

  String? _avatarUrl;
  bool _loadFailed = false;
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isUpdatingAvatar = false;

  @override
  void initState() {
    super.initState();
    UserScope.instance.addListener(_onScopeChanged);
    _loadUserInfo();
  }

  void _onScopeChanged() {
    if (!mounted || _lease.isCurrent) return;
    setState(() {
      _avatarUrl = null;
      _isLoading = false;
      _isSaving = false;
      _isUpdatingAvatar = false;
      _nameController.clear();
      _emailController.clear();
      _initialDob = '';
      _dobController.clear();
    });
  }

  Future<void> _loadUserInfo() async {
    if (!_lease.isCurrent) return;
    setState(() {
      _isLoading = true;
      _loadFailed = false;
    });
    try {
      await _readProfile();
    } catch (_) {
      _loadFailed = true;
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _readProfile() async {
    final prefs = await _userService.cachedPresentation();
    if (!mounted || !_lease.isCurrent) return;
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
    if (!mounted || !_lease.isCurrent) return;
    final u = _userService.parseUserData(res);
    if (res['success'] != true || u == null) {
      // Cached presentation has no DOB. Saving it could erase the stored date.
      _loadFailed = true;
      return;
    } else {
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
        _initialDob = _displayDob(profile.dob);
        _dobController.text = _initialDob;
      }
      if (profile.avatar != null && profile.avatar!.isNotEmpty) {
        _avatarUrl = profile.avatar;
      }
    }
  }

  Future<void> _pickAndUploadAvatar(ImageSource source) async {
    bool current() => mounted && _lease.isCurrent && _lease.owner != null;
    if (!current()) return;
    try {
      final XFile? image = await (widget.pickAvatar?.call(source) ??
          _picker.pickImage(
            source: source,
            maxWidth: 1600,
            maxHeight: 1600,
            imageQuality: 92,
          ));

      if (image != null && current()) {
        final bytes = await image.readAsBytes();
        if (!mounted || !_lease.isCurrent || _lease.owner == null) return;

        await AvatarEditorDialog.show(
          context,
          imageBytes: bytes,
          lease: _lease,
          onConfirm: (croppedBytes) async {
            if (!current()) return false;
            setState(() {
              _isUpdatingAvatar = true;
            });

            final base64String =
                'data:image/png;base64,${base64Encode(croppedBytes)}';
            final res =
                await _userService.updateAvatar(base64Avatar: base64String);

            if (!current()) return false;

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
                    content: Text('🎉 Cập nhật ảnh đại diện thành công!',
                        style: TextStyle(color: AppColors.ink)),
                    backgroundColor: AppTheme.brandSuccess,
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
                      content: Text('❌ $msg',
                          style: TextStyle(color: AppColors.of(context).onError)),
                      backgroundColor: AppColors.of(context).error),
                );
              }
              return false;
            }
          },
        );
      }
    } catch (e) {
      if (!mounted || !_lease.isCurrent || _lease.owner == null) return;
      setState(() {
        _isUpdatingAvatar = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Lỗi tải/chụp ảnh: $e',
                style: TextStyle(color: AppColors.of(context).onError)),
            backgroundColor: AppColors.of(context).error),
      );
    }
  }

  void _showAvatarPickerModal() {
    if (!_lease.isCurrent || _lease.owner == null) return;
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

  // Reject calendar overflow instead of normalizing it into a different DOB.
  static String? _calendarDob(String input) {
    final iso = DateFormatter.toApiDate(input);
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(iso)) return null;
    final date = DateTime.tryParse('${iso}T00:00:00Z');
    if (date == null ||
        date.year == 0 ||
        !date.toIso8601String().startsWith(iso)) {
      return null;
    }
    return iso;
  }

  static String _displayDob(String? raw) {
    final value = raw?.trim() ?? '';
    // Keep the civil day of recognized timestamps, without timezone conversion.
    final timestamp = RegExp(
      r'^(\d{4}-\d{2}-\d{2})[T ](?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d'
      r'(?:\.\d+)?(?:Z|[+-](?:[01]\d|2[0-3]):?[0-5]\d)?$',
    ).firstMatch(value);
    final iso = _calendarDob(timestamp?.group(1) ?? value);
    return iso == null ? value : DateFormatter.toDisplayDate(iso);
  }

  Future<void> _handleSave() async {
    if (_isSaving || _isUpdatingAvatar || !_lease.isCurrent) return;
    final fullName = _nameController.text.trim();

    if (fullName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng nhập Họ và Tên của bạn.',
              style: TextStyle(color: AppColors.ink)),
          backgroundColor: AppTheme.brandAccent,
        ),
      );
      return;
    }

    final input = _dobController.text.trim();
    String? dob;
    // A null override preserves existing metadata, including absent legacy keys.
    if (input != _initialDob) {
      dob = input.isEmpty ? '' : _calendarDob(input);
      if (dob == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text(
                  'Ngày sinh không hợp lệ. Vui lòng nhập ngày/tháng/năm (dd/mm/yyyy).')),
        );
        return;
      }
      // Both civil dates use yyyy-MM-dd, so comparison needs no zone conversion.
      final today = DateTime.now().toIso8601String().substring(0, 10);
      if (dob.isNotEmpty && dob.compareTo(today) > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ngày sinh không thể sau hôm nay.')),
        );
        return;
      }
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

    FocusScope.of(context).unfocus();
    setState(() {
      _isSaving = true;
    });

    Map<String, dynamic> res;
    try {
      res = await _userService.updateUserInfo(
        firstname: firstname,
        lastname: lastname,
        dob: dob,
      );
    } catch (_) {
      res = {'success': false};
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
    if (!mounted || !_lease.isCurrent) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    if (res['success'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🎉 Cập nhật thông tin hồ sơ thành công!',
              style: TextStyle(color: AppColors.ink)),
          backgroundColor: AppTheme.brandSuccess,
        ),
      );
      context.pop();
    } else {
      final msg =
          res['message'] as String? ?? 'Cập nhật thất bại. Vui lòng thử lại.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('❌ $msg',
              style: TextStyle(color: AppColors.of(context).onError)),
          backgroundColor: AppColors.of(context).error,
        ),
      );
    }
  }

  @override
  void dispose() {
    UserScope.instance.removeListener(_onScopeChanged);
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
    if (!_lease.isCurrent || _lease.owner == null || _loadFailed) {
      return LearningPage(
          title: 'Chỉnh sửa hồ sơ',
          showBackButton: true,
          children: [
            if (!_lease.isCurrent || _lease.owner == null)
              const Text('Phiên đăng nhập đã thay đổi. Vui lòng mở lại hồ sơ.')
            else
              LearningStatePanel(
                  kind: LearningStateKind.error, onRetry: _loadUserInfo)
          ]);
    }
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
                                            color: Colors.white)),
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
                        readOnly: _isSaving,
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
                        readOnly: _isSaving,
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
