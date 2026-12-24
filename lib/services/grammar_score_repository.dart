import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../core/storage/user_scoped_storage.dart';
import '../features/grammar/models/grammar_lesson_model.dart';
import 'assessment_service.dart';
import 'skill_evidence_service.dart';

/// Fingerprint of the public question snapshot used in a practice section.
/// It identifies local question changes, not an independently verified
/// server content revision. No question or answer text is stored in scores.
String grammarSectionFingerprint(GrammarSubTopic subtopic) => sha256
    .convert(utf8.encode(jsonEncode([
      for (final question in subtopic.questions)
        [
          question.id,
          question.questionText,
          question.options,
          question.correctIndex,
        ],
    ])))
    .toString();

/// A receipt from a completed server-scored Grammar attempt. The device-local
/// history is not authoritative proficiency; it does not contain any answers.
class GrammarPracticeScore {
  const GrammarPracticeScore._(
      this.attemptId, this.correct, this.total, this.receivedAt,
      {this.lessonId, this.subtopicId, this.contentFingerprint});

  final String attemptId;
  final int correct, total;
  final DateTime receivedAt;
  // Historical receipts lack these fields. Never infer them from a draft.
  final String? lessonId, subtopicId, contentFingerprint;
  bool get hasExactSection => lessonId != null;

  static bool _validId(Object? value) =>
      value is String && value.trim().isNotEmpty && value.length <= 128;
  static bool _validFingerprint(Object? value) =>
      value is String && RegExp(r'^[0-9a-f]{64}$').hasMatch(value);
  static bool _validIdentity(Object? lesson, Object? subtopic, Object? hash) =>
      (lesson == null && subtopic == null && hash == null) ||
      (_validId(lesson) && _validId(subtopic) && _validFingerprint(hash));

  factory GrammarPracticeScore.fromOutcome({
    required String attemptId,
    required int expectedTotal,
    required Object? outcome,
    required DateTime receivedAt,
    String? lessonId,
    String? subtopicId,
    String? contentFingerprint,
  }) {
    final data = AssessmentService.validateOutcome(outcome);
    // The Grammar RPC returns the attempt id as its result id because the
    // trusted outcome resides in the private attempt ledger, not quiz_results.
    if (attemptId.isEmpty ||
        data['result_id'] != attemptId ||
        expectedTotal < 1 ||
        data['total_questions'] != expectedTotal ||
        !_validIdentity(lessonId, subtopicId, contentFingerprint)) {
      throw const FormatException('Mismatched Grammar score receipt');
    }
    return GrammarPracticeScore._(
        attemptId, data['score'] as int, expectedTotal, receivedAt.toUtc(),
        lessonId: lessonId,
        subtopicId: subtopicId,
        contentFingerprint: contentFingerprint);
  }

  Map<String, Object> toJson() => {
        'attemptId': attemptId,
        'score': correct,
        'total': total,
        'receivedAt': receivedAt.toIso8601String(),
        'origin': 'server_exact_v1',
        if (hasExactSection) 'lessonId': lessonId!,
        if (hasExactSection) 'subtopicId': subtopicId!,
        if (hasExactSection) 'contentFingerprint': contentFingerprint!,
      };

  factory GrammarPracticeScore.fromJson(Object? raw) {
    if (raw is! Map ||
        (raw.length != 5 && raw.length != 8) ||
        raw['attemptId'] is! String ||
        (raw['attemptId'] as String).isEmpty ||
        raw['score'] is! int ||
        raw['total'] is! int ||
        (raw['total'] as int) < 1 ||
        (raw['score'] as int) < 0 ||
        (raw['score'] as int) > (raw['total'] as int) ||
        raw['receivedAt'] is! String ||
        DateTime.tryParse(raw['receivedAt'] as String) == null ||
        raw['origin'] != 'server_exact_v1' ||
        (raw.length == 8 &&
            (!_validId(raw['lessonId']) ||
                !_validId(raw['subtopicId']) ||
                !_validFingerprint(raw['contentFingerprint'])))) {
      throw const FormatException('Invalid stored Grammar score receipt');
    }
    return GrammarPracticeScore._(
        raw['attemptId'] as String,
        raw['score'] as int,
        raw['total'] as int,
        DateTime.parse(raw['receivedAt'] as String).toUtc(),
        lessonId: raw['lessonId'] as String?,
        subtopicId: raw['subtopicId'] as String?,
        contentFingerprint: raw['contentFingerprint'] as String?);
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
        if (prior.correct != score.correct ||
            prior.total != score.total ||
            prior.lessonId != score.lessonId ||
            prior.subtopicId != score.subtopicId ||
            prior.contentFingerprint != score.contentFingerprint) {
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

  /// Look up an acknowledged attempt without re-submitting or grading. The
  /// caller must verify exact lesson/section identity before resuming review.
  Future<GrammarPracticeScore?> readReceiptForAttempt(String attemptId) async {
    final scores = await _readHistory();
    return scores.where((score) => score.attemptId == attemptId).firstOrNull;
  }

  /// Only retained server-exact section receipts, scoped to this account.
  /// Aggregate legacy receipts have no section identity and stay excluded.
  Future<List<GrammarPracticeScore>> readExactHistory() async =>
      List<GrammarPracticeScore>.unmodifiable(
          (await _readHistory()).where((score) => score.hasExactSection));

  Future<PracticeEvidence> readEvidence() => _readWhere((_) => true);

  /// Latest retained server receipt for this exact lesson/section. An optional
  /// snapshot hash restricts to the same local question version. Old receipts
  /// without bound identity stay aggregate-only and never become progress.
  Future<PracticeEvidence> readEvidenceForLesson(String lessonId,
      {String? subtopicId, String? contentFingerprint}) {
    if (!GrammarPracticeScore._validId(lessonId) ||
        (subtopicId != null && !GrammarPracticeScore._validId(subtopicId)) ||
        (contentFingerprint != null &&
            (subtopicId == null ||
                !GrammarPracticeScore._validFingerprint(contentFingerprint)))) {
      throw ArgumentError('Invalid grammar section identity');
    }
    return _readWhere((score) =>
        score.lessonId == lessonId &&
        (subtopicId == null || score.subtopicId == subtopicId) &&
        (contentFingerprint == null ||
            score.contentFingerprint == contentFingerprint));
  }

  /// One bounded recent-history read for catalog labels. These are NOT
  /// lifetime completed sections and are not current-revision certification.
  /// A corrupt/expired storage read is an error rather than invented absence.
  Future<Map<String, Set<String>>> readRecentScoredSubtopicsByLesson() async {
    final result = <String, Set<String>>{};
    for (final score in await _readHistory()) {
      if (!score.hasExactSection) continue;
      result.putIfAbsent(score.lessonId!, () => <String>{})
          .add(score.subtopicId!);
    }
    return Map<String, Set<String>>.unmodifiable(result.map((lesson, sections) =>
        MapEntry(lesson, Set<String>.unmodifiable(sections))));
  }

  Future<List<GrammarPracticeScore>> _readHistory() async {
    _storage.lease.validate();
    if (_storage.lease.owner == null) return const [];
    return _storage.run(() async {
      final prefs = await _storage.open();
      return _decode(prefs.getString(key));
    });
  }

  Future<PracticeEvidence> _readWhere(
      bool Function(GrammarPracticeScore) matches) async {
    try {
      final scores = (await _readHistory()).where(matches).toList();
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
