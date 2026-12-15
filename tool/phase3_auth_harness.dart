// Native DEBUG-only owner-assisted OAuth/RLS harness. No credentials are logged.
// Real sessions remain in SDK storage/memory; no token files, fake consent or DB writes.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:studydeck_ai/app/config/supabase_config.dart';
import 'package:studydeck_ai/core/network/supabase_service.dart';
import 'package:studydeck_ai/services/auth_service.dart';

Future<void> main() async {
  if (kReleaseMode) throw UnsupportedError('Debug acceptance harness only');
  WidgetsFlutterBinding.ensureInitialized();
  if (!await SupabaseService.init()) {
    throw StateError('SDK initialization failed');
  }
  runApp(const MaterialApp(home: Phase3AuthHarness()));
}

class Phase3AuthHarness extends StatefulWidget {
  const Phase3AuthHarness({super.key});
  @override
  State<Phase3AuthHarness> createState() => _Phase3AuthHarnessState();
}

class _Phase3AuthHarnessState extends State<Phase3AuthHarness> {
  final _client = SupabaseService.instance.client;
  Session? _a, _b;
  bool _busy = false;
  final List<String> _results = [];
  String _status =
      'Đăng nhập Google A, lưu phiên A; sau đó chọn Google B và lưu phiên B.';

  Future<void> _action(Future<void> Function() work) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await work();
    } catch (_) {
      if (mounted) {
        setState(() => _status =
            'Chưa hoàn tất. Kiểm tra mạng, phiên hoặc cấu hình; không có thông tin riêng được ghi log.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _login() => _action(() async {
        final result = await AuthService(client: _client).signInWithGoogle();
        if (mounted) {
          setState(() => _status = result['success'] == true
              ? 'Hoàn tất chọn tài khoản Google rồi quay về màn hình này.'
              : 'Chưa mở được Google. Hãy thử lại.');
        }
      });

  Future<void> _capture(bool isA) => _action(() async {
        final session = _client.auth.currentSession;
        if (session == null || session.isExpired) {
          throw StateError('No valid SDK session');
        }
        final validated = await _client.auth.getUser();
        if (validated.user?.id != session.user.id) {
          throw StateError('Identity mismatch');
        }
        if (validated.user?.identities
                ?.any((identity) => identity.provider == 'google') !=
            true) {
          throw StateError('Google identity required');
        }
        if (!isA && _a?.user.id == session.user.id) {
          setState(() => _status =
              'Hai phiên đang cùng một tài khoản. Chọn một tài khoản Google khác cho B.');
          return;
        }
        setState(() {
          if (isA) {
            _a = session;
            _b = null;
          } else {
            _b = session;
          }
          _status = isA
              ? 'Đã giữ phiên A trong bộ nhớ. Chọn Google B bằng nút đăng nhập, không cần đăng xuất A.'
              : 'Đã giữ hai phiên khác nhau. Có thể chạy kiểm thử quyền chỉ đọc.';
        });
        debugPrint(
            'PHASE3_AUTH ${isA ? 'A' : 'B'} server_validated_google_session');
      });

  void _pass(String label) {
    _results.add('PASS $label');
    debugPrint('PHASE3_AUTH PASS $label');
  }

  Future<void> _verify() => _action(() async {
        final a = _a, b = _b;
        if (a == null ||
            b == null ||
            a.user.id == b.user.id ||
            a.isExpired ||
            b.isExpired) {
          throw StateError('Two distinct live sessions required');
        }
        _results.clear();
        final clients = <SupabaseClient>[];
        try {
          for (final session in [a, b]) {
            clients.add(SupabaseClient(
                SupabaseConfig.url, SupabaseConfig.anonKey,
                accessToken: () async => session.accessToken,
                authOptions: const AuthClientOptions(autoRefreshToken: false)));
          }
          // Both victim rows must exist; empty tables cannot establish isolation.
          for (var i = 0; i < 2; i++) {
            final own = [a, b][i].user.id, other = [a, b][1 - i].user.id;
            final c = clients[i];
            final rows = await c.from('users').select('id').eq('id', own);
            if (rows.length != 1 || rows.single['id'] != own) {
              throw StateError('Missing owner profile fixture');
            }
            _pass('${i == 0 ? 'A' : 'B'}_own_profile_exists');
            final onboarding = await c
                .from('learner_onboarding')
                .select('user_id')
                .eq('user_id', own);
            if (onboarding.length != 1) {
              throw StateError('Missing owner onboarding fixture');
            }
            _pass('${i == 0 ? 'A' : 'B'}_own_onboarding_exists');
            final foreign = await c.from('users').select('id').eq('id', other);
            if (foreign.isNotEmpty) {
              throw StateError('Cross-account profile leak');
            }
            _pass('${i == 0 ? 'A' : 'B'}_cannot_read_other_existing_profile');
            final foreignOnboarding = await c
                .from('learner_onboarding')
                .select('user_id')
                .eq('user_id', other);
            if (foreignOnboarding.isNotEmpty) {
              throw StateError('Cross-account onboarding leak');
            }
            _pass(
                '${i == 0 ? 'A' : 'B'}_cannot_read_other_existing_onboarding');
          }
          setState(() => _status =
              'Hai tài khoản thật: quyền đọc profile/onboarding đã kiểm tra. Chưa kiểm tra ghi, dữ liệu học hoặc session restart.');
        } finally {
          for (final c in clients) {
            await c.dispose();
          }
        }
      });

  Future<void> _restored() => _action(() async {
        final session = _client.auth.currentSession;
        if (session == null || session.isExpired) {
          throw StateError('No restored SDK session');
        }
        final response = await _client.auth.getUser();
        if (response.user?.id != session.user.id) {
          throw StateError('Invalid restored identity');
        }
        _pass('sdk_existing_session_server_validated');
        setState(() => _status =
            'Phiên SDK hiện có hợp lệ. Chỉ ghi nhận session restore nếu đã thực sự đóng và mở lại app.');
      });

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Phase 3 · Google & RLS')),
      body: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(_status),
            const SizedBox(height: 20),
            FilledButton(
                onPressed: _busy ? null : _login,
                child: const Text('Đăng nhập / chọn tài khoản Google')),
            OutlinedButton(
                onPressed: _busy ? null : () => _capture(true),
                child: const Text('Dùng phiên hiện tại làm A')),
            OutlinedButton(
                onPressed: _busy || _a == null ? null : () => _capture(false),
                child: const Text('Dùng phiên hiện tại làm B')),
            FilledButton(
                onPressed: _busy || _a == null || _b == null ? null : _verify,
                child: const Text('Kiểm tra hai tài khoản · chỉ đọc')),
            OutlinedButton(
                onPressed: _busy ? null : _restored,
                child: const Text('Kiểm tra phiên SDK sau mở lại')),
            if (_busy) const LinearProgressIndicator(),
            for (final result in _results)
              Padding(
                  padding: const EdgeInsets.only(top: 8), child: Text(result)),
            const SizedBox(height: 20),
            const Text(
                'Không tự đồng ý điều khoản, sửa hồ sơ, ghi điểm hoặc gọi AI. Không gửi mật khẩu/token vào chat.'),
          ])));
}
