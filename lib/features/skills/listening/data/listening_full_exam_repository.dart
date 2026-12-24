import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/storage/user_scope.dart';
import '../../../../services/assessment_service.dart';
import '../../../../services/skill_evidence_service.dart';
import '../models/listening_full_exam.dart';

/// Separate RPCs from legacy ungraded practice. If the backend has not
/// installed or approved the exact release, this repository cannot start it.
class ListeningFullExamRepository {
  ListeningFullExamRepository(this._client, {UserScope? scope})
      : lease = (scope ?? UserScope.instance).capture();

  final SupabaseClient _client;
  final UserLease lease;

  Future<dynamic> _rpc(String name, Map<String, dynamic> args) async {
    lease.validate(writing: true);
    if (_client.auth.currentUser?.id != lease.owner ||
        _client.auth.currentSession?.isExpired != false) {
      throw const UserScopeException();
    }
    final result =
        await _client.rpc(name, params: args).timeout(const Duration(seconds: 15));
    lease.validate(writing: true);
    if (_client.auth.currentUser?.id != lease.owner ||
        _client.auth.currentSession?.isExpired != false) {
      throw const UserScopeException();
    }
    return result;
  }

  Future<bool> available() async {
    try {
      return await _rpc('is_listening_full_exam_available',
              {'p_test_id': ListeningFullExam.candidate}) ==
          true;
    } catch (_) {
      // No RPC, expired scope, incomplete or disabled release: no scored CTA.
      return false;
    }
  }

  Future<ListeningFullExam> load() async => ListeningFullExam.fromPayload(
      await _rpc('get_listening_full_exam',
          {'p_test_id': ListeningFullExam.candidate}));

  Future<String> begin(String key) async {
    final result = await _rpc('begin_listening_full_exam', {
      'p_test_id': ListeningFullExam.candidate,
      'p_submission_key': key,
    });
    return ListeningFullExam.string(result, max: 100);
  }

  Future<int> submit(String attempt, Map<String, String> answers) async {
    final result = AssessmentService.validateOutcome(
      await _rpc('submit_listening_full_exam', {
        'p_attempt_id': attempt,
        'p_answers': answers,
      }),
    );
    if (result['result_id'] != attempt ||
        result['total_questions'] != ListeningFullExam.length ||
        (result['score'] as int) > answers.length) {
      throw const FormatException('Unexpected Listening result');
    }
    return result['score'] as int;
  }

  Future<ListeningFullReview> review(ListeningFullExam exam,
      String attempt, Map<String, String> answers, int score) async =>
      ListeningFullReview.fromPayload(
        await _rpc('get_listening_full_exam_review', {'p_attempt_id': attempt}),
        exam, attempt, answers, score,
      );

  /// Bounded server-side evidence for Profile. No public legacy result rows,
  /// client scoring, historical guesses or official band scores.
  Future<PracticeEvidence> evidence() async {
    try {
      final row = ListeningFullExam.object(
          await _rpc('get_listening_full_evidence', {}),
          {'count','latest_score','latest_total'});
      final count = row['count'];
      final correct = row['latest_score'];
      final total = row['latest_total'];
      if (count is! int || count < 0 || count > SkillEvidenceService.historyLimit) {
        throw const FormatException('Invalid Listening evidence count');
      }
      if (count == 0 && correct == null && total == null) {
        return const PracticeEvidence();
      }
      if (count > 0 && correct is int &&
          total == ListeningFullExam.length && correct >= 0 && correct <= total) {
        return PracticeEvidence(correct: correct, total: total as int, count: count);
      }
      throw const FormatException('Invalid Listening evidence');
    } on UserScopeException {
      rethrow;
    } catch (_) {
      lease.validate();
      return const PracticeEvidence(unavailable: true);
    }
  }
}
