import 'dart:convert';

import '../core/storage/user_scoped_storage.dart';
import 'assessment_service.dart';
import 'skill_evidence_service.dart';

/// A receipt from a completed server-scored Grammar attempt. The device-local
/// history is not authoritative proficiency; it does not contain any answers.
class GrammarPracticeScore {
  const GrammarPracticeScore._(
      this.attemptId, this.correct, this.total, this.receivedAt);

  final String attemptId;
  final int correct, total;
  final DateTime receivedAt;

  factory GrammarPracticeScore.fromOutcome({
    required String attemptId,
    required int expectedTotal,
    required Object? outcome,
    required DateTime receivedAt,
  }) {
    final data = AssessmentService.validateOutcome(outcome);
    // The Grammar RPC returns the attempt id as its result id because the
    // trusted outcome resides in the private attempt ledger, not quiz_results.
    if (attemptId.isEmpty ||
        data['result_id'] != attemptId ||
        expectedTotal < 1 ||
        data['total_questions'] != expectedTotal) {
      throw const FormatException('Mismatched Grammar score receipt');
    }
    return GrammarPracticeScore._(
        attemptId, data['score'] as int, expectedTotal, receivedAt.toUtc());
  }

  Map<String, Object> toJson() => {
        'attemptId': attemptId,
        'score': correct,
        'total': total,
        'receivedAt': receivedAt.toIso8601String(),
        'origin': 'server_exact_v1',
      };

  factory GrammarPracticeScore.fromJson(Object? raw) {
    if (raw is! Map ||
        raw.length != 5 ||
        raw['attemptId'] is! String ||
        (raw['attemptId'] as String).isEmpty ||
        raw['score'] is! int ||
        raw['total'] is! int ||
        (raw['total'] as int) < 1 ||
        (raw['score'] as int) < 0 ||
        (raw['score'] as int) > (raw['total'] as int) ||
        raw['receivedAt'] is! String ||
        DateTime.tryParse(raw['receivedAt'] as String) == null ||
        raw['origin'] != 'server_exact_v1') {
      throw const FormatException('Invalid stored Grammar score receipt');
    }
    return GrammarPracticeScore._(
        raw['attemptId'] as String,
        raw['score'] as int,
        raw['total'] as int,
        DateTime.parse(raw['receivedAt'] as String).toUtc());
  }
}

class GrammarScoreRepository {
  GrammarScoreRepository({UserScopedStorage? storage})
      : _storage = storage ?? UserScopedStorage();

  final UserScopedStorage _storage;
  static const key = 'grammar-server-score-receipts:v1';
  static const historyLimit = 20;

  /// Store at most one receipt per attempt. Retry does not replace the initial
  /// timestamp or increment the attempt count. No old drafts are read here.
  Future<void> record(GrammarPracticeScore score) {
    _storage.lease.validate(writing: true);
    return _storage.run(() async {
      final prefs = await _storage.open();
      final scores = _decode(prefs.getString(key));
      final matches = scores.where((entry) => entry.attemptId == score.attemptId);
      if (matches.isNotEmpty) {
        final prior = matches.single;
        if (prior.correct != score.correct || prior.total != score.total) {
          throw const FormatException('Conflicting Grammar score receipt');
        }
        return;
      }
      scores.add(score);
      _sort(scores);
      await prefs.setString(key,
          jsonEncode(scores.take(historyLimit).map((row) => row.toJson()).toList()));
    });
  }

  Future<PracticeEvidence> readEvidence() async {
    if (_storage.lease.owner == null) return const PracticeEvidence();
    try {
      final scores = await _storage.run(() async {
        final prefs = await _storage.open();
        return _decode(prefs.getString(key));
      });
      if (scores.isEmpty) return const PracticeEvidence();
      return PracticeEvidence(
          correct: scores.first.correct,
          total: scores.first.total,
          count: scores.length);
    } catch (_) {
      _storage.lease.validate();
      return const PracticeEvidence(unavailable: true);
    }
  }

  static List<GrammarPracticeScore> _decode(String? raw) {
    if (raw == null) return [];
    final decoded = jsonDecode(raw);
    if (decoded is! List || decoded.length > historyLimit) {
      throw const FormatException('Invalid Grammar score history');
    }
    final ids = <String>{};
    final scores = <GrammarPracticeScore>[];
    for (final row in decoded) {
      final score = GrammarPracticeScore.fromJson(row);
      if (!ids.add(score.attemptId)) {
        throw const FormatException('Duplicate Grammar score receipt');
      }
      scores.add(score);
    }
    _sort(scores);
    return scores;
  }

  static void _sort(List<GrammarPracticeScore> scores) {
    scores.sort((a, b) {
      final date = b.receivedAt.compareTo(a.receivedAt);
      return date != 0 ? date : b.attemptId.compareTo(a.attemptId);
    });
  }
}
