import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_error.dart';
import 'package:studydeck_ai/features/ai_tutor/services/ai_gateway.dart';

void main() {
  final canonical = Uri.parse('https://studydeck-ai-omega.vercel.app/');
  test('regular Gemini always uses the original gateway', () {
    expect(tutorGatewayFunction('chat', canonical), 'ai-gateway');
    expect(tutorGatewayFunction('chat', Uri.parse('http://localhost:3000')),
        'ai-gateway');
  });
  test('only opted-in canonical web uses the isolated pilot', () {
    for (final url in ['http://studydeck-ai-omega.vercel.app',
      'https://studydeck-ai-omega.vercel.app:8443',
      'https://other.vercel.app', 'http://localhost:3000']) {
      expect(() => tutorGatewayFunction('rag_chat', Uri.parse(url)),
          throwsA(isA<AiException>()));
    }
    if (const bool.fromEnvironment('ENABLE_TUTOR_RAG')) {
      expect(tutorGatewayFunction('rag_availability', canonical), 'ai-gateway-rag-pilot');
      expect(tutorGatewayFunction('rag_chat', canonical), 'ai-gateway-rag-pilot');
    } else {
      expect(() => tutorGatewayFunction('rag_chat', canonical), throwsA(isA<AiException>()));
    }
  });
}
