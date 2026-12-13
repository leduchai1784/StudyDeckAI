import 'dart:async';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

enum SetupErrorKind {
  configuration,
  network,
  timeout,
  session,
  permission,
  unavailable,
  unknown
}

class SetupError {
  const SetupError(this.kind);
  final SetupErrorKind kind;

  factory SetupError.classify(Object error) {
    if (error is TimeoutException) {
      return const SetupError(SetupErrorKind.timeout);
    }
    if (error is http.ClientException || error is SocketException) {
      return const SetupError(SetupErrorKind.network);
    }
    final code = error is PostgrestException
        ? error.code
        : error is AuthException
            ? error.statusCode
            : null;
    if (const {
      'PGRST205',
      'PGRST202',
      'PGRST204',
      '42P01',
      '42703',
      '42883',
      '404'
    }.contains(code)) {
      return const SetupError(SetupErrorKind.configuration);
    }
    if (const {'401', 'PGRST301', 'PGRST302', 'PGRST303', '28000'}
            .contains(code) ||
        error is AuthException &&
            const {
              'bad_jwt',
              'session_not_found',
              'refresh_token_not_found',
              'refresh_token_already_used'
            }.contains(error.code)) {
      return const SetupError(SetupErrorKind.session);
    }
    if (const {'403', '42501'}.contains(code)) {
      return const SetupError(SetupErrorKind.permission);
    }
    if (const {
      '502',
      '503',
      '504',
      'PGRST000',
      'PGRST001',
      'PGRST002',
      'PGRST003',
      '53300',
      '57P01'
    }.contains(code)) {
      return const SetupError(SetupErrorKind.unavailable);
    }
    return const SetupError(SetupErrorKind.unknown);
  }

  String get title => switch (kind) {
        SetupErrorKind.configuration => 'Hệ thống chưa sẵn sàng',
        SetupErrorKind.network || SetupErrorKind.timeout => 'Không thể kết nối',
        SetupErrorKind.session => 'Phiên đăng nhập đã hết hạn',
        SetupErrorKind.permission => 'Không thể truy cập hồ sơ',
        SetupErrorKind.unavailable => 'Dịch vụ tạm thời gián đoạn',
        SetupErrorKind.unknown => 'Không thể tải hồ sơ',
      };

  String get description => switch (kind) {
        SetupErrorKind.configuration =>
          'Hiện chưa thể tải hồ sơ học tập. Vui lòng thử lại sau.',
        SetupErrorKind.network =>
          'Vui lòng kiểm tra kết nối Internet và thử lại.',
        SetupErrorKind.timeout =>
          'Yêu cầu mất quá nhiều thời gian. Vui lòng thử lại. Bản nháp của bạn vẫn được giữ lại.',
        SetupErrorKind.session =>
          'Vui lòng đăng nhập lại để tiếp tục. Bản nháp của bạn vẫn được giữ lại.',
        SetupErrorKind.permission =>
          'Tài khoản hiện tại chưa được phép truy cập hồ sơ. Vui lòng liên hệ hỗ trợ.',
        SetupErrorKind.unavailable =>
          'Vui lòng thử lại sau. Bản nháp của bạn vẫn được giữ lại.',
        SetupErrorKind.unknown =>
          'Chưa thể hoàn tất yêu cầu. Vui lòng thử lại. Bản nháp của bạn vẫn được giữ lại.',
      };
}
