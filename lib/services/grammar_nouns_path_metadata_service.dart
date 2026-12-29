import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/storage/user_scope.dart';
import '../features/grammar/models/grammar_lesson_model.dart';
import 'grammar_nouns_assessment_service.dart';
import 'grammar_score_repository.dart';

/// Exact current release and immutable server completion metadata. This is
/// reference-practice evidence, not a band, certified proficiency or history
/// query. The response never contains owner/session IDs or question answers.
class GrammarNounsPathMetadata {
  const GrammarNounsPathMetadata._(
      this.sectionId, this.releaseSha, this.questionCount, this.checkedAt,
      this.attemptId, this.submittedAt, this.score);
  final String sectionId, releaseSha;
  final int questionCount;
  final DateTime checkedAt;
  final String? attemptId;
  final DateTime? submittedAt;
  final int? score;

  static final _hash = RegExp(r'^[0-9a-f]{64}$');
  static final _uuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');
  static DateTime _serverTime(Object? raw) {
    final match = raw is String ? RegExp(
      r'^([0-9]{4})-([0-9]{2})-([0-9]{2})T([0-9]{2}):([0-9]{2}):([0-9]{2})(\.[0-9]{1,6})?(Z|[+-][0-9]{2}:[0-9]{2})$'
    ).firstMatch(raw) : null;
    if (raw is! String || match == null) {
      throw const FormatException('Invalid server path time');
    }
    final parts = [for (var i = 1; i <= 6; i++) int.parse(match.group(i)!)];
    final wall = DateTime.utc(parts[0], parts[1], parts[2],
        parts[3], parts[4], parts[5]);
    if (wall.year != parts[0] || wall.month != parts[1] ||
        wall.day != parts[2] || wall.hour != parts[3] ||
        wall.minute != parts[4] || wall.second != parts[5]) {
      throw const FormatException('Invalid server path time');
    }
    final zone = match.group(8)!;
    if (zone != 'Z') {
      final hours = int.parse(zone.substring(1, 3));
      final minutes = int.parse(zone.substring(4, 6));
      if (hours > 14 || minutes > 59 || (hours == 14 && minutes != 0)) {
        throw const FormatException('Invalid server path time zone');
      }
    }
    final result = DateTime.tryParse(raw);
    if (result == null || !result.isUtc) {
      throw const FormatException('Invalid server path time');
    }
    return result;
  }

  factory GrammarNounsPathMetadata.parse(Object? raw, {
    required String sectionId,
    String? expectedAttemptId,
  }) {
    final count = GrammarNounsAssessmentService.sectionCounts[sectionId];
    if (count == null || raw is! Map ||
        raw.length != (expectedAttemptId == null ? 4 : 7) ||
        raw['section_id'] != sectionId ||
        raw['release_sha'] is! String ||
        !_hash.hasMatch(raw['release_sha'] as String) ||
        raw['question_count'] is! int || raw['question_count'] != count) {
      throw const FormatException('Invalid exact path metadata');
    }
    final checked = _serverTime(raw['checked_at']);
    if (expectedAttemptId == null) {
      if (!raw.keys.every(const {
        'section_id','release_sha','question_count','checked_at'
      }.contains)) {
        throw const FormatException('Invalid exact path anchor');
      }
      return GrammarNounsPathMetadata._(sectionId,
          raw['release_sha'] as String, count, checked, null, null, null);
    }
    if (!_uuid.hasMatch(expectedAttemptId) ||
        raw['attempt_id'] != expectedAttemptId ||
        raw['score'] is! int || (raw['score'] as int) < 0 ||
        (raw['score'] as int) > count) {
      throw const FormatException('Invalid exact completion metadata');
    }
    final submitted = _serverTime(raw['submitted_at']);
    if (submitted.isAfter(checked)) {
      throw const FormatException('Invalid completion time');
    }
    return GrammarNounsPathMetadata._(sectionId, raw['release_sha'] as String,
        count, checked, expectedAttemptId, submitted, raw['score'] as int);
  }

  /// Same anchored release, same actual local acknowledged outcome, and a
  /// newer immutable server completion. Local receivedAt is NOT authoritative.
  bool confirmsNewCompletion({
    required GrammarSubTopic section,
    required GrammarPracticeScore receipt,
    required String anchoredRelease,
    required DateTime anchorServerTime,
  }) => section.id == sectionId &&
      receipt.lessonId == GrammarNounsAssessmentService.lessonId &&
      receipt.subtopicId == sectionId &&
      receipt.contentFingerprint == grammarSectionFingerprint(section) &&
      GrammarNounsAssessmentService.sectionCounts[sectionId] ==
          section.questions.length &&
      receipt.total == questionCount && receipt.correct == score &&
      receipt.attemptId == attemptId && releaseSha == anchoredRelease &&
      submittedAt != null && submittedAt!.isAfter(anchorServerTime);
}

class GrammarNounsPathMetadataService {
  GrammarNounsPathMetadataService(this._client, {UserScope? scope})
      : _lease = (scope ?? UserScope.instance).capture();
  final SupabaseClient _client;
  final UserLease _lease;

  /// Server-side actor/session/source/release gates apply on every read.
  /// No history enumeration or learner state write.
  Future<GrammarNounsPathMetadata> read(String sectionId, {
    String? attemptId,
  }) async {
    _lease.validate(writing: true);
    if (!GrammarNounsAssessmentService.supports(
        GrammarNounsAssessmentService.lessonId, sectionId) ||
        (attemptId != null && !GrammarNounsPathMetadata._uuid.hasMatch(attemptId))) {
      throw const FormatException('Invalid exact path request');
    }
    final response = await _client.rpc('get_grammar_nouns_path_metadata',
      params: {'p_section':sectionId, 'p_attempt_id':attemptId})
        .timeout(const Duration(seconds: 5));
    _lease.validate(writing: true);
    return GrammarNounsPathMetadata.parse(response, sectionId: sectionId,
        expectedAttemptId: attemptId);
  }
}
).hasMatch(raw)) {
      throw const FormatException('Invalid server path time');
    }
    final result = DateTime.tryParse(raw);
    if (result == null || !result.isUtc) {
      throw const FormatException('Invalid server path time');
    }
    return result;
  }

  factory GrammarNounsPathMetadata.parse(Object? raw, {
    required String sectionId,
    String? expectedAttemptId,
  }) {
    final count = GrammarNounsAssessmentService.sectionCounts[sectionId];
    if (count == null || raw is! Map ||
        raw.length != (expectedAttemptId == null ? 4 : 7) ||
        raw['section_id'] != sectionId ||
        raw['release_sha'] is! String ||
        !_hash.hasMatch(raw['release_sha'] as String) ||
        raw['question_count'] != count) {
      throw const FormatException('Invalid exact path metadata');
    }
    final checked = _serverTime(raw['checked_at']);
    if (expectedAttemptId == null) {
      if (!raw.keys.every(const {
        'section_id','release_sha','question_count','checked_at'
      }.contains)) {
        throw const FormatException('Invalid exact path anchor');
      }
      return GrammarNounsPathMetadata._(sectionId,
          raw['release_sha'] as String, count, checked, null, null, null);
    }
    if (!_uuid.hasMatch(expectedAttemptId) ||
        raw['attempt_id'] != expectedAttemptId ||
        raw['score'] is! int || (raw['score'] as int) < 0 ||
        (raw['score'] as int) > count) {
      throw const FormatException('Invalid exact completion metadata');
    }
    final submitted = _serverTime(raw['submitted_at']);
    if (submitted.isAfter(checked)) {
      throw const FormatException('Invalid completion time');
    }
    return GrammarNounsPathMetadata._(sectionId, raw['release_sha'] as String,
        count, checked, expectedAttemptId, submitted, raw['score'] as int);
  }

  /// Same anchored release, same actual local acknowledged outcome, and a
  /// newer immutable server completion. Local receivedAt is NOT authoritative.
  bool confirmsNewCompletion({
    required GrammarSubTopic section,
    required GrammarPracticeScore receipt,
    required String anchoredRelease,
    required DateTime anchorServerTime,
  }) => section.id == sectionId &&
      receipt.lessonId == GrammarNounsAssessmentService.lessonId &&
      receipt.subtopicId == sectionId &&
      receipt.contentFingerprint == grammarSectionFingerprint(section) &&
      GrammarNounsAssessmentService.sectionCounts[sectionId] ==
          section.questions.length &&
      receipt.total == questionCount && receipt.correct == score &&
      receipt.attemptId == attemptId && releaseSha == anchoredRelease &&
      submittedAt != null && submittedAt!.isAfter(anchorServerTime);
}

class GrammarNounsPathMetadataService {
  GrammarNounsPathMetadataService(this._client, {UserScope? scope})
      : _lease = (scope ?? UserScope.instance).capture();
  final SupabaseClient _client;
  final UserLease _lease;

  /// Server-side actor/session/source/release gates apply on every read.
  /// No history enumeration or learner state write.
  Future<GrammarNounsPathMetadata> read(String sectionId, {
    String? attemptId,
  }) async {
    _lease.validate(writing: true);
    if (!GrammarNounsAssessmentService.supports(
        GrammarNounsAssessmentService.lessonId, sectionId) ||
        (attemptId != null && !GrammarNounsPathMetadata._uuid.hasMatch(attemptId))) {
      throw const FormatException('Invalid exact path request');
    }
    final response = await _client.rpc('get_grammar_nouns_path_metadata',
      params: {'p_section':sectionId, 'p_attempt_id':attemptId})
        .timeout(const Duration(seconds: 5));
    _lease.validate(writing: true);
    return GrammarNounsPathMetadata.parse(response, sectionId: sectionId,
        expectedAttemptId: attemptId);
  }
}
