import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../../../core/storage/user_scope.dart';
import '../../../../core/storage/user_scoped_storage.dart';
import '../models/writing_model.dart';
import 'writing_original_task1.dart';

const _receiptKey = 'writing.original_completion.v1';
const _origin = 'original_local_writing_completion_v1';

/// Local practice count: whitespace-delimited tokens must contain a letter or
/// digit. Hyphenated words and contractions stay one token; punctuation-only
/// input does not satisfy the completion target. Not an official IELTS count.
int countOriginalWritingPracticeWords(String text) {
  final wordToken = RegExp(r'[A-Za-z0-9À-ÖØ-öø-ÿĀ-žẠ-ỹ]');
  return text.split(RegExp(r'\s+')).where(wordToken.hasMatch).length;
}

/// This digest identifies the actual local authored prompt and its visual
/// values/positions, not an official assessment key or a model score.
String? originalWritingPromptFingerprint(WritingPrompt prompt) {
  final visual = prompt.originalChart;
  if (prompt.taskType != WritingTaskType.task1 || visual == null) return null;
  return sha256.convert(utf8.encode(jsonEncode({
    'schema': 'studydeck.original-writing-prompt.v1',
    'id': prompt.id,
    'taskType': prompt.taskType.name,
    'category': prompt.category.name,
    'title': prompt.title,
    'promptText': prompt.promptText,
    'minWords': prompt.minWords,
    'timeMinutes': prompt.timeMinutes,
    'visual': _visualData(visual),
  }))).toString();
}

Map<String, Object> _visualData(WritingOriginalVisual visual) {
  final Map<String, Object> content = switch (visual) {
    final WritingOriginalBarChart bar => {
        'kind': 'bar',
        'maximum': bar.maximum,
        'points': [
          for (final point in bar.points)
            {'label': point.label, 'value': point.value},
        ],
      },
    final WritingOriginalTable table => {
        'kind': 'table',
        'rowHeading': table.rowHeading,
        'columns': table.columns,
        'rows': [
          for (final row in table.rows)
            {'label': row.label, 'values': row.values},
        ],
      },
    final WritingOriginalLineChart line => {
        'kind': 'line',
        'maximum': line.maximum,
        'labels': line.labels,
        'series': [
          for (final series in line.series)
            {'label': series.label, 'values': series.values},
        ],
      },
    final WritingOriginalPieChart pie => {
        'kind': 'pie',
        'periods': pie.periods,
        'rows': [
          for (final row in pie.rows)
            {'label': row.label, 'values': row.values},
        ],
      },
    final WritingOriginalMap map => {
        'kind': 'map',
        'layouts': [
          for (final layout in map.layouts)
            {'label': layout.label, 'rows': layout.rows},
        ],
      },
    final WritingOriginalProcess process => {
        'kind': 'process',
        'steps': [
          for (final step in process.steps)
            {'label': step.label, 'detail': step.detail},
        ],
      },
    final WritingOriginalMixedChart mixed => {
        'kind': 'mixed',
        'bar': _visualData(mixed.bar),
        'table': _visualData(mixed.table),
      },
  };
  return {
    'title': visual.title,
    'unit': visual.unit,
    ...content,
  };
}

/// Only exact, currently bundled original prompts contribute to completion.
/// Changing prompt content or a visual value changes its digest automatically.
final currentOriginalWritingPromptFingerprints =
    Map<String, String>.unmodifiable({
  for (final prompt in originalWritingTask1Prompts)
    prompt.id: originalWritingPromptFingerprint(prompt)!,
});

bool isCurrentOriginalWritingPrompt(WritingPrompt prompt) {
  final expected = currentOriginalWritingPromptFingerprints[prompt.id];
  return expected != null &&
      originalWritingPromptFingerprint(prompt) == expected;
}

/// A device-local, learner-confirmed practice completion. No essay data,
/// word count, model feedback, score or inferred proficiency is retained.
class WritingOriginalCompletionReceipt {
  final String promptId;
  final String contentFingerprint;
  final DateTime confirmedAt;

  const WritingOriginalCompletionReceipt._(
      this.promptId, this.contentFingerprint, this.confirmedAt);

  Map<String, Object> _toJson() => {
        'origin': _origin,
        'promptId': promptId,
        'contentFingerprint': contentFingerprint,
        'confirmedAt': confirmedAt.toIso8601String(),
      };
}

class WritingOriginalCompletionRepository {
  final UserLease lease;
  final DateTime Function() _clock;

  WritingOriginalCompletionRepository(
      {required this.lease, DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  UserScopedStorage _storage({bool writing = false}) {
    lease.validate(writing: writing);
    final storage = UserScopedStorage(scope: lease.scope);
    if (storage.lease.owner != lease.owner ||
        storage.lease.generation != lease.generation) {
      throw const UserScopeException();
    }
    return storage;
  }

  /// Strict parsing: malformed, ambiguous, or duplicate identities fail closed
  /// rather than appearing as a zero or an invented completion.
  static List<WritingOriginalCompletionReceipt> _decode(String? raw) {
    if (raw == null) return [];
    try {
      final data = jsonDecode(raw);
      if (data is! List || data.length > 512) {
        throw const FormatException('Invalid completion list.');
      }
      final ids = <String>{};
      final receipts = <WritingOriginalCompletionReceipt>[];
      for (final item in data) {
        if (item is! Map<String, dynamic> ||
            item.length != 4 || item['origin'] != _origin) {
          throw const FormatException('Invalid completion receipt.');
        }
        final id = item['promptId'];
        final fingerprint = item['contentFingerprint'];
        final rawTime = item['confirmedAt'];
        if (id is! String ||
            !RegExp(r'^studydeck-original-task1-[a-z0-9-]+-v[1-9][0-9]*$')
                .hasMatch(id) ||
            fingerprint is! String ||
            !RegExp(r'^[a-f0-9]{64}$').hasMatch(fingerprint) ||
            rawTime is! String ||
            !ids.add('$id:$fingerprint')) {
          throw const FormatException('Invalid completion identity.');
        }
        final time = DateTime.tryParse(rawTime);
        if (time == null || !time.isUtc || time.toIso8601String() != rawTime) {
          throw const FormatException('Invalid completion timestamp.');
        }
        receipts.add(WritingOriginalCompletionReceipt._(
            id, fingerprint, time));
      }
      return receipts;
    } catch (_) {
      // Decoder errors may embed private source data. Expose no raw envelope.
      throw const FormatException('Invalid Writing completion receipts.');
    }
  }

  Future<List<WritingOriginalCompletionReceipt>> read() async {
    lease.validate();
    if (lease.owner == null) return const [];
    final storage = _storage();
    return storage.run(() async {
      final prefs = await storage.open();
      return List<WritingOriginalCompletionReceipt>.unmodifiable(
          _decode(prefs.getString(_receiptKey)));
    });
  }

  /// Confirm only a canonical original prompt whose learner reached the
  /// word-count target and explicitly selected confirmation in the UI.
  /// [achievedWords] is checked but not saved. Reconfirming the same content
  /// returns the first receipt; revising a prompt digest creates a new identity.
  Future<WritingOriginalCompletionReceipt> confirm(
      WritingPrompt prompt, {required int achievedWords}) async {
    lease.validate(writing: true);
    final fingerprint = currentOriginalWritingPromptFingerprints[prompt.id];
    if (fingerprint == null || !isCurrentOriginalWritingPrompt(prompt) ||
        achievedWords < prompt.minWords) {
      throw ArgumentError('Not a current completed original Writing practice.');
    }
    final storage = _storage(writing: true);
    return storage.run(() async {
      lease.validate(writing: true);
      final prefs = await storage.open();
      final receipts = _decode(prefs.getString(_receiptKey));
      for (final receipt in receipts) {
        if (receipt.promptId == prompt.id &&
            receipt.contentFingerprint == fingerprint) {
          return receipt;
        }
      }
      if (receipts.length >= 512) {
        throw StateError('Writing completion storage is full.');
      }
      final receipt = WritingOriginalCompletionReceipt._(
          prompt.id, fingerprint, _clock().toUtc());
      await prefs.setString(_receiptKey, jsonEncode([
        for (final existing in receipts) existing._toJson(),
        receipt._toJson(),
      ]));
      lease.validate(writing: true);
      return receipt;
    });
  }
}
