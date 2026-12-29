import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/storage/user_scope.dart';
import '../models/speaking_model.dart';

enum SpeakingTypedReviewStatus {
  unavailable, declined, incomplete, quota, unassessed, reviewed,
}

enum SpeakingTypedCriterion {
  relevance,
  organization,
  vocabulary,
  grammar,
}

class SpeakingTypedObservation {
  const SpeakingTypedObservation(this.criterion, this.score, this.excerpt,
      this.feedback);
  final SpeakingTypedCriterion criterion;
  final int score;
  final String excerpt, feedback;
}

class SpeakingTypedReviewResult {
  const SpeakingTypedReviewResult._(this.status,
      [this.criteria = const []]);

  final SpeakingTypedReviewStatus status;
  final List<SpeakingTypedObservation> criteria;

  // This is a formative typed-content indicator, never an IELTS or acoustic
  // result. No total exists on incomplete/invalid/declined responses.
  int? get contentScore => status == SpeakingTypedReviewStatus.reviewed
      ? criteria.fold<int>(0, (sum, item) => sum + item.score)
      : null;
}

class SpeakingTypedAttempt {
  const SpeakingTypedAttempt._(
      this._pilot, this.requestId, this.promptId, this.part, this._answer,
      this.digest, this.sourceDigest);

  final SpeakingTypedReviewPilot _pilot;
  final String requestId, promptId, digest, sourceDigest;
  final SpeakingPart part;
  final String _answer;

  String get consentText => _answer;

  Map<String, dynamic> _payload() => {
        'version': SpeakingTypedReviewPilot.version,
        'requestId': requestId,
        'promptId': promptId,
        'part': part.name,
        'digest': digest,
        'sourceDigest': sourceDigest,
        'typedAnswer': _answer,
        'consent': true,
        'consentVersion': 'typed-review-local-fixture-v2',
      };
}

typedef SpeakingTypedTransport =
    Future<({int status, Object? body})> Function(Map<String, dynamic> input);

/// Fixture-only typed practice feedback. No production endpoint is connected.
/// Keep consent distinct from normal chat, and never include recording/audio,
/// source answer, question text, account identifier, or storage path.
class SpeakingTypedReviewPilot {
  SpeakingTypedReviewPilot.disabled({UserScope? scope})
      : _lease = (scope ?? UserScope.instance).capture(),
        _send = null;

  @visibleForTesting
  SpeakingTypedReviewPilot.fixture(SpeakingTypedTransport send,
      {UserScope? scope})
      : _lease = (scope ?? UserScope.instance).capture(),
        _send = kDebugMode ? send : null;

  static const version = 'speaking-typed-content-v2';
  static final _word = RegExp(r"[A-Za-z]+(?:['’][A-Za-z]+)*");
  static final _controls = RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f]');

  final UserLease _lease;
  final SpeakingTypedTransport? _send;
  final _sent = <String>{};
  bool _busy = false;

  bool get available => _send != null && _lease.isCurrent &&
      _lease.owner != null;

  static bool _canonical(Object? value, int min, int max) =>
      value is String && value.trim() == value && value.length >= min &&
      value.length <= max && !_controls.hasMatch(value);

  SpeakingTypedAttempt? prepare({
    required SpeakingQuestion question,
    required String typedAnswer,
  }) {
    if (!available || !_canonical(question.id, 1, 160)) return null;
    final cue = List<String>.of(question.cueCardPrompts ?? const []);
    if (!_canonical(question.questionText, 1, 2000) ||
        cue.length > 12 ||
        cue.any((point) => !_canonical(point, 1, 500)) ||
        (question.part == SpeakingPart.part2 && cue.isEmpty)) {
      return null;
    }
    final sourceDigest = sha256.convert(utf8.encode(jsonEncode([
      question.id, question.part.name, question.questionText, cue,
    ]))).toString();
    final answer = typedAnswer.trim();
    if (!_canonical(answer, 24, 4000) ||
        _word.allMatches(answer).length < 8) {
      return null;
    }
    final digest = sha256.convert(utf8.encode(answer)).toString();
    if (_sent.contains(digest)) return null;
    final random = Random.secure();
    final requestId = List.generate(16,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    return SpeakingTypedAttempt._(
        this, requestId, question.id, question.part, answer, digest, sourceDigest);
  }

  Future<SpeakingTypedReviewResult> review(
    SpeakingTypedAttempt attempt, {
    required bool consented,
  }) async {
    if (!available || !identical(attempt._pilot, this) ||
        _busy || _sent.contains(attempt.digest)) {
      return const SpeakingTypedReviewResult._(
          SpeakingTypedReviewStatus.unavailable);
    }
    if (!consented) {
      return const SpeakingTypedReviewResult._(
          SpeakingTypedReviewStatus.declined);
    }
    final send = _send!;
    _busy = true;
    // Consume replay guard before any async work, including quota/errors.
    _sent.add(attempt.digest);
    try {
      final reply = await send(attempt._payload()).timeout(
          const Duration(seconds: 15));
      if (!available) {
        return const SpeakingTypedReviewResult._(
            SpeakingTypedReviewStatus.unavailable);
      }
      if (reply.status == 429) {
        return const SpeakingTypedReviewResult._(
            SpeakingTypedReviewStatus.quota);
      }
      if (reply.status != 200 || reply.body is! Map) {
        return const SpeakingTypedReviewResult._(
            SpeakingTypedReviewStatus.unavailable);
      }
      final body = reply.body as Map;
      final data = body['output'];
      if (!_keys(body, {'output'}) || data is! Map ||
          !_keys(data, {
            'version', 'requestId', 'promptId', 'part', 'digest', 'sourceDigest',
            'modality', 'kind', 'criteria',
          }) ||
          data['version'] != version ||
          data['requestId'] != attempt.requestId ||
          data['promptId'] != attempt.promptId ||
          data['part'] != attempt.part.name ||
          data['digest'] != attempt.digest ||
          data['sourceDigest'] != attempt.sourceDigest ||
          data['modality'] != 'typed_text' ||
          data['kind'] != 'formative_content' ||
          data['criteria'] is! List) {
        return const SpeakingTypedReviewResult._(
            SpeakingTypedReviewStatus.unassessed);
      }
      final rows = data['criteria'] as List;
      if (rows.length != SpeakingTypedCriterion.values.length) {
        return const SpeakingTypedReviewResult._(
            SpeakingTypedReviewStatus.unassessed);
      }
      final observations = <SpeakingTypedObservation>[];
      for (var i = 0; i < rows.length; i++) {
        final row = rows[i];
        final kind = SpeakingTypedCriterion.values[i];
        if (row is! Map ||
            !_keys(row, {'criterion', 'score', 'excerpt', 'feedback'}) ||
            row['criterion'] != kind.name ||
            row['score'] is! int || (row['score'] as int) < 0 ||
            (row['score'] as int) > 2 ||
            !_canonical(row['excerpt'], 8, 300) ||
            !attempt._answer.contains(row['excerpt'] as String) ||
            !_canonical(row['feedback'], 8, 500)) {
          return const SpeakingTypedReviewResult._(
              SpeakingTypedReviewStatus.unassessed);
        }
        observations.add(SpeakingTypedObservation(kind, row['score'] as int,
            row['excerpt'] as String, row['feedback'] as String));
      }
      return SpeakingTypedReviewResult._(
          SpeakingTypedReviewStatus.reviewed, List.unmodifiable(observations));
    } catch (_) {
      return const SpeakingTypedReviewResult._(
          SpeakingTypedReviewStatus.unassessed);
    } finally {
      _busy = false;
    }
  }

  static bool _keys(Map value, Set<String> expected) =>
      value.length == expected.length && expected.every(value.containsKey);
}
