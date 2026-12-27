import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../../../core/storage/user_scope.dart';
import '../../skills/writing/models/writing_model.dart';

class WritingTask1ChartPoint {
  const WritingTask1ChartPoint(this.label, this.value);
  final String label;
  final int value;
}

/// Immutable projection of the actual displayed original bar chart.
class WritingTask1BarSnapshot {
  WritingTask1BarSnapshot({
    required this.promptId,
    required this.promptText,
    required this.title,
    required this.unit,
    required this.maximum,
    required List<WritingTask1ChartPoint> points,
  }) : points = List.unmodifiable(points);

  static WritingTask1BarSnapshot? fromOriginalPrompt(WritingPrompt prompt) {
    final original = prompt.originalChart;
    if (original is! WritingOriginalBarChart || prompt.taskType != WritingTaskType.task1 ||
        prompt.category != WritingCategory.barChart ||
        prompt.imageUrl?.trim().isNotEmpty == true ||
        prompt.id != WritingTask1BarPilot.promptId) {
      return null;
    }
    final snapshot = WritingTask1BarSnapshot(
        promptId: prompt.id,
        promptText: prompt.promptText,
        title: original.title,
        unit: original.unit,
        maximum: original.maximum,
        points: [
          for (final point in original.points)
            WritingTask1ChartPoint(point.label, point.value),
        ]);
    return snapshot.digest == WritingTask1BarPilot.originalChartDigest
        ? snapshot
        : null;
  }

  final String promptId, promptText, title, unit;
  final int maximum;
  final List<WritingTask1ChartPoint> points;
  String get digest => sha256.convert(utf8.encode(jsonEncode({
        'promptId': promptId,
        'promptText': promptText,
        'title': title,
        'unit': unit,
        'maximum': maximum,
        'points': [
          for (final point in points) {'label': point.label, 'value': point.value}
        ],
      }))).toString();

  int? valueOf(String label) {
    for (final point in points) {
      if (point.label == label) return point.value;
    }
    return null;
  }
}

enum WritingTask1PilotStatus {
  unavailable, declined, quota, unassessed, reviewed,
}

enum WritingTask1Criterion {
  taskAchievement('task_achievement'),
  coherence('coherence'),
  lexical('lexical'),
  grammar('grammar');

  const WritingTask1Criterion(this.wireName);
  final String wireName;
}

class WritingTask1BarCriterion {
  const WritingTask1BarCriterion(this.kind, this.score, this.excerpt, this.feedback);
  final WritingTask1Criterion kind;
  final double score;
  final String excerpt, feedback;
}

class WritingTask1ChartClaim {
  const WritingTask1ChartClaim(this.kind, this.left, this.right,
      this.chartDerived, this.excerpt);
  final String kind, left, excerpt;
  final String? right;
  final int chartDerived;
}

/// A formative estimate from a checked chart and the learner's typed essay,
/// never an official IELTS result. An invalid or unchecked response has no score.
class WritingTask1BarResult {
  const WritingTask1BarResult._(this.status,
      [this.criteria = const [], this.chartClaims = const []]);
  final WritingTask1PilotStatus status;
  final List<WritingTask1BarCriterion> criteria;
  final List<WritingTask1ChartClaim> chartClaims;

  double? get practiceEstimate {
    if (status != WritingTask1PilotStatus.reviewed) return null;
    final mean =
        criteria.fold<double>(0, (sum, item) => sum + item.score) / criteria.length;
    return (mean * 2).round() / 2;
  }
}

class WritingTask1BarAttempt {
  const WritingTask1BarAttempt._(
      this._pilot, this.requestId, this.chart, this._essay, this.essayDigest);
  final WritingTask1BarPilot _pilot;
  final String requestId, essayDigest;
  final WritingTask1BarSnapshot chart;
  final String _essay;
  String get consentText => _essay;
  Map<String, dynamic> _payload() => {
        'version': WritingTask1BarPilot.version,
        'requestId': requestId,
        'promptId': chart.promptId,
        'chartDigest': chart.digest,
        'essayDigest': essayDigest,
        'essay': _essay,
        'consent': true,
        'consentVersion': 'task1-local-fixture-v1',
      };
}

typedef WritingTask1BarTransport =
    Future<({int status, Object? body})> Function(Map<String, dynamic> input);

/// Offline fixture-only adapter for one authored bar chart. Production
/// Task 2 gateway/route is not reused. No image or downloaded source upload.
class WritingTask1BarPilot {
  WritingTask1BarPilot.disabled({UserScope? scope})
      : _lease = (scope ?? UserScope.instance).capture(),
        _send = null;

  @visibleForTesting
  WritingTask1BarPilot.fixture(WritingTask1BarTransport send, {UserScope? scope})
      : _lease = (scope ?? UserScope.instance).capture(),
        _send = kDebugMode ? send : null;

  static const version = 'studydeck-writing-task1-bar-v1';
  static const promptId = 'studydeck-original-task1-community-visits-v1';
  static const originalChartDigest =
      '09254c0902d71b4c71e3bde1a76d6b17dd71595e3f52933f20582a235f249230';
  static final _word = RegExp(r"[A-Za-z]+(?:['’][A-Za-z]+)*");
  static final _controls = RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f]');
  final UserLease _lease;
  final WritingTask1BarTransport? _send;
  final _sent = <String>{};
  bool _busy = false;

  bool get available => _send != null && _lease.isCurrent && _lease.owner != null;
  static bool _canonical(Object? value, int min, int max) =>
      value is String && value.trim() == value && value.length >= min &&
      value.length <= max && !_controls.hasMatch(value);

  WritingTask1BarAttempt? prepare(WritingTask1BarSnapshot chart, String draft) {
    if (!available || chart.promptId != promptId || chart.points.length != 6 ||
        !_canonical(chart.promptText, 1, 3000) ||
        !_canonical(chart.title, 1, 300) || !_canonical(chart.unit, 1, 40) ||
        chart.points.any((point) => !_canonical(point.label, 1, 40)) ||
        chart.digest != originalChartDigest) {
      return null;
    }
    final essay = draft.trim();
    if (!_canonical(essay, 150, 16000) || _word.allMatches(essay).length < 150) {
      return null;
    }
    final essayDigest = sha256.convert(utf8.encode(essay)).toString();
    if (_sent.contains(essayDigest)) return null;
    final random = Random.secure();
    final requestId = List.generate(16,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    return WritingTask1BarAttempt._(this, requestId, chart, essay, essayDigest);
  }

  Future<WritingTask1BarResult> review(
    WritingTask1BarAttempt attempt, {
    required bool consented,
  }) async {
    if (!available || !identical(attempt._pilot, this) || _busy ||
        _sent.contains(attempt.essayDigest)) {
      return const WritingTask1BarResult._(WritingTask1PilotStatus.unavailable);
    }
    if (!consented) {
      return const WritingTask1BarResult._(WritingTask1PilotStatus.declined);
    }
    final send = _send!;
    _busy = true;
    _sent.add(attempt.essayDigest);
    try {
      final response = await send(attempt._payload()).timeout(
          const Duration(seconds: 30));
      if (!available) {
        return const WritingTask1BarResult._(WritingTask1PilotStatus.unavailable);
      }
      if (response.status == 429) {
        return const WritingTask1BarResult._(WritingTask1PilotStatus.quota);
      }
      if (response.status != 200 || response.body is! Map) {
        return const WritingTask1BarResult._(WritingTask1PilotStatus.unavailable);
      }
      final envelope = response.body as Map;
      final output = envelope['output'];
      if (!_keys(envelope, {'output'}) || output is! Map ||
          !_keys(output, {
            'version', 'requestId', 'promptId', 'chartDigest', 'essayDigest',
            'taskType', 'kind', 'criteria', 'chartClaims',
          }) ||
          output['version'] != version ||
          output['requestId'] != attempt.requestId ||
          output['promptId'] != attempt.chart.promptId ||
          output['chartDigest'] != attempt.chart.digest ||
          output['essayDigest'] != attempt.essayDigest ||
          output['taskType'] != 'task1_bar' || output['kind'] != 'practice_estimate' ||
          output['criteria'] is! List || output['chartClaims'] is! List) {
        return const WritingTask1BarResult._(WritingTask1PilotStatus.unassessed);
      }
      final rows = output['criteria'] as List;
      if (rows.length != WritingTask1Criterion.values.length) {
        return const WritingTask1BarResult._(WritingTask1PilotStatus.unassessed);
      }
      final scored = <WritingTask1BarCriterion>[];
      for (var i = 0; i < rows.length; i++) {
        final row = rows[i];
        final kind = WritingTask1Criterion.values[i];
        final score = row is Map ? row['score'] : null;
        if (row is! Map ||
            !_keys(row, {'criterion', 'score', 'excerpt', 'feedback'}) ||
            row['criterion'] != kind.wireName ||
            score is! num || !score.isFinite || score < 1 || score > 9 ||
            score * 2 != (score * 2).roundToDouble() ||
            !_canonical(row['excerpt'], 8, 300) ||
            !attempt._essay.contains(row['excerpt'] as String) ||
            !_canonical(row['feedback'], 8, 500)) {
          return const WritingTask1BarResult._(WritingTask1PilotStatus.unassessed);
        }
        scored.add(WritingTask1BarCriterion(kind, score.toDouble(),
            row['excerpt'] as String, row['feedback'] as String));
      }
      final claims = output['chartClaims'] as List;
      if (claims.isEmpty || claims.length > 12) {
        return const WritingTask1BarResult._(WritingTask1PilotStatus.unassessed);
      }
      final checked = <WritingTask1ChartClaim>[];
      final seen = <String>{};
      for (final row in claims) {
        if (row is! Map || !_keys(row, {'kind', 'left', 'right', 'chartDerived', 'excerpt'}) ||
            !_canonical(row['left'], 1, 40) ||
            !_canonical(row['excerpt'], 8, 300) ||
            !attempt._essay.contains(row['excerpt'] as String) ||
            row['chartDerived'] is! int || row['kind'] is! String) {
          return const WritingTask1BarResult._(WritingTask1PilotStatus.unassessed);
        }
        final kind = row['kind'] as String;
        final left = row['left'] as String;
        final right = row['right'];
        final derived = row['chartDerived'] as int;
        final excerpt = row['excerpt'] as String;
        final leftValue = attempt.chart.valueOf(left);
        if (leftValue == null) {
          return const WritingTask1BarResult._(WritingTask1PilotStatus.unassessed);
        }
        final valid = switch (kind) {
          'difference' => right is String && right != left &&
              attempt.chart.valueOf(right) != null &&
              leftValue - attempt.chart.valueOf(right)! == derived,
          'value' => right == null && leftValue == derived,
          'highest' => right == null && leftValue == derived &&
              attempt.chart.points.every((point) => point.value <= leftValue),
          'lowest' => right == null && leftValue == derived &&
              attempt.chart.points.every((point) => point.value >= leftValue),
          _ => false,
        };
        if (!valid || !seen.add(jsonEncode([kind, left, right, derived, excerpt]))) {
          return const WritingTask1BarResult._(WritingTask1PilotStatus.unassessed);
        }
        checked.add(WritingTask1ChartClaim(kind, left, right as String?, derived, excerpt));
      }
      return WritingTask1BarResult._(WritingTask1PilotStatus.reviewed,
          List.unmodifiable(scored), List.unmodifiable(checked));
    } catch (_) {
      return const WritingTask1BarResult._(WritingTask1PilotStatus.unassessed);
    } finally {
      _busy = false;
    }
  }

  static bool _keys(Map value, Set<String> expected) =>
      value.length == expected.length && expected.every(value.containsKey);
}
