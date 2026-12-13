import 'ai_error.dart';

/// Strict response fields. Missing data is an error, never an estimated score.
class AiResponse {
  static String text(Map<String, dynamic> data, String key) {
    final value = data[key];
    if (value is! String) {
      throw const AiException(AiErrorCode.invalidResponse);
    }
    if (value.trim().isEmpty) throw const AiException(AiErrorCode.empty);
    return value.trim();
  }

  static double score(Map<String, dynamic> data, String key,
      {double max = 100, double min = 0}) {
    final value = data[key];
    if (value is! num || !value.isFinite || value < min || value > max) {
      throw const AiException(AiErrorCode.invalidResponse);
    }
    return value.toDouble();
  }

  static List<String> strings(Map<String, dynamic> data, String key) {
    final value = data[key];
    if (value is! List || value.any((item) => item is! String)) {
      throw const AiException(AiErrorCode.invalidResponse);
    }
    return value.cast<String>();
  }

  static List<Map<String, dynamic>> objects(
      Map<String, dynamic> data, String key) {
    final value = data[key];
    if (value is! List || value.any((item) => item is! Map<String, dynamic>)) {
      throw const AiException(AiErrorCode.invalidResponse);
    }
    return value.cast<Map<String, dynamic>>();
  }
}
