import 'setup_error.dart';
import '../core/storage/user_scope.dart';
import '../core/storage/user_scoped_storage.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/constants/supabase_tables.dart';
import '../core/network/supabase_service.dart';
import 'auth_service.dart';

class UserService {
  UserService({SupabaseClient? client})
      : _client = client ?? SupabaseService.instance.client {
    UserScope.instance.attach(_client);
    _storage = UserScopedStorage();
  }
  late final UserScopedStorage _storage;
  static const _presentationRevisionKey = 'profile_presentation_revision_v1';

  Future<Map<String, String?>> cachedPresentation() => _storage.run(() async {
        final prefs = await _storage.open();
        return {
          'user_name': prefs.getString('user_name'),
          'user_email': prefs.getString('user_email'),
          'user_avatar': prefs.getString('user_avatar'),
        };
      });

  /// Home needs presentation, not a remote profile refresh. Only use the
  /// current account's local cache and authenticated session metadata.
  Future<Map<String, String?>> localPresentation() => _storage.run(() async {
        final user = _client.auth.currentUser;
        if (user == null || user.id != _storage.lease.owner) return {};
        final prefs = await _storage.open();
        final extracted = AuthService.extractUserProfile(user);
        final name = extracted['full_name'];
        final localAvatar = prefs.getString('avatar_${user.id}');
        return {
          'user_name': name == null || name == 'Thành viên StudyDeck'
              ? prefs.getString('user_name') ?? name
              : name,
          'user_avatar': localAvatar?.isNotEmpty == true
              ? localAvatar
              : extracted['avatar_url']?.isNotEmpty == true
                  ? extracted['avatar_url']
                  : prefs.getString('user_avatar'),
        };
      });

  Future<ScopedPreferences> _preferences() async {
    final prefs = await _storage.open();
    if (!prefs.containsKey('migration:avatar:v1')) {
      final legacy = await SharedPreferences.getInstance();
      _storage.lease.validate(writing: true);
      // This legacy key was written from the SDK user ID, never last-login/email.
      final key = 'avatar_${_storage.lease.owner}';
      final avatar = legacy.getString(key);
      var status = 'no-source';
      if (avatar != null) {
        try {
          if (avatar.length > 4 * 1024 * 1024 || base64Decode(avatar).isEmpty) {
            throw const FormatException('Invalid legacy avatar');
          }
          await prefs.setString(key, avatar);
          status = 'copied';
        } on FormatException {
          status = 'quarantined-invalid';
        }
      }
      await prefs.setString('migration:avatar:v1', status);
    }
    return prefs;
  }

  Map<String, dynamic> _failure(Object exception) {
    final failure = SetupError.classify(exception);
    return {
      'success': false,
      'kind': failure.kind,
      'message': failure.description
    };
  }

  final SupabaseClient _client;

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
    _storage.lease.validate(writing: true);
    try {
      final user = _client.auth.currentUser;
      if (user == null) {
        return {'success': false, 'message': 'Chưa đăng nhập tài khoản.'};
      }

      // Capture a local edit revision before remote reads. Releasing the
      // owner queue must not allow an older response to overwrite a save.
      final revision = await _storage.run(() async =>
          (await _storage.open()).getInt(_presentationRevisionKey) ?? 0);

      // Refresh user metadata from Supabase when online (best-effort)
      User activeUser = user;
      try {
        final refreshed = await _client.auth.getUser().timeout(
              const Duration(seconds: 3),
            );
        if (refreshed.user != null) {
          activeUser = refreshed.user!;
        }
      } catch (_) {}

      if (activeUser.id != user.id ||
          !_storage.lease.isCurrent ||
          _client.auth.currentUser?.id != user.id) {
        return {'success': false, 'message': 'Phiên đăng nhập đã thay đổi.'};
      }

      Map<String, dynamic>? dbProfile;
      try {
        dbProfile = await _client
            .from(SupabaseTables.users)
            .select()
            .eq('id', activeUser.id)
            .maybeSingle()
            // A failed optional profile fetch should fall back immediately,
            // not keep retrying behind the UI's four-second deadline.
            .retry(enabled: false, requestTimeout: const Duration(seconds: 4))
            .timeout(const Duration(seconds: 4));
      } catch (exception) {
        return _failure(exception);
      }

      // Network requests must not hold the account-wide local storage lock.
      // Recheck ownership and prefer newer same-account auth metadata before
      // touching the presentation cache (e.g. a concurrent profile edit).
      return await _storage.run(() async {
        final current = _client.auth.currentUser;
        if (!_storage.lease.isCurrent || current?.id != user.id) {
          return {'success': false, 'message': 'Phiên đăng nhập đã thay đổi.'};
        }
        final local = await _storage.open();
        if ((local.getInt(_presentationRevisionKey) ?? 0) != revision) {
          return {
            'success': false,
            'message': 'Hồ sơ vừa thay đổi. Vui lòng tải lại.',
          };
        }
        if (!identical(current, user)) activeUser = current!;
        final meta = Map<String, dynamic>.from(activeUser.userMetadata ?? {});
        final prefs = await _preferences();
        if (!_storage.lease.isCurrent ||
            _client.auth.currentUser?.id != user.id) {
          return {'success': false, 'message': 'Phiên đăng nhập đã thay đổi.'};
        }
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
          'id': activeUser.id,
          'email': email,
          'name': fullName,
          'full_name': fullName,
          'firstname': (meta['firstname'] as String?) ??
              (meta['first_name'] as String?) ??
              (meta['given_name'] as String?),
          'lastname': (meta['lastname'] as String?) ??
              (meta['last_name'] as String?) ??
              (meta['family_name'] as String?),
          'phone': meta['phone'] as String?,
          'gender': meta['gender'],
          'dob': meta['dob'] as String?,
          'pob': meta['pob'] as String?,
          'province': meta['province'] as String?,
          'website': meta['website'] as String?,
          'intro': meta['intro'] as String?,
          'avatar': avatar,
        };

        await Future.wait([
          prefs.setString('profile_cache_user_id', activeUser.id),
          prefs.setString('user_name', fullName),
          prefs.setString('user_email', email),
          prefs.setString('user_avatar', avatar),
        ]);

        return {
          'success': true,
          'data': userData,
        };
      });
    } catch (exception) {
      return _failure(exception);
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
    return _storage.run(() async {
      _storage.lease.validate(writing: true);
      try {
        final user = _client.auth.currentUser;
        if (user == null) {
          return {
            'success': false,
            'message': 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.'
          };
        }

        final fullName = (firstname == lastname)
            ? firstname.trim()
            : '$firstname $lastname'.trim();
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

        if (!_storage.lease.isCurrent ||
            _client.auth.currentUser?.id != user.id) {
          return {'success': false, 'message': 'Phiên đăng nhập đã thay đổi.'};
        }
        // Server derives identity and presentation metadata from auth.users.
        // Never claim success if the second half of synchronization failed.
        await _client.rpc<void>('sync_learner_profile');

        final prefs = await _preferences();
        if (!_storage.lease.isCurrent ||
            _client.auth.currentUser?.id != user.id) {
          return {'success': false, 'message': 'Phiên đăng nhập đã thay đổi.'};
        }
        await prefs.setString('profile_cache_user_id', user.id);
        await prefs.setString('user_name', fullName);
        await prefs.setInt(_presentationRevisionKey,
            (prefs.getInt(_presentationRevisionKey) ?? 0) + 1);

        return {
          'success': true,
          'message': 'Cập nhật thông tin thành công!',
          'data': {
            ...mergedMeta,
            'name': fullName,
            'email': user.email,
          },
        };
      } catch (exception) {
        return {..._failure(exception), 'partialUpdatePossible': true};
      }
    });
  }

  /// 3. Cập nhật ảnh đại diện (lưu local theo userId để không làm phình JWT token của Supabase).
  Future<Map<String, dynamic>> updateAvatar({
    required String base64Avatar,
  }) async {
    return _storage.run(() async {
      _storage.lease.validate(writing: true);
      try {
        final user = _client.auth.currentUser;
        if (user == null) {
          return {'success': false, 'message': 'Chưa đăng nhập tài khoản.'};
        }

        final prefs = await _preferences();
        if (!_storage.lease.isCurrent ||
            _client.auth.currentUser?.id != user.id) {
          return {'success': false, 'message': 'Phiên đăng nhập đã thay đổi.'};
        }
        await prefs.setString('avatar_${user.id}', base64Avatar);
        await prefs.setString('profile_cache_user_id', user.id);
        await prefs.setString('user_avatar', base64Avatar);
        await prefs.setInt(_presentationRevisionKey,
            (prefs.getInt(_presentationRevisionKey) ?? 0) + 1);

        return {
          'success': true,
          'message': 'Cập nhật ảnh đại diện thành công!',
          'data': {'avatar': base64Avatar},
        };
      } catch (_) {
        return {
          'success': false,
          'message': 'Không thể cập nhật ảnh đại diện. Vui lòng thử lại.'
        };
      }
    });
  }
}
