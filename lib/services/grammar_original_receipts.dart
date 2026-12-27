import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../core/storage/user_scope.dart';
import '../core/storage/user_scoped_storage.dart';
import '../features/grammar/data/grammar_original_practice.dart';

/// A device-local, independently authored practice score. This is not a
/// official IELTS score, cloud assessment, or certified proficiency result.
class GrammarOriginalReceipt {
  GrammarOriginalReceipt._(this.attemptId, this.receivedAt,
      this.lessonId, this.sectionId, this.contentFingerprint, Map<int, int> answers)
      : answers = Map.unmodifiable(answers);

  static const origin = GrammarOriginalPractice.origin;
  final String lessonId, sectionId, contentFingerprint;
  static final _validId = RegExp(r'^[0-9a-f]{32}$');
  final String attemptId;
  final DateTime receivedAt;
  final Map<int, int> answers;

  int get total => GrammarOriginalPractice.totalFor(lessonId, sectionId);
  int get answered => answers.length;
  int get correct {
    final items = GrammarOriginalPractice.questionsFor(lessonId, sectionId);
    return answers.entries
        .where((entry) => items[entry.key].correctIndex == entry.value).length;
  }
  int get wrong => answered - correct;
  int get blank => total - answered;

  static String newAttemptId() {
    final random = Random.secure();
    return List.generate(16, (_) => random.nextInt(256)
        .toRadixString(16).padLeft(2, '0')).join();
  }

  factory GrammarOriginalReceipt.fromAnswers({
    required String attemptId,
    required String lessonId,
    required String sectionId,
    required DateTime receivedAt,
    required Map<int, int> answers,
  }) {
    if (!_validId.hasMatch(attemptId)) {
      throw const FormatException('Invalid original Grammar attempt ID');
    }
    final questions = GrammarOriginalPractice.questionsFor(lessonId, sectionId);
    if (questions.isEmpty) {
      throw const FormatException('Unknown original Grammar section');
    }
    for (final entry in answers.entries) {
      if (entry.key < 0 ||
          entry.key >= questions.length ||
          entry.value < 0 ||
          entry.value >= questions[entry.key].options.length) {
        throw const FormatException('Invalid original Grammar answer');
      }
    }
    final fingerprint = sha256.convert(utf8.encode(jsonEncode([
      for (final q in questions) [q.id, q.questionText, q.options, q.correctIndex, q.explanation],
    ]))).toString();
    return GrammarOriginalReceipt._(attemptId, receivedAt.toUtc(), lessonId,
        sectionId, fingerprint, answers);
  }

  Map<String, Object> toJson() => {
    'lessonId': lessonId,
    'sectionId': sectionId,
    'origin': origin,
    'contentFingerprint': contentFingerprint,
    'attemptId': attemptId,
    'receivedAt': receivedAt.toIso8601String(),
    'answers': {
      for (final entry in answers.entries) entry.key.toString(): entry.value,
    },
  };

  factory GrammarOriginalReceipt.fromJson(Object? raw) {
    const invalid = FormatException('Invalid original Grammar receipt');
    if (raw is! Map ||
        raw.length != 7 ||
        raw['contentFingerprint'] is! String ||
        raw['lessonId'] is! String ||
        raw['sectionId'] is! String ||
        raw['origin'] != origin ||
        raw['attemptId'] is! String ||
        raw['receivedAt'] is! String ||
        raw['answers'] is! Map) {
      throw invalid;
    }
    final time = DateTime.tryParse(raw['receivedAt'] as String);
    if (time == null || !time.isUtc ||
        time.toIso8601String() != raw['receivedAt']) {
      throw invalid;
    }
    final answers = <int, int>{};
    for (final entry in (raw['answers'] as Map).entries) {
      if (entry.key is! String || entry.value is! int) throw invalid;
      final number = int.tryParse(entry.key as String);
      if (number == null || number.toString() != entry.key ||
          answers.containsKey(number)) {
        throw invalid;
      }
      answers[number] = entry.value as int;
    }
    final receipt = GrammarOriginalReceipt.fromAnswers(
      attemptId: raw['attemptId'] as String,
      lessonId: raw['lessonId'] as String,
      sectionId: raw['sectionId'] as String,
      receivedAt: time,
      answers: answers,
    );
    if (receipt.contentFingerprint != raw['contentFingerprint']) throw invalid;
    return receipt;
  }
}

class GrammarOriginalReceipts {
  GrammarOriginalReceipts({UserScope? scope})
      : _storage = UserScopedStorage(scope: scope);
  final UserScopedStorage _storage;
  static const key = 'grammar-original-section-receipts:v1';

  static List<GrammarOriginalReceipt> _decode(String? raw) {
    if (raw == null) return [];
    final data = jsonDecode(raw);
    if (data is! List) {
      throw const FormatException('Invalid original Grammar history');
    }
    final rows = data.map(GrammarOriginalReceipt.fromJson).toList();
    if (rows.map((row) => row.attemptId).toSet().length != rows.length) {
      throw const FormatException('Duplicate original Grammar receipt');
    }
    return rows;
  }

  Future<List<GrammarOriginalReceipt>> read() async {
    _storage.lease.validate();
    if (_storage.lease.owner == null) return [];
    return _storage.run(() async {
      final rows = _decode((await _storage.open()).getString(key));
      rows.sort((a, b) {
        final time = b.receivedAt.compareTo(a.receivedAt);
        return time == 0 ? a.attemptId.compareTo(b.attemptId) : time;
      });
      return List.unmodifiable(rows);
    });
  }

  /// Same-attempt replay preserves the first receipt; a changed answer
  /// cannot be substituted even when the aggregate score is unchanged.
  Future<void> record(GrammarOriginalReceipt receipt) async {
    _storage.lease.validate(writing: true);
    await _storage.run(() async {
      final prefs = await _storage.open();
      final rows = _decode(prefs.getString(key));
      for (final row in rows) {
        if (row.attemptId != receipt.attemptId) continue;
        if (row.lessonId != receipt.lessonId || row.sectionId != receipt.sectionId ||
            row.contentFingerprint != receipt.contentFingerprint ||
            row.answers.length != receipt.answers.length ||
            row.answers.entries.any((entry) =>
                receipt.answers[entry.key] != entry.value)) {
          throw const FormatException('Conflicting original Grammar receipt');
        }
        return;
      }
      rows.add(receipt);
      await prefs.setString(key,
          jsonEncode(rows.map((row) => row.toJson()).toList()));
    });
  }
}
