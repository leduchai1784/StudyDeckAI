import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_error.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_gateway.dart';

void main() {
  final localhost = Uri.parse('http://localhost:3000/');
  final production = Uri.parse('https://studydeck-ai-omega.vercel.app/');
  test('default release and normal chat keep the original gateway', () {
    expect(tutorGatewayFunction('chat', production), 'ai-gateway');
    expect(
      tutorGatewayFunction('chat', localhost, ragEnabled: true, isolatedQa: true),
      'ai-gateway',
    );
    expect(
      tutorGatewayFunction('rag_chat', production, ragEnabled: true, isolatedQa: false),
      'ai-gateway',
    );
  });

  test('only exact configured loopback routes opted-in requests to QA', () {
    expect(
      tutorGatewayFunction('rag_chat', localhost, ragEnabled: true, isolatedQa: true),
      'ai-gateway-rag-qa',
    );
    for (final origin in [
      production,
      Uri.parse('http://127.0.0.1:3000/'),
      Uri.parse('http://localhost:7357/'),
    ]) {
      expect(
        () => tutorGatewayFunction('rag_chat', origin, ragEnabled: true, isolatedQa: true),
        throwsA(isA<AiException>()),
      );
    }
    expect(
      () => tutorGatewayFunction('rag_chat', localhost, ragEnabled: false, isolatedQa: true),
      throwsA(isA<AiException>()),
    );
  });

  test('actual compile-time transport selection matches build flags', () {
    const enabled = bool.fromEnvironment('ENABLE_TUTOR_RAG');
    const isolated = bool.fromEnvironment('STUDYDECK_RAG_QA_ISOLATED');
    expect(tutorGatewayFunction('chat', localhost), 'ai-gateway');
    if (isolated && !enabled) {
      expect(() => tutorGatewayFunction('rag_chat', localhost), throwsA(isA<AiException>()));
    } else {
      expect(
        tutorGatewayFunction('rag_chat', localhost),
        isolated ? 'ai-gateway-rag-qa' : 'ai-gateway',
      );
    }
  });
}
