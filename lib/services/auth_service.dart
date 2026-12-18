import 'setup_error.dart';
import '../core/storage/user_scope.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../app/config/supabase_config.dart';
import '../core/constants/supabase_tables.dart';
import '../core/network/supabase_service.dart';
import '../core/utils/logger.dart';
import '../models/user.dart';

class AuthService {
  AuthService({SupabaseClient? client})
      : _client = client ?? SupabaseService.instance.client;
  final SupabaseClient _client;

  User? get currentSupabaseUser => _client.auth.currentUser;
  Session? get currentSession => _client.auth.currentSession;
  bool get isAuthenticated =>
      currentSession?.isExpired == false && currentSupabaseUser != null;

  /// Check if there is an active Supabase Auth session.
  Future<bool> isUserLoggedIn() async {
    return isAuthenticated;
  }

  /// Extract normalized name, email, and avatar URL from Supabase User (supports Google, Facebook, Email).
  static Map<String, String> extractUserProfile(User user) {
    final meta = user.userMetadata ?? const <String, dynamic>{};
    final identityMaps = (user.identities ?? const <UserIdentity>[])
        .map((id) => id.identityData)
        .whereType<Map<String, dynamic>>()
        .toList();

    String? extractPicture(dynamic value) {
      if (value is String && value.trim().isNotEmpty) return value.trim();
      if (value is Map) {
        final data = value['data'];
        if (data is Map &&
            data['url'] is String &&
            (data['url'] as String).trim().isNotEmpty) {
          return (data['url'] as String).trim();
        }
        if (value['url'] is String &&
            (value['url'] as String).trim().isNotEmpty) {
          return (value['url'] as String).trim();
        }
      }
      return null;
    }

    String firstNonEmpty(List<dynamic> candidates) {
      for (final item in candidates) {
        if (item is String && item.trim().isNotEmpty) {
          return item.trim();
        }
      }
      return '';
    }

    final email = firstNonEmpty([
      user.email,
      meta['email'],
      ...identityMaps.map((m) => m['email']),
    ]);

    final combinedFirstLast = [
      firstNonEmpty(
          [meta['firstname'], meta['first_name'], meta['given_name']]),
      firstNonEmpty([meta['lastname'], meta['last_name'], meta['family_name']]),
    ].where((s) => s.isNotEmpty).join(' ');

    final fullName = firstNonEmpty([
      meta['full_name'],
      meta['name'],
      combinedFirstLast,
      ...identityMaps.map((m) => m['full_name']),
      ...identityMaps.map((m) => m['name']),
      if (email.isNotEmpty) email.split('@').first,
      'Thành viên StudyDeck',
    ]);

    final avatar = firstNonEmpty([
      extractPicture(meta['avatar_url']),
      extractPicture(meta['picture']),
      ...identityMaps.map((m) => extractPicture(m['avatar_url'])),
      ...identityMaps.map((m) => extractPicture(m['picture'])),
    ]);

    return {
      'email': email,
      'full_name': fullName,
      'avatar_url': avatar,
    };
  }

  /// Open the Google account picker through Supabase Auth.
  Future<Map<String, dynamic>> signInWithGoogle() async {
    try {
      final launched = await _client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: kIsWeb
            ? '${Uri.base.origin}/'
            : SupabaseConfig.authRedirectUrlMobile,
        queryParams: const {'prompt': 'select_account'},
      );
      if (!launched) {
        return {
          'success': false,
          'message': 'Không thể mở trang đăng nhập. Vui lòng thử lại.',
        };
      }
      return {'success': true};
    } on AuthException catch (e) {
      return {
        'success': false,
        'cancelled': e.code == 'access_denied',
        'kind': SetupError.classify(e).kind,
        'message': e.code == 'access_denied'
            ? 'Đăng nhập đã được hủy. Bạn có thể tiếp tục bất cứ lúc nào.'
            : SetupError.classify(e).description
      };
    } catch (exception) {
      final failure = SetupError.classify(exception);
      return {
        'success': false,
        'kind': failure.kind,
        'message': failure.description
      };
    }
  }

  /// Sign Out (clear active session & local user info).
  Future<void> signOut() async {
    UserScope.instance.blockForSignOut(_client);
    final sessionToken = currentSession?.accessToken;
    try {
      await _client.auth.signOut(scope: SignOutScope.local);
    } catch (error) {
      if (sessionToken != null && currentSession?.accessToken == sessionToken) {
        rethrow;
      }
      AppLogger.log(
          'Supabase sign-out error after local session ended: ${error.runtimeType}');
    } finally {
      await clearSignedOutProfile();
    }
  }

  Future<void> clearSignedOutProfile() async {
    if (currentSession != null) return;
    await clearProfilePresentation();
  }

  /// Presentation cache only; learning history/drafts are retained.
  Future<void> clearProfilePresentation() async {
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.remove('is_logged_in'),
      prefs.remove('user_name'),
      prefs.remove('user_email'),
      prefs.remove('user_avatar'),
      prefs.remove('profile_cache_user_id'),
    ]);
  }

  /// Fetch current user profile model.
  Future<UserModel?> fetchUserProfile() async {
    UserScope.instance.attach(_client);
    final lease = UserScope.instance.capture();
    if (lease.owner == null) return null;
    final user = currentSupabaseUser;
    if (user == null) return null;

    try {
      final response = await _client
          .from(SupabaseTables.users)
          .select()
          .eq('id', user.id)
          .maybeSingle();

      if (!lease.isCurrent) return null;
      if (response != null) {
        return UserModel.fromJson(response);
      }
    } catch (_) {}

    if (!lease.isCurrent) return null;
    final meta = user.userMetadata ?? <String, dynamic>{};
    return UserModel(
      id: user.id,
      email: user.email ?? '',
      fullName: meta['full_name'] as String?,
      avatarUrl: meta['avatar_url'] as String?,
      role: 'Learner',
    );
  }

  /// Map Supabase Auth error strings to clear Vietnamese messages.
  static String mapAuthError(String rawMessage) {
    final lower = rawMessage.toLowerCase();
    if (lower.contains('user already registered') ||
        lower.contains('already been registered')) {
      return 'Email này đã được đăng ký. Vui lòng chọn lại tài khoản Google.';
    }
    if (lower.contains('unable to validate email') ||
        lower.contains('invalid email') ||
        lower.contains('email_address_invalid')) {
      return 'Địa chỉ email không hợp lệ.';
    }
    if (lower.contains('rate limit') || lower.contains('too many requests')) {
      return 'Bạn thao tác quá nhanh. Vui lòng chờ một lát rồi thử lại.';
    }
    if (lower.contains('signup is disabled')) {
      return 'Hệ thống hiện đang tạm khóa đăng ký tài khoản mới.';
    }
    if (lower.contains('provider is not enabled') ||
        lower.contains('unsupported provider')) {
      return 'Phương thức đăng nhập này chưa được bật trên Supabase Dashboard.';
    }
    return 'Không thể cập nhật tài khoản. Kiểm tra kết nối và thử lại.';
  }
}
