import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart' show compute;
import '../../../core/network/supabase_service.dart';
import '../../../core/storage/user_scope.dart';
import 'private_document_lookup.dart';

typedef PrivateDocumentAiTransport = Future<Map<String, dynamic>> Function(
    PrivateDocumentInput file, String question, String requestId);

class PrivateDocumentAiException implements Exception {
  const PrivateDocumentAiException(this.message);
  final String message;
}

class PrivateDocumentAiReply {
  const PrivateDocumentAiReply(this.text, this.cleanupPending,
      {this.truncated = false});
  final String text;
  final bool cleanupPending;
  final bool truncated;
}

// Large document serialization runs outside Android's UI isolate.
Future<String> encodePrivateDocumentAiRequest(
    PrivateDocumentInput file, String question, String requestId,
    {bool acceptPartial = false}) {
  final input = <String, dynamic>{
    'operation': 'document_chat',
    if (acceptPartial) 'accept_partial': true,
    'request_id': requestId,
    'consent': 'private_file_to_deepseek_v1',
    'question': question,
    'filename': file.filename,
    'bytes': file.bytes,
  };
  return file.bytes.length >= 128 * 1024
      ? compute(_encodeDocumentJson, input)
      : Future.value(_encodeDocumentJson(input));
}

String _encodeDocumentJson(Map<String, dynamic> input) {
  final bytes = input.remove('bytes') as List<int>;
  return jsonEncode({...input, 'file_base64': base64Encode(bytes)});
}

class PrivateDocumentAiService {
  static const enabledInBuild =
      bool.fromEnvironment('ENABLE_PRIVATE_DOCUMENT_DEEPSEEK');
  PrivateDocumentAiService.supabase()
      : enabled = enabledInBuild,
        _transport = _send;
  PrivateDocumentAiService.forTesting(
      {required PrivateDocumentAiTransport transport})
      : enabled = true,
        _transport = transport;
  final bool enabled;
  final PrivateDocumentAiTransport _transport;

  Future<PrivateDocumentAiReply> ask(PrivateDocumentInput file, String question,
      {required bool consent}) async {
    final lease = UserScope.instance.capture();
    lease.validate();
    if (!enabled || lease.owner == null || !consent) {
      throw const PrivateDocumentAiException(
          'Chưa cho phép gửi tệp đến DeepSeek.');
    }
    validatePrivateDocumentFile(file);
    if (!RegExp(r'\.(txt|docx|pdf)$', caseSensitive: false)
        .hasMatch(file.filename)) {
      throw const PrivateDocumentException(PrivateDocumentError.unsupported);
    }
    if (file.bytes.isEmpty) {
      throw const PrivateDocumentException(PrivateDocumentError.empty);
    }
    if (question.trim().isEmpty || question.length > 2000) {
      throw const PrivateDocumentAiException('Câu hỏi tối đa 2.000 ký tự.');
    }
    try {
      final result = await _transport(file, question.trim(), _requestId())
          .timeout(const Duration(seconds: 145));
      lease.validate();
      final text = result['text'];
      final model = result['model'];
      if (text is! String ||
          text.trim().isEmpty ||
          text.length > 16000 ||
          model is! String ||
          !RegExp(r'^deepseek-[A-Za-z0-9_.-]{1,80}$').hasMatch(model) ||
          result['cleanupPending'] is! bool ||
          (result.containsKey('truncated') && result['truncated'] is! bool)) {
        throw const PrivateDocumentAiException(
            'Chưa nhận được câu trả lời hợp lệ từ DeepSeek.');
      }
      return PrivateDocumentAiReply(
          text.trim(), result['cleanupPending'] as bool,
          truncated: result['truncated'] == true);
    } on TimeoutException {
      lease.validate();
      throw const PrivateDocumentAiException(
          'DeepSeek xử lý quá lâu. Câu hỏi của bạn vẫn được giữ.');
    }
  }

  static String _requestId() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  static Future<Map<String, dynamic>> _send(
      PrivateDocumentInput file, String question, String requestId) async {
    final lease = UserScope.instance.capture();
    final client = SupabaseService.instance.client;
    final session = client.auth.currentSession;
    if (lease.owner == null ||
        session == null ||
        session.isExpired ||
        session.user.id != lease.owner) {
      throw const PrivateDocumentAiException(
          'Đăng nhập lại để hỏi theo tài liệu.');
    }
    try {
      final body = await encodePrivateDocumentAiRequest(
          file, question, requestId,
          acceptPartial: const bool.fromEnvironment(
              'ENABLE_PRIVATE_DOCUMENT_PARTIAL_REPLIES'));
      // Serialization may outlive an account change: validate before transmission.
      lease.validate();
      final response = await client.functions.invoke(
        'private-document-chat',
        headers: {
          'Authorization': 'Bearer ${session.accessToken}',
          'Content-Type': 'application/json'
        },
        body: body,
      );
      lease.validate();
      final data = response.data;
      if (response.status != 200 || data is! Map || data['output'] is! Map) {
        throw const PrivateDocumentAiException(
            'Đọc tài liệu bằng DeepSeek chưa khả dụng.');
      }
      return Map<String, dynamic>.from(data['output'] as Map);
    } on FunctionException catch (error) {
      lease.validate();
      throw PrivateDocumentAiException(switch (error.status) {
        401 ||
        403 =>
          'Chưa được phép dùng AI cho tài liệu. Kiểm tra đăng nhập và quyền AI.',
        409 => 'Lượt hỏi này đã được tiếp nhận. Không gửi trùng câu hỏi.',
        413 => 'Tệp vượt quá 5 MB.',
        422 =>
          'DeepSeek không đọc được tệp này. Kiểm tra định dạng hoặc mật khẩu của tệp.',
        429 => 'Đã đạt giới hạn lượt AI. Hãy thử lại sau.',
        504 => 'DeepSeek xử lý quá lâu. Câu hỏi của bạn vẫn được giữ.',
        _ => 'Đọc tài liệu bằng DeepSeek chưa khả dụng. Hãy thử lại sau.',
      });
    }
  }
}
