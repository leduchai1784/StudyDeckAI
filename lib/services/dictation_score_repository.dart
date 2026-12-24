import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../core/storage/user_scoped_storage.dart';
import '../features/skills/listening/models/dictation_model.dart';
import '../features/skills/listening/models/dictation_practice_evidence.dart';

/// Identifies the exact ordered scoring content, not a server release or an
/// audio recording. Only TTS text and explicitly public, unsigned Supabase
/// object URLs can supply a stable media locator, not immutable media bytes or
/// version. A future recommendation still needs current publication/access
/// and release-revision evidence where content can change. Do not hash query strings,
/// credentials, temporary/private URLs or assume they identify stable media.
/// A null result leaves the ordinary score usable as historical evidence only.
String? dictationExerciseFingerprint(DictationExercise exercise) {
  final id = exercise.id;
  final sentences = exercise.sentences;
  if (id.isEmpty ||
      id != id.trim() ||
      sentences.isEmpty ||
      (exercise.declaredTotalSentences ?? sentences.length) !=
          sentences.length) {
    return null;
  }
  final numbers = <int>{};
  final snapshot = <Object?>['dictation-scoring-content-v1', id];
  for (final sentence in sentences) {
    final start = sentence.timeStart;
    final end = sentence.timeEnd;
    if (sentence.sentenceNumber <= 0 ||
        !numbers.add(sentence.sentenceNumber) ||
        sentence.targetText.trim().isEmpty ||
        (start != null && (!start.isFinite || start < 0)) ||
        (end != null && (!end.isFinite || end < 0)) ||
        (start != null && end != null && end < start)) {
      return null;
    }
    final raw = sentence.audioUrl?.trim();
    String? publicObject;
    if (raw != null && raw.isNotEmpty) {
      final uri = Uri.tryParse(raw);
      if (uri == null ||
          uri.scheme != 'https' ||
          !uri.host.endsWith('.supabase.co') ||
          uri.port != 443 ||
          uri.userInfo.isNotEmpty ||
          uri.hasQuery ||
          uri.hasFragment ||
          !uri.path.startsWith('/storage/v1/object/public/') ||
          uri.pathSegments.length < 6 ||
          uri.pathSegments.any((segment) =>
              segment.isEmpty || segment == '.' || segment == '..')) {
        return null;
      }
      publicObject = uri.toString();
    }
    snapshot.add([
      sentence.sentenceNumber,
      sentence.targetText,
      publicObject,
      start,
      end,
    ]);
  }
  return sha256.convert(utf8.encode(jsonEncode(snapshot))).toString();
}

/// A completed, original Dictation practice receipt. Counts exact sentences
/// among explicitly checked first responses, and mean word match separately.
/// Unchecked sentences are coverage only, never invented wrong/zero attempts.
class DictationPracticeScore {
  DictationPracticeScore({
    required this.attemptId,
    required this.exerciseId,
    required this.exactCount,
    required this.checkedCount,
    required this.totalCount,
    required this.wordMatchRatio,
    required DateTime completedAt,
    this.contentFingerprint,
  }) : completedAt = completedAt.toUtc() {
    if (attemptId.trim().isEmpty ||
        exerciseId.trim().isEmpty ||
        checkedCount <= 0 ||
        checkedCount > totalCount ||
        exactCount < 0 ||
        exactCount > checkedCount ||
        !wordMatchRatio.isFinite ||
        wordMatchRatio < 0 ||
        wordMatchRatio > 1 ||
        (contentFingerprint != null && !_validFingerprint(contentFingerprint))) {
      throw const FormatException('Invalid Dictation practice receipt');
    }
  }

  /// Only the first checked responses from the completed session are
  /// evidence. Returns no receipt if the user finished without any checks.
  static DictationPracticeScore? fromEvidence(
      DictationExercise exercise, DictationPracticeEvidence evidence) {
    final mean = evidence.average(exercise.sentences);
    if (evidence.checkedCount == 0) return null;
    var validChecks = 0;
    for (var i = 0; i < exercise.sentences.length; i++) {
      if (evidence.answerAt(i) != null) validChecks++;
    }
    if (validChecks != evidence.checkedCount || mean == null) {
      throw const FormatException('Invalid Dictation first-check evidence');
    }
    final rng = Random.secure();
    final id = List.generate(16, (_) => rng.nextInt(256))
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return DictationPracticeScore(
      attemptId: id,
      exerciseId: exercise.id,
      exactCount: evidence.exactCount(exercise.sentences),
      checkedCount: evidence.checkedCount,
      totalCount: exercise.sentences.length,
      wordMatchRatio: mean,
      completedAt: DateTime.now(),
      contentFingerprint: dictationExerciseFingerprint(exercise),
    );
  }

  final String attemptId, exerciseId;
  final int exactCount, checkedCount, totalCount;
  final double wordMatchRatio;
  final DateTime completedAt;
  // Legacy and unidentifiable content remains history, never an exact match.
  final String? contentFingerprint;
  bool get hasExactExercise => contentFingerprint != null;

  static bool _validFingerprint(Object? value) =>
      value is String &&
      value.length == 64 &&
      RegExp(r'^[a-f0-9]{64}$').hasMatch(value);

  /// Local content parity only; current publication/access is a separate gate.
  bool matchesExercise(DictationExercise exercise) =>
      hasExactExercise &&
      exercise.id == exerciseId &&
      exercise.sentences.length == totalCount &&
      dictationExerciseFingerprint(exercise) == contentFingerprint;

  int get wordMatchPercent => (wordMatchRatio * 100).toInt();

  Map<String, Object> toJson() => {
        'attemptId': attemptId,
        'exerciseId': exerciseId,
        'exactCount': exactCount,
        'checkedCount': checkedCount,
        'totalCount': totalCount,
        'wordMatchRatio': wordMatchRatio,
        'completedAt': completedAt.toIso8601String(),
        'origin': 'local_first_check_v1',
        if (hasExactExercise) 'contentFingerprint': contentFingerprint!,
      };

  factory DictationPracticeScore.fromJson(Object? raw) {
    if (raw is! Map ||
        (raw.length != 8 && raw.length != 9) ||
        (raw.length == 9 && !_validFingerprint(raw['contentFingerprint'])) ||
        raw['attemptId'] is! String ||
        raw['exerciseId'] is! String ||
        raw['exactCount'] is! int ||
        raw['checkedCount'] is! int ||
        raw['totalCount'] is! int ||
        raw['wordMatchRatio'] is! num ||
        raw['completedAt'] is! String ||
        DateTime.tryParse(raw['completedAt'] as String) == null ||
        raw['origin'] != 'local_first_check_v1') {
      throw const FormatException('Invalid Dictation practice receipt');
    }
    return DictationPracticeScore(
      attemptId: raw['attemptId'] as String,
      exerciseId: raw['exerciseId'] as String,
      exactCount: raw['exactCount'] as int,
      checkedCount: raw['checkedCount'] as int,
      totalCount: raw['totalCount'] as int,
      wordMatchRatio: (raw['wordMatchRatio'] as num).toDouble(),
      completedAt: DateTime.parse(raw['completedAt'] as String),
      contentFingerprint: raw['contentFingerprint'] as String?,
    );
  }
}

/// Device-local bounded history, scoped to the account and lease generation.
/// No listening test result, band, learner response text or audio is saved.
class DictationScoreRepository {
  DictationScoreRepository({UserScopedStorage? storage})
      : _storage = storage ?? UserScopedStorage();

  final UserScopedStorage _storage;
  static const key = 'dictation-first-check-score-receipts:v1';
  static const historyLimit = 20;

  Future<void> record(DictationPracticeScore score) {
    _storage.lease.validate(writing: true);
    return _storage.run(() async {
      final prefs = await _storage.open();
      final scores = _decode(prefs.getString(key));
      final matches =
          scores.where((entry) => entry.attemptId == score.attemptId);
      if (matches.isNotEmpty) {
        final prior = matches.single;
        if (prior.exerciseId != score.exerciseId ||
            prior.exactCount != score.exactCount ||
            prior.checkedCount != score.checkedCount ||
            prior.totalCount != score.totalCount ||
            prior.wordMatchRatio != score.wordMatchRatio ||
            prior.completedAt != score.completedAt ||
            prior.contentFingerprint != score.contentFingerprint) {
          throw const FormatException('Conflicting Dictation score receipt');
        }
        return;
      }
      scores.add(score);
      _sort(scores);
      await prefs.setString(
        key,
        jsonEncode(scores.take(historyLimit).map((row) => row.toJson()).toList()),
      );
    });
  }

  Future<List<DictationPracticeScore>> readHistory() async {
    _storage.lease.validate();
    if (_storage.lease.owner == null) return const [];
    return _storage.run(() async {
      final prefs = await _storage.open();
      return List.unmodifiable(_decode(prefs.getString(key)));
    });
  }

  static List<DictationPracticeScore> _decode(String? raw) {
    if (raw == null) return [];
    final decoded = jsonDecode(raw);
    if (decoded is! List || decoded.length > historyLimit) {
      throw const FormatException('Invalid Dictation score history');
    }
    final ids = <String>{};
    final scores = <DictationPracticeScore>[];
    for (final row in decoded) {
      final score = DictationPracticeScore.fromJson(row);
      if (!ids.add(score.attemptId)) {
        throw const FormatException('Duplicate Dictation score receipt');
      }
      scores.add(score);
    }
    _sort(scores);
    return scores;
  }

  static void _sort(List<DictationPracticeScore> scores) {
    scores.sort((a, b) {
      final date = b.completedAt.compareTo(a.completedAt);
      return date != 0 ? date : b.attemptId.compareTo(a.attemptId);
    });
  }
}
