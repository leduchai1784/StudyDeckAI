import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../app/config/supabase_config.dart';
import '../core/constants/supabase_tables.dart';
import '../core/network/supabase_service.dart';
import '../models/user.dart';

class AuthService {
  static bool isRegistering = false;
  final SupabaseClient _client = SupabaseService.instance.client;

  User? get currentSupabaseUser => _client.auth.currentUser;
  Session? get currentSession => _client.auth.currentSession;
  bool get isAuthenticated => _client.auth.currentUser != null;

  /// Check if there is an active Supabase Auth session.
  Future<bool> isUserLoggedIn() async {
    return _client.auth.currentSession != null && _client.auth.currentUser != null;
  }

  /// Manage maximum 3 saved Email/Password accounts in SharedPreferences for quick switching.
  Future<List<Map<String, dynamic>>> getSavedAccounts() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString('saved_accounts_list');
    if (jsonString != null && jsonString.isNotEmpty) {
      try {
        final List<dynamic> rawList = jsonDecode(jsonString);
        return rawList
            .map((e) => Map<String, dynamic>.from(e as Map))
            .where((acc) => getSavedAccountProviders(acc).contains('email'))
            .toList();
      } catch (_) {}
    }
    return [];
  }

  /// Extract provider list (e.g. ['google'], ['email'], or ['google', 'email']) from a saved account map.
  static List<String> getSavedAccountProviders(Map<String, dynamic>? account) {
    if (account == null) return const ['email'];
    final rawProviders = account['providers'];
    if (rawProviders is List && rawProviders.isNotEmpty) {
      return rawProviders.map((e) => e.toString().toLowerCase()).toSet().toList();
    }
    final single = (account['provider'] as String?)?.trim().toLowerCase();
    if (single != null && single.isNotEmpty) {
      return [single];
    }
    return const ['email'];
  }

  /// Extract auth providers from Supabase [User] metadata & identities.
  static List<String> extractUserProviders(User user, {String fallback = 'email'}) {
    final result = <String>{};
    final appProviders = user.appMetadata['providers'];
    if (appProviders is List) {
      for (final p in appProviders) {
        final s = p.toString().trim().toLowerCase();
        if (s.isNotEmpty) result.add(s);
      }
    }
    final appProvider = user.appMetadata['provider'];
    if (appProvider is String && appProvider.trim().isNotEmpty) {
      result.add(appProvider.trim().toLowerCase());
    }
    for (final identity in user.identities ?? const <UserIdentity>[]) {
      final p = identity.provider.trim().toLowerCase();
      if (p.isNotEmpty) result.add(p);
    }
    if (result.isEmpty) {
      result.add(fallback);
    }
    return result.toList();
  }

  Future<void> saveAccount({
    required String usernameOrEmail,
    required String name,
    String? avatar,
    String provider = 'email',
    List<String>? providers,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final currentList = await getSavedAccounts();
    final normalizedEmail = usernameOrEmail.toLowerCase().trim();

    // Preserve linked providers if the same email previously signed in via another method
    final existingIdx = currentList.indexWhere(
      (acc) => (acc['email'] as String? ?? '').toLowerCase() == normalizedEmail,
    );
    final mergedProviders = <String>{};
    if (existingIdx >= 0) {
      final existing = currentList.removeAt(existingIdx);
      if (existing['providers'] is List || existing['provider'] is String) {
        mergedProviders.addAll(getSavedAccountProviders(existing));
      }
    }
    if (providers != null && providers.isNotEmpty) {
      mergedProviders.addAll(providers.map((p) => p.toLowerCase()));
    } else {
      mergedProviders.add(provider.toLowerCase());
    }

    final primaryProvider = mergedProviders.contains(provider.toLowerCase())
        ? provider.toLowerCase()
        : mergedProviders.first;

    currentList.insert(0, {
      'email': usernameOrEmail.trim(),
      'name': name,
      'avatar': avatar ?? '',
      'provider': primaryProvider,
      'providers': mergedProviders.toList(),
      'lastLogin': DateTime.now().toIso8601String(),
    });

    final limitedList = currentList.take(3).toList();
    await prefs.setString('saved_accounts_list', jsonEncode(limitedList));
  }

  Future<void> removeSavedAccount(String usernameOrEmail) async {
    final prefs = await SharedPreferences.getInstance();
    final currentList = await getSavedAccounts();

    currentList.removeWhere(
      (acc) => (acc['email'] as String? ?? '').toLowerCase() == usernameOrEmail.toLowerCase().trim(),
    );

    await prefs.setString('saved_accounts_list', jsonEncode(currentList));
  }

  /// Primary login with Supabase Auth (Email + Password).
  Future<Map<String, dynamic>> loginWithEmail({
    required String email,
    required String password,
    bool rememberMe = true,
  }) async {
    final cleanEmail = email.trim();
    try {
      final response = await _client.auth.signInWithPassword(
        email: cleanEmail,
        password: password,
      );

      final user = response.user;
      if (user == null) {
        return {
          'success': false,
          'message': 'Đăng nhập thất bại. Vui lòng thử lại.',
        };
      }

      final meta = user.userMetadata ?? <String, dynamic>{};
      final prefs = await SharedPreferences.getInstance();

      // Load profile from public.users if available
      Map<String, dynamic>? dbProfile;
      try {
        dbProfile = await _client
            .from(SupabaseTables.users)
            .select()
            .eq('id', user.id)
            .maybeSingle();
      } catch (_) {}

      final userName = (meta['full_name'] as String?)?.trim().isNotEmpty == true
          ? (meta['full_name'] as String).trim()
          : (dbProfile?['full_name'] as String?)?.trim().isNotEmpty == true
              ? (dbProfile!['full_name'] as String).trim()
              : cleanEmail.split('@').first;

      final localAvatar = prefs.getString('avatar_${user.id}');
      final remoteAvatar = (dbProfile?['avatar_url'] as String?) ?? (meta['avatar_url'] as String?) ?? '';
      final userAvatar = (localAvatar != null && localAvatar.isNotEmpty) ? localAvatar : remoteAvatar;

      await prefs.setBool('is_logged_in', true);
      await prefs.setString('user_name', userName);
      await prefs.setString('user_email', user.email ?? cleanEmail);
      await prefs.setString('user_avatar', userAvatar);

      if (rememberMe) {
        final providers = extractUserProviders(user, fallback: 'email');
        if (!providers.contains('email')) providers.add('email');
        await saveAccount(
          usernameOrEmail: user.email ?? cleanEmail,
          name: userName,
          avatar: userAvatar,
          provider: 'email',
          providers: providers,
        );
      }

      // Sync last_login_at with public.users table (best-effort)
      try {
        await _client.from(SupabaseTables.users).upsert({
          'id': user.id,
          'email': user.email ?? cleanEmail,
          'full_name': userName,
          if (remoteAvatar.isNotEmpty) 'avatar_url': remoteAvatar,
          'last_login_at': DateTime.now().toIso8601String(),
        });
      } catch (_) {}

      return {
        'success': true,
        'message': 'Đăng nhập thành công!',
        'data': {
          'id': user.id,
          'email': user.email ?? cleanEmail,
          'name': userName,
          'avatar': userAvatar,
        },
      };
    } on AuthException catch (e) {
      return {
        'success': false,
        'message': mapAuthError(e.message),
        'emailNotConfirmed': e.message.toLowerCase().contains('email not confirmed'),
      };
    } on SocketException {
      return {
        'success': false,
        'message': 'Không có kết nối Internet. Vui lòng kiểm tra mạng và thử lại.',
      };
    } catch (e) {
      return {
        'success': false,
        'message': _friendlyFallbackError(e),
      };
    }
  }

  /// Primary registration with Supabase Auth (Email + Password + Full Name).
  /// Signs out any auto-created session so the user returns to LoginScreen to sign in.
  Future<Map<String, dynamic>> registerWithEmail({
    required String email,
    required String password,
    required String fullName,
  }) async {
    final cleanEmail = email.trim();
    final cleanName = fullName.trim();
    isRegistering = true;
    try {
      final response = await _client.auth.signUp(
        email: cleanEmail,
        password: password,
        data: {
          'full_name': cleanName,
        },
      );

      final user = response.user;
      if (user == null) {
        return {
          'success': false,
          'message': 'Không thể tạo tài khoản. Vui lòng thử lại.',
        };
      }

      // Supabase returns empty identities when email already exists with email confirmation enabled
      if (user.identities != null && user.identities!.isEmpty) {
        return {
          'success': false,
          'message': 'Email này đã được đăng ký. Vui lòng đăng nhập hoặc dùng Quên mật khẩu.',
        };
      }

      // Sync basic profile to public.users table (best-effort)
      try {
        await _client.from(SupabaseTables.users).upsert({
          'id': user.id,
          'email': cleanEmail,
          'full_name': cleanName,
          'created_at': DateTime.now().toIso8601String(),
          'last_login_at': DateTime.now().toIso8601String(),
        });
      } catch (_) {}

      final hasActiveSession = response.session != null;
      if (hasActiveSession) {
        try {
          await _client.auth.signOut();
        } catch (_) {}
      }

      return {
        'success': true,
        'requiresEmailConfirmation': !hasActiveSession,
        'message': hasActiveSession
            ? 'Đăng ký thành công! Vui lòng đăng nhập.'
            : 'Đăng ký thành công! Vui lòng kiểm tra email để xác nhận trước khi đăng nhập.',
      };
    } on AuthException catch (e) {
      return {
        'success': false,
        'message': mapAuthError(e.message),
      };
    } on SocketException {
      return {
        'success': false,
        'message': 'Không có kết nối Internet. Vui lòng kiểm tra mạng và thử lại.',
      };
    } catch (e) {
      return {
        'success': false,
        'message': _friendlyFallbackError(e),
      };
    } finally {
      isRegistering = false;
    }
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
        if (data is Map && data['url'] is String && (data['url'] as String).trim().isNotEmpty) {
          return (data['url'] as String).trim();
        }
        if (value['url'] is String && (value['url'] as String).trim().isNotEmpty) {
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
      firstNonEmpty([meta['firstname'], meta['first_name'], meta['given_name']]),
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

  /// Sign in with OAuth provider (Google) via Supabase Auth (always shows Google account picker).
  Future<Map<String, dynamic>> signInWithOAuth(OAuthProvider provider) async {
    try {
      final launched = await _client.auth.signInWithOAuth(
        provider,
        redirectTo: SupabaseConfig.authRedirectUrlMobile,
        queryParams: provider == OAuthProvider.google
            ? const {'prompt': 'select_account'}
            : null,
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
        'message': mapAuthError(e.message),
      };
    } on SocketException {
      return {
        'success': false,
        'message': 'Không có kết nối Internet. Vui lòng kiểm tra mạng và thử lại.',
      };
    } catch (e) {
      return {
        'success': false,
        'message': _friendlyFallbackError(e),
      };
    }
  }

  /// Sync local cache & public.users after an OAuth sign-in succeeds.
  Future<String> syncCurrentOAuthUser() async {
    final user = _client.auth.currentUser;
    if (user == null) return 'bạn';

    final extracted = extractUserProfile(user);
    final email = extracted['email'] ?? '';
    final fullName = extracted['full_name'] ?? 'Thành viên StudyDeck';
    final avatar = extracted['avatar_url'] ?? '';

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('is_logged_in', true);
    await prefs.setString('user_name', fullName);
    if (email.isNotEmpty) {
      await prefs.setString('user_email', email);
    }
    if (avatar.isNotEmpty) {
      await prefs.setString('user_avatar', avatar);
    }

    try {
      await _client.from(SupabaseTables.users).upsert({
        'id': user.id,
        'email': email,
        'full_name': fullName,
        if (avatar.isNotEmpty) 'avatar_url': avatar,
        'last_login_at': DateTime.now().toIso8601String(),
      });
    } catch (_) {}

    return fullName;
  }

  static bool isVerifyingOtp = false;

  Future<Map<String, dynamic>> verifyEmailOtp({required String email, required String code, required bool recovery}) async {
    isVerifyingOtp = recovery;
    isRegistering = true;
    var verified = false;
    try {
      final response = await _client.auth.verifyOTP(
        email: email.trim(), token: code.trim(),
        type: recovery ? OtpType.recovery : OtpType.signup,
      );
      if (response.session == null) {
        return {'success': false, 'message': 'Không thể xác thực mã. Vui lòng thử lại.'};
      }
      verified = true;
      if (!recovery) await signOut();
      return {'success': true};
    } on AuthException catch (e) {
      return {'success': false, 'message': mapAuthError(e.message)};
    } on SocketException {
      return {'success': false, 'message': 'Không có kết nối Internet. Vui lòng kiểm tra mạng và thử lại.'};
    } catch (e) {
      return {'success': false, 'message': _friendlyFallbackError(e)};
    } finally {
      isRegistering = false;
      if (!verified) isVerifyingOtp = false;
    }
  }

  Future<Map<String, dynamic>> resendSignupOtp(String email) async {
    try {
      await _client.auth.resend(email: email.trim(), type: OtpType.signup);
      return {'success': true, 'message': 'Đã gửi mã xác nhận.'};
    } on AuthException catch (e) {
      return {'success': false, 'message': mapAuthError(e.message)};
    } catch (e) {
      return {'success': false, 'message': _friendlyFallbackError(e)};
    }
  }

  /// Send the password recovery OTP via Supabase Auth.
  Future<Map<String, dynamic>> sendPasswordResetEmail({
    required String email,
  }) async {
    final cleanEmail = email.trim();
    try {
      await _client.auth.resetPasswordForEmail(cleanEmail);
      return {
        'success': true,
        'message': 'Nếu email đã được đăng ký, mã đặt lại mật khẩu sẽ được gửi tới $cleanEmail.',
      };
    } on AuthException catch (e) {
      return {
        'success': false,
        'message': mapAuthError(e.message),
      };
    } on SocketException {
      return {
        'success': false,
        'message': 'Không có kết nối Internet. Vui lòng kiểm tra mạng và thử lại.',
      };
    } catch (e) {
      return {
        'success': false,
        'message': _friendlyFallbackError(e),
      };
    }
  }

  /// Complete password reset while in a Supabase passwordRecovery session, then sign out for fresh login.
  Future<Map<String, dynamic>> completePasswordReset({
    required String newPassword,
  }) async {
    try {
      final user = _client.auth.currentUser;
      if (user == null) {
        return {
          'success': false,
          'message': 'Phiên đặt lại mật khẩu đã hết hạn. Vui lòng yêu cầu mã mới.',
        };
      }

      await _client.auth.updateUser(
        UserAttributes(password: newPassword),
      );

      final email = user.email ?? '';
      await signOut();

      return {
        'success': true,
        'email': email,
        'message': 'Đặt lại mật khẩu thành công! Vui lòng đăng nhập bằng mật khẩu mới.',
      };
    } on AuthException catch (e) {
      return {
        'success': false,
        'message': mapAuthError(e.message),
      };
    } on SocketException {
      return {
        'success': false,
        'message': 'Không có kết nối Internet. Vui lòng kiểm tra mạng và thử lại.',
      };
    } catch (e) {
      return {
        'success': false,
        'message': _friendlyFallbackError(e),
      };
    }
  }

  /// Sign Out (clear active session & local user info).
  Future<void> signOut() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('is_logged_in');
    await prefs.remove('user_name');
    await prefs.remove('user_email');
    await prefs.remove('user_avatar');
    try {
      await _client.auth.signOut();
    } catch (_) {}
  }

  /// Fetch current user profile model.
  Future<UserModel?> fetchUserProfile() async {
    final user = currentSupabaseUser;
    if (user == null) return null;

    try {
      final response = await _client
          .from(SupabaseTables.users)
          .select()
          .eq('id', user.id)
          .maybeSingle();

      if (response != null) {
        return UserModel.fromJson(response);
      }
    } catch (_) {}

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
    if (lower.contains('token has expired') || lower.contains('otp expired')) {
      return 'Mã xác nhận không hợp lệ hoặc đã hết hạn. Vui lòng thử lại hoặc gửi mã mới.';
    }
    if (lower.contains('invalid login credentials') || lower.contains('invalid credentials')) {
      return 'Email hoặc mật khẩu không chính xác.';
    }
    if (lower.contains('email not confirmed')) {
      return 'Email chưa được xác thực. Vui lòng kiểm tra hộp thư để xác nhận tài khoản.';
    }
    if (lower.contains('user already registered') || lower.contains('already been registered')) {
      return 'Email này đã được đăng ký. Vui lòng đăng nhập hoặc dùng Quên mật khẩu.';
    }
    if (lower.contains('password should be at least') || lower.contains('weak_password')) {
      return 'Mật khẩu quá ngắn. Vui lòng nhập tối thiểu 6 ký tự.';
    }
    if (lower.contains('unable to validate email') || lower.contains('invalid email') || lower.contains('email_address_invalid')) {
      return 'Địa chỉ email không hợp lệ.';
    }
    if (lower.contains('same password') || lower.contains('different from the old password')) {
      return 'Mật khẩu mới phải khác mật khẩu hiện tại.';
    }
    if (lower.contains('rate limit') || lower.contains('too many requests') || lower.contains('over_email_send_rate_limit')) {
      return 'Bạn thao tác quá nhanh. Vui lòng chờ một lát rồi thử lại.';
    }
    if (lower.contains('signup is disabled')) {
      return 'Hệ thống hiện đang tạm khóa đăng ký tài khoản mới.';
    }
    if (lower.contains('provider is not enabled') || lower.contains('unsupported provider')) {
      return 'Phương thức đăng nhập này chưa được bật trên Supabase Dashboard.';
    }
    return rawMessage;
  }

  String _friendlyFallbackError(Object error) {
    final msg = error.toString();
    if (msg.contains('SocketException') || msg.contains('Failed host lookup') || msg.contains('ClientException')) {
      return 'Không thể kết nối máy chủ. Vui lòng kiểm tra kết nối Internet.';
    }
    return 'Đã xảy ra lỗi không xác định: $msg';
  }
}
