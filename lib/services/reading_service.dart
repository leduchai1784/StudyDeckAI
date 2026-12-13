import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/storage/user_scope.dart';

/// Trusted remote submission boundary. Legacy local practice is not synced here.
class ReadingService {
  final SupabaseClient _client;
  final UserLease _lease;

  ReadingService(SupabaseClient client, {UserScope? scope})
      : _client = client,
        _lease = (scope ?? UserScope.instance).capture();

  Future<String> beginAttempt(String testId, String submissionKey) async {
    _lease.validate(writing: true);
    final result = await _client.rpc('begin_reading_attempt', params: {
      'p_test_id': testId,
      'p_submission_key': submissionKey,
    });
    _lease.validate();
    return result as String;
  }

  Future<Map<String, dynamic>> submitAnswers(
      String attemptId, Map<String, String> answers) async {
    _lease.validate(writing: true);
    final result = await _client.rpc('submit_reading_answers', params: {
      'p_attempt_id': attemptId,
      'p_answers': answers,
    });
    _lease.validate();
    final data = Map<String, dynamic>.from(result as Map);
    const fields = {
      'result_id',
      'score',
      'total_questions',
      'band_score',
      'score_origin',
    };
    if (data.length != fields.length ||
        !fields.containsAll(data.keys) ||
        data['result_id'] is! String ||
        data['score'] is! int ||
        data['total_questions'] is! int ||
        data['band_score'] != null ||
        data['score_origin'] != 'server_exact_v1' ||
        (data['score'] as int) < 0 ||
        (data['score'] as int) > (data['total_questions'] as int)) {
      throw const FormatException('Invalid trusted reading result');
    }
    return data;
  }
}
