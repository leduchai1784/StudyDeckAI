import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/network/supabase_service.dart';
import '../../../core/storage/user_scope.dart';
import 'ai_error.dart';

typedef AiTransport = Future<AiGatewayReply> Function(
    String operation, Map<String, dynamic> input);

class AiGatewayReply {
  const AiGatewayReply(this.status, this.body);
  final int status;
  final Map<String, dynamic> body;
}

/// Ordinary chat keeps its original function; the pilot never shares it.
bool tutorRagProductionHost(Uri uri) =>
    uri.scheme == 'https' &&
    uri.host == 'studydeck-ai-omega.vercel.app' &&
    uri.port == 443;

String tutorGatewayFunction(String operation, Uri origin) {
  if (operation == 'chat') return 'ai-gateway';
  if (!const bool.fromEnvironment('ENABLE_TUTOR_RAG') ||
      !tutorRagProductionHost(origin)) {
    throw const AiException(AiErrorCode.serviceUnavailable);
  }
  return 'ai-gateway-rag-pilot';
}

/// Chat uses the authenticated server; provider credentials stay in Edge Secrets.
/// Assessment and other unsupported operations remain unavailable.
class AiGateway {
  AiGateway.supabaseChat()
      : _transport = _chatTransport,
        _userId = (() => UserScope.instance.owner),
        timeout = const Duration(seconds: 30);

  static Future<AiGatewayReply> _chatTransport(
      String operation, Map<String, dynamic> input) async {
    if (operation != 'chat' && operation != 'rag_chat') {
      throw const AiException(AiErrorCode.serviceUnavailable);
    }
    final text = input['text'];
    if (text is! String || text.trim().isEmpty) {
      throw const AiException(AiErrorCode.insufficientContext);
    }
    if (aiTutorPromptTooLong(text)) {
      throw const AiChatPromptTooLongException();
    }
    final lease = UserScope.instance.capture();
    final client = SupabaseService.instance.client;
    final session = client.auth.currentSession;
    if (lease.owner == null || session == null || session.isExpired ||
        session.user.id != lease.owner) {
      throw const AiException(AiErrorCode.unauthorized);
    }
    final history = <Map<String, String>>[];
    var remaining = 6000;
    final previous = input['history'];
    if (operation == 'chat' && previous is List) {
      for (final message in previous.reversed.take(8)) {
        if (message is! Map ||
            message['text'] is! String ||
            !['user', 'assistant'].contains(message['role'])) {
          continue;
        }
        final original = message['text'] as String;
        final clipped = original.substring(0, min(original.length, 2000));
        if (clipped.trim().isEmpty || clipped.length > remaining) break;
        remaining -= clipped.length;
        history.insert(0, {'role': message['role'] as String, 'text': clipped});
      }
    }
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
    final requestId = '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
    try {
      lease.validate(writing: true);
      final reply = await client.functions.invoke(
          tutorGatewayFunction(operation, Uri.base), headers: {
        'Authorization': 'Bearer ${session.accessToken}'
      }, body: {
        'operation': operation,
        'request_id': requestId,
        'input': {
          'text': text.trim(),
          'mode': input['mode'],
          'history': history
        },
      });
      lease.validate(writing: true);
      return AiGatewayReply(
          reply.status,
          reply.data is Map<String, dynamic>
              ? reply.data
              : <String, dynamic>{});
    } on FunctionException catch (error) {
      if (!lease.isCurrent) throw const AiException(AiErrorCode.cancelled);
      return AiGatewayReply(error.status, const {});
    } on UserScopeException {
      throw const AiException(AiErrorCode.cancelled);
    }
  }

  static Future<bool> mayUseTutorRag() async {
    if (!const bool.fromEnvironment('ENABLE_TUTOR_RAG') ||
        !tutorRagProductionHost(Uri.base)) {
      return false;
    }
    try {
      final lease = UserScope.instance.capture();
      if (lease.owner == null) return false;
      final client = SupabaseService.instance.client;
      final session = client.auth.currentSession;
      if (session == null || session.isExpired || session.user.id != lease.owner) {
        return false;
      }
      final reply = await client.functions.invoke(
        tutorGatewayFunction('rag_availability', Uri.base),
        headers: {'Authorization': 'Bearer ${session.accessToken}'},
        body: {'operation': 'rag_availability'},
      ).timeout(const Duration(seconds: 8));
      final data = reply.data;
      return lease.isCurrent && reply.status == 200 && data is Map &&
          data['output'] is Map && data['output']['available'] == true;
    } catch (_) {
      return false;
    }
  }

  /// Distinct pilot for Task 2. It never routes essays to ordinary chat.
  /// Both the compile gate and live account capability are required by the UI.
  static const writingQaPromptId = 'task2_115';
  static const writingQaPromptSha256 =
      '9d12a476ebe6a272953fb514384b15fa0335caa9ff635041c5e825cfdec47b9d';

  static bool isPinnedWritingRubricPrompt(String id, String promptText) =>
      id == writingQaPromptId &&
      sha256.convert(utf8.encode(promptText)).toString() == writingQaPromptSha256;

  static bool get writingPilotEnabled =>
      const bool.fromEnvironment('ENABLE_WRITING_RUBRIC') &&
      tutorRagProductionHost(Uri.base);

  AiGateway.supabaseWritingRubric()
      : _transport = writingPilotEnabled ? _writingTransport : null,
        _userId = (() => UserScope.instance.owner),
        timeout = const Duration(seconds: 30);

  static Future<AiGatewayReply> _writingTransport(
      String operation, Map<String, dynamic> input) async {
    if (!writingPilotEnabled || operation != 'writing_rubric_v1' ||
        input['prompt_id'] is! String || input['prompt_text'] is! String ||
        !isPinnedWritingRubricPrompt(input['prompt_id'] as String,
            input['prompt_text'] as String)) {
      throw const AiException(AiErrorCode.serviceUnavailable);
    }
    final lease = UserScope.instance.capture();
    final client = SupabaseService.instance.client;
    final session = client.auth.currentSession;
    if (lease.owner == null || session == null || session.isExpired ||
        session.user.id != lease.owner) {
      throw const AiException(AiErrorCode.unauthorized);
    }
    try {
      final reply = await client.functions.invoke('ai-writing-rubric-pilot',
          headers: {'Authorization': 'Bearer ${session.accessToken}'},
          body: {
            'operation': operation,
            'input': input,
            'consent': 'writing_essay_to_provider_v1',
          });
      lease.validate();
      return AiGatewayReply(
          reply.status,
          reply.data is Map<String, dynamic>
              ? reply.data
              : <String, dynamic>{});
    } on FunctionException catch (error) {
      return AiGatewayReply(error.status, const {});
    } on UserScopeException {
      throw const AiException(AiErrorCode.cancelled);
    }
  }

  /// Metadata only. Neither prompt text nor essay is sent by this check.
  static Future<bool> mayUseWritingRubric({required String promptId,
      required String promptText}) async {
    if (!writingPilotEnabled || !isPinnedWritingRubricPrompt(promptId, promptText)) {
      return false;
    }
    try {
      final lease = UserScope.instance.capture();
      final client = SupabaseService.instance.client;
      final session = client.auth.currentSession;
      if (lease.owner == null || session == null || session.isExpired ||
          session.user.id != lease.owner) {
        return false;
      }
      final reply = await client.functions.invoke('ai-writing-rubric-pilot',
          headers: {'Authorization': 'Bearer ${session.accessToken}'},
          body: {
            'operation': 'writing_availability',
            'prompt_id': writingQaPromptId,
            'prompt_sha256': writingQaPromptSha256,
          }).timeout(
              const Duration(seconds: 8));
      final data = reply.data;
      return lease.isCurrent && reply.status == 200 && data is Map &&
          data['output'] is Map && data['output']['available'] == true;
    } catch (_) {
      return false;
    }
  }

  /// Metadata-only server probe. This does not enable learning/assessment AI.
  static Future<void> checkConnection() async {
    try {
      final lease = UserScope.instance.capture();
      if (lease.owner == null) {
        throw const AiException(AiErrorCode.unauthorized);
      }
      final client = SupabaseService.instance.client;
      final session = client.auth.currentSession;
      if (session == null || session.isExpired) {
        throw const AiException(AiErrorCode.unauthorized);
      }
      final reply = await client.functions.invoke('ai-gateway', headers: {
        'Authorization': 'Bearer ${session.accessToken}'
      }, body: {
        'operation': 'connectivity_check'
      }).timeout(const Duration(seconds: 20));
      lease.validate();
      final data = reply.data;
      if (reply.status != 200 ||
          data is! Map ||
          data['output'] is! Map ||
          data['output']['connected'] != true) {
        throw const AiException(AiErrorCode.invalidResponse);
      }
    } on AiException {
      rethrow;
    } on UserScopeException {
      throw const AiException(AiErrorCode.cancelled);
    } on FunctionException catch (error) {
      throw AiException(switch (error.status) {
        401 || 403 => AiErrorCode.unauthorized,
        429 => AiErrorCode.rateLimited,
        504 => AiErrorCode.timeout,
        _ => AiErrorCode.serviceUnavailable,
      });
    } on TimeoutException {
      throw const AiException(AiErrorCode.timeout);
    } catch (_) {
      throw const AiException(AiErrorCode.serviceUnavailable);
    }
  }

  const AiGateway.disabled()
      : _transport = null,
        _userId = null,
        timeout = const Duration(seconds: 30);

  AiGateway.forTesting({
    required AiTransport transport,
    required String? Function() userId,
    this.timeout = const Duration(seconds: 30),
  })  : _transport = transport,
        _userId = userId;

  final AiTransport? _transport;
  final String? Function()? _userId;
  final Duration timeout;
  bool get isAvailable => _transport != null;

  Future<Map<String, dynamic>> request(
      String operation, Map<String, dynamic> input) async {
    final transport = _transport;
    if (transport == null) {
      throw const AiException(AiErrorCode.serviceUnavailable);
    }
    final owner = _userId?.call();
    if (owner == null) throw const AiException(AiErrorCode.unauthorized);
    try {
      final reply = await transport(operation, input).timeout(timeout);
      if (_userId?.call() != owner) {
        throw const AiException(AiErrorCode.unauthorized);
      }
      if (reply.status != 200) {
        throw AiException(switch (reply.status) {
          401 || 403 => AiErrorCode.unauthorized,
          408 || 504 => AiErrorCode.timeout,
          429 => AiErrorCode.rateLimited,
          422 => AiErrorCode.insufficientContext,
          _ => AiErrorCode.serviceUnavailable,
        });
      }
      final output = reply.body['output'];
      if (output is! Map<String, dynamic>) {
        throw const AiException(AiErrorCode.invalidResponse);
      }
      return output;
    } on AiException {
      rethrow;
    } on TimeoutException {
      throw const AiException(AiErrorCode.timeout);
    } on SocketException {
      throw const AiException(AiErrorCode.network);
    } catch (_) {
      throw const AiException(AiErrorCode.serviceUnavailable);
    }
  }
}
