import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../core/storage/user_scope.dart';
import '../core/storage/user_scoped_storage.dart';
import '../features/skills/reading/data/reading_typed_original_practice.dart';

/// Independently authored typed Reading practice. This receipt is neither
/// an existing six/forty-question Reading receipt nor an IELTS assessment.
class ReadingTypedOriginalReceipt {
  ReadingTypedOriginalReceipt._(this.attemptId, this.receivedAt,
      Map<String, String> answers) : answers = Map.unmodifiable(answers);

  static const testId = ReadingTypedOriginalPractice.id;
  static const origin = 'studydeck_original_typed_reading_v1';
  static final _validAttemptId = RegExp(r'^[0-9a-f]{32}$');
  static final currentFingerprint = sha256.convert(utf8.encode(jsonEncode([
    testId,
    ReadingTypedOriginalPractice.title,
    ReadingTypedOriginalPractice.paragraphs,
    for (final item in ReadingTypedOriginalPractice.questions)
      [item.id, item.kind.name, item.paragraph, item.prompt,
        [for (final option in item.options) [option.id, option.label]],
        item.answer, item.evidence, item.explanation],
  ]))).toString();

  final String attemptId;
  final DateTime receivedAt;
  final Map<String, String> answers;
  String get contentFingerprint => currentFingerprint;
  int get total => ReadingTypedOriginalPractice.questions.length;
  int get answered => answers.length;
  int get correct => ReadingTypedOriginalPractice.questions.where((question) {
    final answer = answers[question.id];
    return answer != null && question.isCorrect(answer);
  }).length;
  int get wrong => answered - correct;
  int get blank => total - answered;

  static String newAttemptId() {
    final random = Random.secure();
    return List.generate(16, (_) => random.nextInt(256)
        .toRadixString(16).padLeft(2, '0')).join();
  }

  factory ReadingTypedOriginalReceipt.fromAnswers({
    required String attemptId,
    required DateTime receivedAt,
    required Map<String, String> answers,
  }) {
    if (!_validAttemptId.hasMatch(attemptId)) {
      throw const FormatException('Invalid typed Reading attempt ID');
    }
    final questions = {
      for (final question in ReadingTypedOriginalPractice.questions) question.id: question,
    };
    for (final entry in answers.entries) {
      final question = questions[entry.key];
      if (question == null || !question.supports(entry.value)) {
        throw const FormatException('Invalid typed Reading response');
      }
    }
    return ReadingTypedOriginalReceipt._(attemptId, receivedAt.toUtc(), answers);
  }

  Map<String, Object> toJson() => {
    'testId': testId,
    'origin': origin,
    'contentFingerprint': contentFingerprint,
    'attemptId': attemptId,
    'receivedAt': receivedAt.toIso8601String(),
    'answers': answers,
  };

  factory ReadingTypedOriginalReceipt.fromJson(Object? value) {
    const invalid = FormatException('Invalid typed Reading receipt');
    if (value is! Map || value.length != 6 ||
        value['testId'] != testId || value['origin'] != origin ||
        value['contentFingerprint'] != currentFingerprint ||
        value['attemptId'] is! String || value['receivedAt'] is! String ||
        value['answers'] is! Map) {
      throw invalid;
    }
    final time = DateTime.tryParse(value['receivedAt'] as String);
    if (time == null || !time.isUtc ||
        time.toIso8601String() != value['receivedAt']) {
      throw invalid;
    }
    final answers = <String, String>{};
    for (final entry in (value['answers'] as Map).entries) {
      if (entry.key is! String || entry.value is! String ||
          answers.containsKey(entry.key)) {
        throw invalid;
      }
      answers[entry.key as String] = entry.value as String;
    }
    return ReadingTypedOriginalReceipt.fromAnswers(
      attemptId: value['attemptId'] as String, receivedAt: time, answers: answers);
  }
}

/// Bounded device-local retained attempts. A same-attempt retry retains the
/// original receipt exactly; old evicted attempts don't imply lifetime history.
/// Guest practice is computed locally without writing an account receipt.
class ReadingTypedOriginalReceipts {
  ReadingTypedOriginalReceipts({UserScope? scope})
      : _storage = UserScopedStorage(scope: scope);

  final UserScopedStorage _storage;
  static const key = 'reading-original-typed-receipts:v1';
  static const historyLimit = 30;

  static List<ReadingTypedOriginalReceipt> _decode(String? raw) {
    if (raw == null) return [];
    final data = jsonDecode(raw);
    if (data is! List || data.length > historyLimit) {
      throw const FormatException('Invalid typed Reading retained history');
    }
    final rows = data.map(ReadingTypedOriginalReceipt.fromJson).toList();
    if (rows.map((row) => row.attemptId).toSet().length != rows.length) {
      throw const FormatException('Duplicate typed Reading receipt');
    }
    rows.sort((a, b) {
      final date = b.receivedAt.compareTo(a.receivedAt);
      return date == 0 ? a.attemptId.compareTo(b.attemptId) : date;
    });
    return rows;
  }

  Future<List<ReadingTypedOriginalReceipt>> read() async {
    _storage.lease.validate();
    if (_storage.lease.owner == null) return [];
    return _storage.run(() async =>
        List.unmodifiable(_decode((await _storage.open()).getString(key))));
  }

  Future<void> record(ReadingTypedOriginalReceipt receipt) async {
    if (_storage.lease.owner == null) {
      _storage.lease.validate();
      return;
    }
    _storage.lease.validate(writing: true);
    await _storage.run(() async {
      final prefs = await _storage.open();
      final rows = _decode(prefs.getString(key));
      for (final prior in rows) {
        if (prior.attemptId != receipt.attemptId) continue;
        if (prior.receivedAt != receipt.receivedAt ||
            prior.contentFingerprint != receipt.contentFingerprint ||
            prior.answers.length != receipt.answers.length ||
            prior.answers.entries.any((entry) =>
                receipt.answers[entry.key] != entry.value)) {
          throw const FormatException('Conflicting typed Reading first receipt');
        }
        return;
      }
      rows.add(receipt);
      rows.sort((a, b) {
        final date = b.receivedAt.compareTo(a.receivedAt);
        return date == 0 ? a.attemptId.compareTo(b.attemptId) : date;
      });
      await prefs.setString(key,
          jsonEncode(rows.take(historyLimit).map((row) => row.toJson()).toList()));
    });
  }
}
