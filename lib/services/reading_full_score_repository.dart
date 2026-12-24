import 'dart:convert';

import '../core/storage/user_scope.dart';
import '../core/storage/user_scoped_storage.dart';
import 'assessment_service.dart';
import 'skill_evidence_service.dart';

/// Device-local evidence of an acknowledged, server-scored full Reading
/// attempt, not an IELTS band, an authoritative history or a local grader.
class ReadingFullPracticeScore {
  const ReadingFullPracticeScore._(
      this.attemptId, this.correct, this.receivedAt, this.answeredCount);

  static const testId = 'cam-15-4';
  // The only staged full-exam release is immutable under the server's
  // stage/ready contract. This is the client release identifier, NOT a SHA
  // returned by submit_reading_full_exam (its DTO does not expose one).
  static const releaseId =
      'd4a3019908d4d3d16e40ce86081b30c3ca6dfe9922eb5fa37bd8d6e953449dd0';
  static const total = 40;
  static final _attemptPattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');

  final String attemptId;
  final int correct;
  final DateTime receivedAt;
  // Count of the original frozen answers acknowledged by the server. Legacy
  // seven-field receipts lack it; never infer misses from score alone.
  final int? answeredCount;

  factory ReadingFullPracticeScore.fromOutcome({
    required String examId,
    required String attemptId,
    required int answeredCount,
    required Object? outcome,
    required DateTime receivedAt,
  }) {
    final data = AssessmentService.validateOutcome(outcome);
    if (examId != testId ||
        !_attemptPattern.hasMatch(attemptId) ||
        data['result_id'] != attemptId ||
        data['total_questions'] != total ||
        answeredCount < 0 ||
        answeredCount > total ||
        (data['score'] as int) > answeredCount) {
      throw const FormatException('Mismatched full Reading score receipt');
    }
    return ReadingFullPracticeScore._(
        attemptId, data['score'] as int, receivedAt.toUtc(), answeredCount);
  }

  Map<String, Object> toJson() => {
        'attemptId': attemptId,
        'testId': testId,
        'releaseId': releaseId,
        'score': correct,
        'total': total,
        'receivedAt': receivedAt.toIso8601String(),
        'origin': 'server_exact_v1',
        if (answeredCount != null) 'answeredCount': answeredCount!,
      };

  factory ReadingFullPracticeScore.fromJson(Object? raw) {
    if (raw is! Map ||
        (raw.length != 7 && raw.length != 8) ||
        raw['attemptId'] is! String ||
        !_attemptPattern.hasMatch(raw['attemptId'] as String) ||
        raw['testId'] != testId ||
        raw['releaseId'] != releaseId ||
        raw['origin'] != 'server_exact_v1' ||
        raw['total'] != total ||
        raw['score'] is! int ||
        (raw['score'] as int) < 0 ||
        (raw['score'] as int) > total ||
        (raw.length == 8 &&
            (raw['answeredCount'] is! int ||
                (raw['answeredCount'] as int) < (raw['score'] as int) ||
                (raw['answeredCount'] as int) > total)) ||
        raw['receivedAt'] is! String ||
        DateTime.tryParse(raw['receivedAt'] as String) == null) {
      throw const FormatException('Invalid full Reading score receipt');
    }
    return ReadingFullPracticeScore._(
        raw['attemptId'] as String,
        raw['score'] as int,
        DateTime.parse(raw['receivedAt'] as String).toUtc(),
        raw['answeredCount'] as int?);
  }
}

class ReadingFullScoreRepository {
  ReadingFullScoreRepository({UserScope? scope, UserScopedStorage? storage})
      : _storage = storage ?? UserScopedStorage(scope: scope);

  final UserScopedStorage _storage;
  static const key = 'reading-full-server-score-receipts:v1';
  static const historyLimit = 20;

  /// Replaying or reviewing a receipt cannot increase the number of results
  /// or replace its time. No answers, review data or drafts are stored here.
  Future<void> record(ReadingFullPracticeScore score) {
    _storage.lease.validate(writing: true);
    return _storage.run(() async {
      final prefs = await _storage.open();
      final rows = _decode(prefs.getString(key));
      final prior = rows.where((row) => row.attemptId == score.attemptId);
      if (prior.isNotEmpty) {
        final existing = prior.single;
        if (existing.correct != score.correct ||
            (existing.answeredCount != null &&
                score.answeredCount != null &&
                existing.answeredCount != score.answeredCount)) {
          throw const FormatException('Conflicting full Reading score receipt');
        }
        // Replaying an old seven-field receipt never backfills its count.
        return;
      }
      rows.add(score);
      _sort(rows);
      await prefs.setString(key, jsonEncode(
          rows.take(historyLimit).map((row) => row.toJson()).toList()));
    });
  }

  /// Only receipts the current account actually saw on this device. Consumers
  /// can use IDs to avoid any duplicate if they also read server history.
  Future<List<ReadingFullPracticeScore>> readReceipts() async {
    if (_storage.lease.owner == null) return const [];
    return _storage.run(() async {
      final prefs = await _storage.open();
      return List<ReadingFullPracticeScore>.unmodifiable(
          _decode(prefs.getString(key)));
    });
  }

  Future<PracticeEvidence> readEvidence() async {
    try {
      final rows = await readReceipts();
      if (rows.isEmpty) return const PracticeEvidence();
      return PracticeEvidence(
          correct: rows.first.correct,
          total: ReadingFullPracticeScore.total,
          count: rows.length);
    } catch (_) {
      _storage.lease.validate();
      return const PracticeEvidence(unavailable: true);
    }
  }

  static List<ReadingFullPracticeScore> _decode(String? raw) {
    if (raw == null) return [];
    final data = jsonDecode(raw);
    if (data is! List || data.length > historyLimit) {
      throw const FormatException('Invalid full Reading score history');
    }
    final ids = <String>{};
    final rows = <ReadingFullPracticeScore>[];
    for (final value in data) {
      final row = ReadingFullPracticeScore.fromJson(value);
      if (!ids.add(row.attemptId)) {
        throw const FormatException('Duplicate full Reading score receipt');
      }
      rows.add(row);
    }
    _sort(rows);
    return rows;
  }

  static void _sort(List<ReadingFullPracticeScore> rows) {
    rows.sort((a, b) {
      final date = b.receivedAt.compareTo(a.receivedAt);
      return date != 0 ? date : a.attemptId.compareTo(b.attemptId);
    });
  }
}
