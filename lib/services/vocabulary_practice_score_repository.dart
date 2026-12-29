import 'dart:convert';
import 'dart:math';

import '../core/storage/user_scoped_storage.dart';
import 'skill_evidence_service.dart';
import 'vocabulary_practice_source.dart';

enum VocabularyPracticeKind { cefr, ielts }

/// Device-local meaning-choice result, not a CEFR level, IELTS band or
/// flashcard mastery score. No learner answers or word text are retained.
class VocabularyPracticeScore {
  VocabularyPracticeScore({
    required this.attemptId,
    required String deckId,
    required this.kind,
    required this.correct,
    required this.total,
    required DateTime completedAt,
    this.sourceBinding,
    List<int>? questionWordIds,
  }) : deckId = sourceBinding != null && kind == VocabularyPracticeKind.cefr &&
            deckId.startsWith('CEFR_') ? deckId.substring(5) : deckId,
       completedAt = completedAt.toUtc(),
       questionWordIds = questionWordIds == null ? null : List.unmodifiable(questionWordIds) {
    final binding = this.sourceBinding;
    final prompts = this.questionWordIds;
    if (attemptId.trim().isEmpty ||
        this.deckId.trim().isEmpty ||
        total <= 0 ||
        correct < 0 ||
        correct > total ||
        (kind == VocabularyPracticeKind.cefr && total > 5) ||
        (binding == null) != (prompts == null) ||
        (binding != null && (prompts == null || binding.deckId != this.deckId ||
            binding.isCefr != (kind == VocabularyPracticeKind.cefr) ||
            prompts.length != total || prompts.toSet().length != total ||
            !binding.wordIds.toSet().containsAll(prompts)))) {
      throw const FormatException('Invalid vocabulary practice receipt');
    }
  }

  factory VocabularyPracticeScore.firstRound({
    required String deckId,
    required VocabularyPracticeKind kind,
    required int correct,
    required int total,
    VocabularyPracticeSourceBinding? sourceBinding,
    List<int>? questionWordIds,
  }) {
    final rng = Random.secure();
    final id = List.generate(16, (_) => rng.nextInt(256))
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return VocabularyPracticeScore(
      attemptId: id,
      deckId: deckId,
      kind: kind,
      correct: correct,
      total: total,
      completedAt: DateTime.now(),
      sourceBinding: sourceBinding,
      questionWordIds: questionWordIds,
    );
  }

  final String attemptId, deckId;
  final VocabularyPracticeKind kind;
  final int correct, total;
  final DateTime completedAt;
  final VocabularyPracticeSourceBinding? sourceBinding;
  final List<int>? questionWordIds;
  bool get hasExactSource => sourceBinding != null;

  Map<String, Object> toJson() => {
        'attemptId': attemptId,
        'deckId': deckId,
        'kind': kind.name,
        'correct': correct,
        'total': total,
        'completedAt': completedAt.toIso8601String(),
        'origin': hasExactSource ? 'local_answer_key_v2' : 'local_answer_key_v1',
        if (hasExactSource) 'sourceBinding': sourceBinding!.toJson(),
        if (hasExactSource) 'questionWordIds': questionWordIds!,
      };

  factory VocabularyPracticeScore.fromJson(
      Object? raw, VocabularyPracticeKind kind) {
    if (raw is! Map ||
        (raw.length != 7 && raw.length != 9) ||
        raw['attemptId'] is! String ||
        raw['deckId'] is! String ||
        raw['kind'] != kind.name ||
        raw['correct'] is! int ||
        raw['total'] is! int ||
        raw['completedAt'] is! String ||
        DateTime.tryParse(raw['completedAt'] as String) == null ||
        (raw.length == 7 && raw['origin'] != 'local_answer_key_v1') ||
        (raw.length == 9 && (raw['origin'] != 'local_answer_key_v2' ||
            raw['sourceBinding'] is! Map || raw['questionWordIds'] is! List ||
            (raw['questionWordIds'] as List).any((id) => id is! int)))) {
      throw const FormatException('Invalid vocabulary practice receipt');
    }
    return VocabularyPracticeScore(
      attemptId: raw['attemptId'] as String,
      deckId: raw['deckId'] as String,
      kind: kind,
      correct: raw['correct'] as int,
      total: raw['total'] as int,
      completedAt: DateTime.parse(raw['completedAt'] as String),
      sourceBinding: raw.length == 9
          ? VocabularyPracticeSourceBinding.fromJson(raw['sourceBinding']) : null,
      questionWordIds: raw.length == 9
          ? (raw['questionWordIds'] as List).cast<int>() : null,
    );
  }
}

class VocabularyPracticeScoreRepository {
  VocabularyPracticeScoreRepository({UserScopedStorage? storage})
      : _storage = storage ?? UserScopedStorage();

  final UserScopedStorage _storage;
  static const historyLimit = 20;
  static String _key(VocabularyPracticeKind kind) =>
      'vocabulary-meaning-score-receipts:${kind.name}:v1';

  /// Idempotent for the retained history. Conflicts are never silently
  /// overwritten; the UI can retry the same immutable original receipt.
  Future<void> record(VocabularyPracticeScore score) {
    _storage.lease.validate(writing: true);
    return _storage.run(() async {
      final prefs = await _storage.open();
      final scores = _decode(prefs.getString(_key(score.kind)), score.kind);
      final matches =
          scores.where((entry) => entry.attemptId == score.attemptId);
      if (matches.isNotEmpty) {
        final prior = matches.single;
        if (jsonEncode(prior.toJson()) != jsonEncode(score.toJson())) {
          throw const FormatException('Conflicting vocabulary practice receipt');
        }
        return;
      }
      scores.add(score);
      _sort(scores);
      await prefs.setString(
        _key(score.kind),
        jsonEncode(scores.take(historyLimit).map((row) => row.toJson()).toList()),
      );
    });
  }

  Future<List<VocabularyPracticeScore>> readHistory(
      VocabularyPracticeKind kind) async {
    _storage.lease.validate();
    if (_storage.lease.owner == null) return const [];
    return _storage.run(() async {
      final prefs = await _storage.open();
      return List.unmodifiable(_decode(prefs.getString(_key(kind)), kind));
    });
  }

  Future<PracticeEvidence> readEvidence(VocabularyPracticeKind kind) async {
    try {
      final scores = await readHistory(kind);
      if (scores.isEmpty) return const PracticeEvidence();
      return PracticeEvidence(
        correct: scores.first.correct,
        total: scores.first.total,
        count: scores.length,
      );
    } catch (_) {
      _storage.lease.validate();
      return const PracticeEvidence(unavailable: true);
    }
  }

  static List<VocabularyPracticeScore> _decode(
      String? raw, VocabularyPracticeKind kind) {
    if (raw == null) return [];
    final decoded = jsonDecode(raw);
    if (decoded is! List || decoded.length > historyLimit) {
      throw const FormatException('Invalid vocabulary practice history');
    }
    final ids = <String>{};
    final scores = <VocabularyPracticeScore>[];
    for (final row in decoded) {
      final score = VocabularyPracticeScore.fromJson(row, kind);
      if (!ids.add(score.attemptId)) {
        throw const FormatException('Duplicate vocabulary practice receipt');
      }
      scores.add(score);
    }
    _sort(scores);
    return scores;
  }

  static void _sort(List<VocabularyPracticeScore> scores) {
    scores.sort((a, b) {
      final date = b.completedAt.compareTo(a.completedAt);
      return date != 0 ? date : b.attemptId.compareTo(a.attemptId);
    });
  }
}
