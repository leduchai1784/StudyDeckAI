import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../core/storage/user_scoped_storage.dart';
import '../core/storage/user_scope.dart';
import '../features/skills/listening/models/dictation_model.dart';
import '../features/skills/listening/models/dictation_practice_evidence.dart';
import 'listening_service.dart';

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

/// A local, modality-specific companion to an already saved first-check
/// score. It retains exact current text source and checked row identities,
/// not a recording, acoustic result, band, source text or learner response.
class DictationSystemTtsReceipt {
  DictationSystemTtsReceipt._({
    required this.attemptId,
    required this.exerciseId,
    required this.sourceFingerprint,
    required List<int> checkedRowIds,
    required this.totalCount,
    required DateTime completedAt,
  })  : checkedRowIds = List.unmodifiable(checkedRowIds),
        completedAt = completedAt.toUtc() {
    if (attemptId.isEmpty || attemptId != attemptId.trim() ||
        exerciseId.isEmpty || exerciseId != exerciseId.trim() ||
        !DictationPracticeScore._validFingerprint(sourceFingerprint) ||
        checkedRowIds.isEmpty || checkedRowIds.length > totalCount ||
        totalCount > 500 || checkedRowIds.toSet().length != checkedRowIds.length ||
        checkedRowIds.any((id) => id < 1 || id > 9007199254740991)) {
      throw const FormatException('Invalid Dictation system TTS companion');
    }
  }

  final String attemptId, exerciseId, sourceFingerprint;
  final List<int> checkedRowIds;
  final int totalCount;
  final DateTime completedAt;

  bool matchesSource(DictationTextSnapshot snapshot) {
    if (!snapshot.lease.isCurrent || snapshot.lease.owner == null ||
        snapshot.exerciseId != exerciseId ||
        snapshot.fingerprint != sourceFingerprint ||
        snapshot.rowIds.length != totalCount) {
      return false;
    }
    var previous = -1;
    for (final id in checkedRowIds) {
      final position = snapshot.rowIds.indexOf(id);
      if (position <= previous) return false;
      previous = position;
    }
    return true;
  }

  bool _matchesScore(DictationPracticeScore score) =>
      attemptId == score.attemptId &&
      exerciseId == score.exerciseId &&
      checkedRowIds.length == score.checkedCount &&
      totalCount == score.totalCount &&
      completedAt == score.completedAt;

  Map<String, Object> _toJson() => {
        'origin': 'local_system_tts_first_check_v1',
        'attemptId': attemptId,
        'exerciseId': exerciseId,
        'sourceFingerprint': sourceFingerprint,
        'checkedRowIds': checkedRowIds,
        'totalCount': totalCount,
        'completedAt': completedAt.toIso8601String(),
      };

  factory DictationSystemTtsReceipt._fromJson(Object? raw) {
    if (raw is! Map ||
        raw.length != 7 ||
        raw['origin'] != 'local_system_tts_first_check_v1' ||
        raw['attemptId'] is! String ||
        raw['exerciseId'] is! String ||
        raw['sourceFingerprint'] is! String ||
        raw['checkedRowIds'] is! List ||
        (raw['checkedRowIds'] as List).any((id) => id is! int) ||
        raw['totalCount'] is! int ||
        raw['completedAt'] is! String ||
        DateTime.tryParse(raw['completedAt'] as String) == null) {
      throw const FormatException('Invalid Dictation system TTS companion');
    }
    return DictationSystemTtsReceipt._(
      attemptId: raw['attemptId'] as String,
      exerciseId: raw['exerciseId'] as String,
      sourceFingerprint: raw['sourceFingerprint'] as String,
      checkedRowIds: List<int>.from(raw['checkedRowIds'] as List),
      totalCount: raw['totalCount'] as int,
      completedAt: DateTime.parse(raw['completedAt'] as String),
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
  static const systemTtsEvidenceKey = 'dictation-system-tts-evidence:v1';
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

  /// Optional companion, recorded only after the independent ordinary score
  /// has been saved. The two preferences writes are intentionally not claimed
  /// to be atomic: failure leaves V1 intact, and retry uses the identical ID.
  /// Ineligible/mixed/legacy evidence returns false and never creates a row.
  Future<bool> recordSystemTtsEvidence(
      DictationPracticeScore score,
      DictationExercise exercise,
      DictationPracticeEvidence evidence,
      DictationTextSnapshot snapshot) async {
    final lease = _storage.lease;
    lease.validate(writing: true);
    snapshot.lease.validate(writing: true);
    if (!identical(lease.scope, snapshot.lease.scope) ||
        lease.owner != snapshot.lease.owner ||
        lease.generation != snapshot.lease.generation) {
      throw const UserScopeException();
    }
    final verified = evidence.verifiedSystemTtsFirstCheckIndices;
    if (verified == null ||
        !snapshot.matchesExercise(exercise) ||
        exercise.id != score.exerciseId ||
        score.totalCount != exercise.sentences.length ||
        score.checkedCount != evidence.checkedCount ||
        score.checkedCount != verified.length ||
        verified.any((index) => index < 0 || index >= snapshot.rowIds.length) ||
        score.exactCount != evidence.exactCount(exercise.sentences) ||
        score.wordMatchRatio != evidence.average(exercise.sentences) ||
        score.contentFingerprint != dictationExerciseFingerprint(exercise)) {
      return false;
    }
    final indices = verified.toList()..sort();
    final companion = DictationSystemTtsReceipt._(
      attemptId: score.attemptId,
      exerciseId: score.exerciseId,
      sourceFingerprint: snapshot.fingerprint,
      checkedRowIds: [for (final index in indices) snapshot.rowIds[index]],
      totalCount: score.totalCount,
      completedAt: score.completedAt,
    );
    return _storage.run(() async {
      snapshot.lease.validate(writing: true);
      final prefs = await _storage.open();
      final scores = _decode(prefs.getString(key));
      final retained = {for (final row in scores) row.attemptId: row};
      final base = retained[score.attemptId];
      if (base == null ||
          jsonEncode(base.toJson()) != jsonEncode(score.toJson())) {
        throw const FormatException('Original Dictation score not saved.');
      }
      final companions = _pairedSystemTts(
          _decodeSystemTts(prefs.getString(systemTtsEvidenceKey)), retained);
      final previous = companions.where((row) => row.attemptId == companion.attemptId);
      if (previous.isNotEmpty) {
        if (jsonEncode(previous.single._toJson()) != jsonEncode(companion._toJson())) {
          throw const FormatException('Conflicting Dictation system TTS companion');
        }
        return true;
      }
      final byAttempt = {
        for (final row in companions) row.attemptId: row,
        companion.attemptId: companion,
      };
      // Keep the same bounded V1 retention/order. Old orphan companions are
      // omitted only when writing a new valid companion, never alter V1.
      final ordered = [
        for (final row in scores)
          if (byAttempt.containsKey(row.attemptId)) byAttempt[row.attemptId]!,
      ];
      snapshot.lease.validate(writing: true);
      await prefs.setString(systemTtsEvidenceKey,
          jsonEncode(ordered.map((row) => row._toJson()).toList()));
      return true;
    });
  }

  /// Local historical companion rows, paired to retained V1 scores only.
  /// A caller must separately obtain a fresh source and matchesSource before
  /// treating any row as exact current text evidence. No recommendation gate
  /// or real-device/audio claim is provided here.
  Future<List<DictationSystemTtsReceipt>> readSystemTtsHistory() async {
    _storage.lease.validate();
    if (_storage.lease.owner == null) return const [];
    return _storage.run(() async {
      final prefs = await _storage.open();
      final scores = _decode(prefs.getString(key));
      final retained = {for (final row in scores) row.attemptId: row};
      return List.unmodifiable(_pairedSystemTts(
          _decodeSystemTts(prefs.getString(systemTtsEvidenceKey)), retained));
    });
  }

  /// Read both histories from the same current owner envelope. A later
  /// ordinary (unpaired) receipt can supersede older TTS evidence.
  Future<({
    List<DictationPracticeScore> scores,
    List<DictationSystemTtsReceipt> companions,
  })> readRecommendationHistory(UserLease lease) async {
    _storage.lease.validate(writing: true);
    lease.validate(writing: true);
    if (!identical(_storage.lease.scope, lease.scope) ||
        _storage.lease.owner != lease.owner ||
        _storage.lease.generation != lease.generation) {
      throw const UserScopeException();
    }
    if (_storage.lease.owner == null) {
      return (scores: const <DictationPracticeScore>[],
          companions: const <DictationSystemTtsReceipt>[]);
    }
    return _storage.run(() async {
      final prefs = await _storage.open();
      final scores = _decode(prefs.getString(key));
      final retained = {for (final row in scores) row.attemptId: row};
      final companions = _pairedSystemTts(
          _decodeSystemTts(prefs.getString(systemTtsEvidenceKey)), retained);
      return (scores: List<DictationPracticeScore>.unmodifiable(scores),
          companions: List<DictationSystemTtsReceipt>.unmodifiable(companions));
    });
  }

  static List<DictationSystemTtsReceipt> _decodeSystemTts(String? raw) {
    if (raw == null) return [];
    final decoded = jsonDecode(raw);
    if (decoded is! List || decoded.length > historyLimit) {
      throw const FormatException('Invalid Dictation system TTS history');
    }
    final seen = <String>{};
    final rows = <DictationSystemTtsReceipt>[];
    for (final item in decoded) {
      final row = DictationSystemTtsReceipt._fromJson(item);
      if (!seen.add(row.attemptId)) {
        throw const FormatException('Duplicate Dictation system TTS companion');
      }
      rows.add(row);
    }
    return rows;
  }

  static List<DictationSystemTtsReceipt> _pairedSystemTts(
      List<DictationSystemTtsReceipt> rows,
      Map<String, DictationPracticeScore> retained) {
    final byAttempt = <String, DictationSystemTtsReceipt>{};
    for (final row in rows) {
      final base = retained[row.attemptId];
      if (base == null) continue; // An evicted V1 score cannot supply evidence.
      if (!row._matchesScore(base)) {
        throw const FormatException('Mismatched Dictation companion score');
      }
      byAttempt[row.attemptId] = row;
    }
    return [
      for (final id in retained.keys)
        if (byAttempt.containsKey(id)) byAttempt[id]!,
    ];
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
