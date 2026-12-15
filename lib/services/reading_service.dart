import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/storage/user_scope.dart';
import 'assessment_service.dart';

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
    return AssessmentService.validateOutcome(result);
  }

  Future<Map<String, dynamic>> getReview(String attemptId) async {
    _lease.validate(writing: true);
    final response = await _client.rpc('get_assessment_review', params: {
      'p_attempt_id': attemptId,
    });
    _lease.validate();
    if (response is! Map ||
        response['attempt_id'] != attemptId ||
        response['questions'] is! Map ||
        response['transcripts'] is! Map) {
      throw const FormatException('Invalid reading review');
    }
    return Map<String, dynamic>.from(response);
  }
}
