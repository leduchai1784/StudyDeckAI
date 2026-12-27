import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/storage/user_scope.dart';
import '../models/user_deck_progress.dart';

/// Evidence from scored practice, not a CEFR/IELTS proficiency estimate.
class PracticeEvidence {
  const PracticeEvidence({
    this.correct,
    this.total,
    this.count = 0,
    bool unavailable = false,
    this.schemaUnavailable = false,
  }) : unavailable = unavailable || schemaUnavailable;

  final int? correct, total;
  final int count;
  final bool unavailable;
  /// The shared score table or a required column is absent from the current
  /// server/schema cache. This is not an empty history and may change later.
  final bool schemaUnavailable;

  static PracticeEvidence vocabulary(List<QuizSession> sessions,
      {required bool unavailable}) {
    if (unavailable) return const PracticeEvidence(unavailable: true);
    final unique = <(String, String), QuizSession>{};
    for (final session in sessions) {
      if (session.id.isEmpty ||
          session.deckId.isEmpty ||
          session.totalQuestions <= 0 ||
          session.correctAnswers < 0 ||
          session.correctAnswers > session.totalQuestions) {
        return const PracticeEvidence(unavailable: true);
      }
      final key = (session.deckId.toUpperCase(), session.id);
      final previous = unique[key];
      if (previous != null &&
          (previous.totalQuestions != session.totalQuestions ||
              previous.correctAnswers != session.correctAnswers ||
              previous.completedAt != session.completedAt)) {
        return const PracticeEvidence(unavailable: true);
      }
      unique[key] = session;
    }
    final sorted = unique.values.toList()
      ..sort((a, b) {
        final date = b.completedAt.compareTo(a.completedAt);
        if (date != 0) return date;
        final deck = a.deckId.compareTo(b.deckId);
        return deck != 0 ? deck : a.id.compareTo(b.id);
      });
    if (sorted.isEmpty) return const PracticeEvidence();
    return PracticeEvidence(
        correct: sorted.first.correctAnswers,
        total: sorted.first.totalQuestions,
        count: sorted.length);
  }
}

class SkillEvidenceService {
  SkillEvidenceService(this._client, {UserScope? scope})
      : _lease = (scope ?? UserScope.instance).capture();

  final SupabaseClient _client;
  final UserLease _lease;
  static const historyLimit = 20;
  // PostgreSQL undefined table/column and their PostgREST schema-cache
  // equivalents only. A permission/JWT/network error is not a missing schema.
  static const _missingSchemaCodes = {'42P01', '42703', 'PGRST204', 'PGRST205'};

  Future<PracticeEvidence> reading() =>
      _load('reading_results', 'score', 'total_questions');
  Future<PracticeEvidence> listening() =>
      _load('listening_results', 'correct_count', 'total_count');

  void _validateCurrentOwner() {
    _lease.validate(writing: true);
    if (_client.auth.currentUser?.id != _lease.owner ||
        _client.auth.currentSession?.isExpired != false) {
      throw const UserScopeException();
    }
  }

  Future<PracticeEvidence> _load(
      String table, String correct, String total) async {
    _validateCurrentOwner();
    try {
      final rows = await _client
          .from(table)
          .select('id,user_id,score_origin,completed_at,$correct,$total')
          .eq('user_id', _lease.owner!)
          .eq('score_origin', 'server_exact_v1')
          .order('completed_at', ascending: false)
          .order('id', ascending: false)
          .limit(historyLimit)
          .timeout(const Duration(seconds: 8));
      _validateCurrentOwner();
      return parseRows(rows, _lease.owner!, correct, total);
    } on UserScopeException {
      rethrow;
    } on PostgrestException catch (error) {
      _validateCurrentOwner();
      return PracticeEvidence(
          unavailable: true,
          schemaUnavailable: _missingSchemaCodes.contains(error.code));
    } catch (_) {
      _validateCurrentOwner();
      return const PracticeEvidence(unavailable: true);
    }
  }

  /// Validate the transport again: legacy and foreign results never become
  /// evidence even if an upstream query unexpectedly returns them.
  static PracticeEvidence parseRows(
      List<Map<String, dynamic>> rows, String owner, String correct, String total) {
    final ids = <String>{};
    final valid = <Map<String, dynamic>>[];
    for (final row in rows) {
      if (row['user_id'] != owner || row['score_origin'] != 'server_exact_v1') {
        continue;
      }
      if (row['id'] is! String ||
          (row['id'] as String).isEmpty ||
          !ids.add(row['id'] as String) ||
          row['completed_at'] is! String ||
          DateTime.tryParse(row['completed_at'] as String) == null ||
          row[correct] is! int ||
          row[total] is! int ||
          (row[total] as int) <= 0 ||
          (row[correct] as int) < 0 ||
          (row[correct] as int) > (row[total] as int)) {
        return const PracticeEvidence(unavailable: true);
      }
      valid.add(row);
    }
    valid.sort((a, b) {
      final byDate = DateTime.parse(b['completed_at'] as String)
          .compareTo(DateTime.parse(a['completed_at'] as String));
      return byDate != 0
          ? byDate
          : (b['id'] as String).compareTo(a['id'] as String);
    });
    if (valid.isEmpty) return const PracticeEvidence();
    return PracticeEvidence(
        correct: valid.first[correct] as int,
        total: valid.first[total] as int,
        count: valid.length > historyLimit ? historyLimit : valid.length);
  }
}
