import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/constants/supabase_tables.dart';
import '../core/network/supabase_service.dart';
import 'auth_service.dart';

class UserService {
  final SupabaseClient _client = SupabaseService.instance.client;

  /// Extract user data map safely from service responses.
  Map<String, dynamic>? parseUserData(Map<String, dynamic> responseData) {
    final dynamic target = responseData['data'];
    if (target is Map<String, dynamic>) {
      if (target['user'] is Map<String, dynamic>) {
        return target['user'] as Map<String, dynamic>;
      }
      return target;
    }
    return null;
  }

  /// 1. Lấy thông tin người dùng hiện tại từ Supabase Auth metadata + public.users + local media cache.
  Future<Map<String, dynamic>> getUserInfo() async {
    try {
      final user = _client.auth.currentUser;
      if (user == null) {
        return {'success': false, 'message': 'Chưa đăng nhập tài khoản.'};
      }

      // Refresh user metadata from Supabase when online (best-effort)
      User activeUser = user;
      try {
        final refreshed = await _client.auth.getUser();
        if (refreshed.user != null) {
          activeUser = refreshed.user!;
        }
      } catch (_) {}

      final meta = Map<String, dynamic>.from(activeUser.userMetadata ?? {});

      Map<String, dynamic>? dbProfile;
      try {
        dbProfile = await _client
            .from(SupabaseTables.users)
            .select()
            .eq('id', activeUser.id)
            .maybeSingle();
      } catch (_) {}

      final prefs = await SharedPreferences.getInstance();
      final localAvatar = prefs.getString('avatar_${activeUser.id}');

      final extracted = AuthService.extractUserProfile(activeUser);
      final dbFullName = (dbProfile?['full_name'] as String?)?.trim() ?? '';
      final dbAvatar = (dbProfile?['avatar_url'] as String?)?.trim() ?? '';

      final fullName = (extracted['full_name']?.isNotEmpty == true &&
              extracted['full_name'] != 'Thành viên StudyDeck')
          ? extracted['full_name']!
          : dbFullName.isNotEmpty
              ? dbFullName
              : (extracted['full_name'] ?? 'Thành viên StudyDeck');

      final avatar = (localAvatar != null && localAvatar.isNotEmpty)
          ? localAvatar
          : (extracted['avatar_url']?.isNotEmpty == true)
              ? extracted['avatar_url']!
              : dbAvatar;

      final email = (extracted['email']?.isNotEmpty == true)
          ? extracted['email']!
          : (dbProfile?['email'] as String? ?? '');

      final userData = <String, dynamic>{
        'email': email,
        'name': fullName,
        'full_name': fullName,
        'firstname': (meta['firstname'] as String?) ?? (meta['first_name'] as String?) ?? (meta['given_name'] as String?),
        'lastname': (meta['lastname'] as String?) ?? (meta['last_name'] as String?) ?? (meta['family_name'] as String?),
        'phone': meta['phone'] as String?,
        'gender': meta['gender'],
        'dob': meta['dob'] as String?,
        'pob': meta['pob'] as String?,
        'province': meta['province'] as String?,
        'website': meta['website'] as String?,
        'intro': meta['intro'] as String?,
        'avatar': avatar,
      };

      await prefs.setString('user_name', fullName);
      await prefs.setString('user_email', userData['email'] as String);
      if (avatar.isNotEmpty) {
        await prefs.setString('user_avatar', avatar);
      }

      return {
        'success': true,
        'data': userData,
      };
    } catch (e) {
      return {'success': false, 'message': 'Không thể tải thông tin tài khoản: $e'};
    }
  }

  /// 2. Cập nhật thông tin hồ sơ người dùng (Supabase Auth user_metadata + public.users).
  Future<Map<String, dynamic>> updateUserInfo({
    required String firstname,
    required String lastname,
    String? intro,
    String? phone,
    int? gender,
    String? website,
    String? dob,
    String? pob,
    String? province,
  }) async {
    try {
      final user = _client.auth.currentUser;
      if (user == null) {
        return {'success': false, 'message': 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.'};
      }

      final fullName = (firstname == lastname) ? firstname.trim() : '$firstname $lastname'.trim();
      final mergedMeta = <String, dynamic>{
        ...?user.userMetadata,
        'firstname': firstname.trim(),
        'lastname': lastname.trim(),
        'full_name': fullName,
        if (intro != null) 'intro': intro,
        if (phone != null) 'phone': phone,
        if (gender != null) 'gender': gender,
        if (website != null) 'website': website,
        if (dob != null) 'dob': dob,
        if (pob != null) 'pob': pob,
        if (province != null) 'province': province,
      };

      await _client.auth.updateUser(UserAttributes(data: mergedMeta));

      // Best-effort sync to public.users
      try {
        await _client.from(SupabaseTables.users).upsert({
          'id': user.id,
          'email': user.email,
          'full_name': fullName,
          'updated_at': DateTime.now().toIso8601String(),
        });
      } catch (_) {}

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user_name', fullName);

      return {
        'success': true,
        'message': 'Cập nhật thông tin thành công!',
        'data': {
          ...mergedMeta,
          'name': fullName,
          'email': user.email,
        },
      };
    } on AuthException catch (e) {
      return {'success': false, 'message': AuthService.mapAuthError(e.message)};
    } on SocketException {
      return {'success': false, 'message': 'Không có kết nối Internet. Vui lòng thử lại.'};
    } catch (e) {
      return {'success': false, 'message': 'Lỗi cập nhật thông tin: $e'};
    }
  }

  /// 3. Đổi mật khẩu trên Supabase Auth (xác thực mật khẩu cũ trước khi cập nhật mật khẩu mới).
  Future<Map<String, dynamic>> updatePassword({
    required String oldPassword,
    required String password,
  }) async {
    try {
      final user = _client.auth.currentUser;
      final email = user?.email;
      if (user == null || email == null || email.isEmpty) {
        return {
          'success': false,
          'message': 'Phiên đăng nhập không hợp lệ. Vui lòng đăng nhập lại trước khi đổi mật khẩu.',
        };
      }

      // Step 1: Verify old password by re-authenticating with Supabase Auth
      try {
        await _client.auth.signInWithPassword(
          email: email,
          password: oldPassword,
        );
      } on AuthException {
        return {
          'success': false,
          'message': 'Mật khẩu hiện tại không chính xác.',
        };
      }

      // Step 2: Update to the new password
      await _client.auth.updateUser(
        UserAttributes(password: password),
      );

      return {
        'success': true,
        'message': 'Cập nhật mật khẩu thành công!',
      };
    } on AuthException catch (e) {
      return {'success': false, 'message': AuthService.mapAuthError(e.message)};
    } on SocketException {
      return {'success': false, 'message': 'Không có kết nối Internet. Vui lòng thử lại.'};
    } catch (e) {
      return {'success': false, 'message': 'Lỗi cập nhật mật khẩu: $e'};
    }
  }

  /// 4. Cập nhật ảnh đại diện (lưu local theo userId để không làm phình JWT token của Supabase).
  Future<Map<String, dynamic>> updateAvatar({
    required String base64Avatar,
  }) async {
    try {
      final user = _client.auth.currentUser;
      if (user == null) {
        return {'success': false, 'message': 'Chưa đăng nhập tài khoản.'};
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('avatar_${user.id}', base64Avatar);
      await prefs.setString('user_avatar', base64Avatar);

      return {
        'success': true,
        'message': 'Cập nhật ảnh đại diện thành công!',
        'data': {'avatar': base64Avatar},
      };
    } catch (e) {
      return {'success': false, 'message': 'Lỗi cập nhật ảnh đại diện: $e'};
    }
  }

}
