import 'dart:async';
import 'dart:io';

import 'ai_error.dart';

typedef AiTransport = Future<AiGatewayReply> Function(
    String operation, Map<String, dynamic> input);

class AiGatewayReply {
  const AiGatewayReply(this.status, this.body);
  final int status;
  final Map<String, dynamic> body;
}

/// Production is fail-closed until a server with authenticated authorization,
/// durable rate limiting and secret management has been approved and verified.
/// No transport, URL override or provider credential is configured by Flutter.
class AiGateway {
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
