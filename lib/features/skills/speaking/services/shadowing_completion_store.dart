import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/storage/user_scope.dart';
import '../../../../core/storage/user_scoped_storage.dart';
import '../data/speaking_shadowing_data.dart';
import '../data/studydeck_shadowing_audio_data.dart';
import '../models/speaking_shadowing_model.dart';

/// Local, explicit recording-session completion of a canonical Shadowing
/// sentence. No clip path, bytes, transcript, self-review or quality score.
class ShadowingCompletionReceipt {
  const ShadowingCompletionReceipt._(
      this.sourceRelease, this.exerciseId, this.sentenceId, this.confirmedAtUtc);
  final String sourceRelease, exerciseId, sentenceId;
  final DateTime confirmedAtUtc;

  String get _key => jsonEncode([sourceRelease, exerciseId, sentenceId]);
  Map<String, dynamic> _json() => {
        'sourceRelease': sourceRelease,
        'exerciseId': exerciseId,
        'sentenceId': sentenceId,
        'confirmedAtUtc': confirmedAtUtc.toIso8601String(),
      };

  static ShadowingCompletionReceipt _parse(Object? value) {
    if (value is! Map<String, dynamic> ||
        !_exact(value, {'sourceRelease', 'exerciseId', 'sentenceId', 'confirmedAtUtc'}) ||
        value['sourceRelease'] is! String ||
        value['exerciseId'] is! String ||
        value['sentenceId'] is! String ||
        value['confirmedAtUtc'] is! String) {
      throw const FormatException('Invalid Shadowing completion receipt');
    }
    final release = value['sourceRelease'] as String;
    final exercise = value['exerciseId'] as String;
    final sentence = value['sentenceId'] as String;
    final timestamp = value['confirmedAtUtc'] as String;
    final date = DateTime.tryParse(timestamp);
    if (!_validRelease(release) ||
        !_id.hasMatch(exercise) || !_id.hasMatch(sentence) ||
        date == null || !date.isUtc || date.toIso8601String() != timestamp) {
      throw const FormatException('Invalid Shadowing completion receipt');
    }
    return ShadowingCompletionReceipt._(release, exercise, sentence, date);
  }
}

const _source = 'studydeck.speaking.shadowing.local.v1';
const _authoredSource = 'studydeck.speaking.shadowing.authored_us.v1';
const _currentSource = 'studydeck.speaking.shadowing.current.v2';
final _hash = RegExp(r'^[a-f0-9]{64}$');
final _id = RegExp(r'^shd_[a-z0-9_]{1,100}
bool _exact(Map<String, dynamic> value, Set<String> keys) =>
    value.length == keys.length && keys.every(value.containsKey);

/// Match the exact local authored/playable sentence list, including source
/// text and stress markers. Only the digest of public material is retained.
String? _releaseFor(ShadowingExercise exercise, Set<String> recordedIds) {
  final authored = StudyDeckShadowingAudioData.isBundledExercise(exercise.id);
  final all = authored
      ? StudyDeckShadowingAudioData.exercises
      : SpeakingShadowingData.allExercises;
  final namespace = authored ? _authoredSource : _source;
  if (all.isEmpty || all.map((item) => item.id).toSet().length != all.length) {
    return null;
  }
  final seen = <String>{};
  final projection = <List<Object>>[];
  ShadowingExercise? known;
  for (final item in all) {
    if (!_id.hasMatch(item.id) || item.sentences.isEmpty) return null;
    if (item.id == exercise.id) known = item;
    for (final sentence in item.sentences) {
      if (!_id.hasMatch(sentence.id) || !seen.add(sentence.id) ||
          sentence.englishText.trim().isEmpty) {
        return null;
      }
      if (authored && (StudyDeckShadowingAudioData.assetFor(item, sentence) == null ||
          !_hash.hasMatch(StudyDeckShadowingAudioData.audioSha256[sentence.id] ?? ''))) {
        return null;
      }
      projection.add([
        item.id, sentence.id, sentence.englishText, sentence.stressWords,
        sentence.audioUrl ?? '',
        if (authored) StudyDeckShadowingAudioData.audioSha256[sentence.id]!,
      ]);
    }
  }
  if (known == null || exercise.sentences.length != known.sentences.length) {
    return null;
  }
  for (var i = 0; i < known.sentences.length; i++) {
    final shown = exercise.sentences[i];
    final canonical = known.sentences[i];
    if (shown.id != canonical.id || shown.englishText != canonical.englishText ||
        shown.audioUrl != canonical.audioUrl ||
        !listEquals(shown.stressWords, canonical.stressWords)) {
      return null;
    }
  }
  if (recordedIds.isEmpty ||
      !known.sentences.map((sentence) => sentence.id).toSet().containsAll(recordedIds)) {
    return null;
  }
  projection.sort((a, b) {
    final group = (a[0] as String).compareTo(b[0] as String);
    return group != 0 ? group : (a[1] as String).compareTo(b[1] as String);
  });
  return '$namespace@${sha256.convert(utf8.encode(jsonEncode(projection)))}';
}

class ShadowingCompletionCoverage {
  const ShadowingCompletionCoverage(this.sourceRelease, this.completed, this.total);
  final String sourceRelease;
  final int completed, total;
}

class ShadowingCompletionStore {
  ShadowingCompletionStore({UserScope? scope, UserLease? expectedLease})
      : _expected = expectedLease,
        _storage = UserScopedStorage(scope: expectedLease?.scope ?? scope);

  static const storageKey = 'speaking.shadowing_completion_receipts.v1';
  static const _maxReceipts = 1024;
  final UserLease? _expected;
  final UserScopedStorage _storage;

  void _validate({bool writing = false}) {
    final expected = _expected;
    if (expected != null) {
      expected.validate(writing: writing);
      if (expected.owner != _storage.lease.owner ||
          expected.generation != _storage.lease.generation ||
          !identical(expected.scope, _storage.lease.scope)) {
        throw const UserScopeException();
      }
    }
    _storage.lease.validate(writing: writing);
  }

  static List<ShadowingCompletionReceipt> _decode(String? raw) {
    if (raw == null) return [];
    if (raw.length > 500000) {
      throw const FormatException('Invalid Shadowing completion store');
    }
    try {
      final value = jsonDecode(raw);
      if (value is! Map<String, dynamic> ||
          !_exact(value, {'version', 'receipts'}) ||
          value['version'] != 1 || value['receipts'] is! List ||
          (value['receipts'] as List).length > _maxReceipts) {
        throw const FormatException('Invalid Shadowing completion store');
      }
      final result = <ShadowingCompletionReceipt>[];
      final seen = <String>{};
      for (final item in value['receipts'] as List) {
        final receipt = ShadowingCompletionReceipt._parse(item);
        if (!seen.add(receipt._key)) {
          throw const FormatException('Duplicate Shadowing completion');
        }
        result.add(receipt);
      }
      return result;
    } catch (_) {
      throw const FormatException('Invalid Shadowing completion store');
    }
  }

  Future<List<ShadowingCompletionReceipt>> read() async {
    _validate();
    if (_storage.lease.owner == null) return const [];
    final result = await _storage.run(() async {
      _validate();
      return _decode((await _storage.open()).getString(storageKey));
    });
    _validate();
    return List.unmodifiable(result);
  }

  Future<int> readCompletedSentenceCount() async => (await read()).length;

  /// Verified projection of two independent immutable source cohorts.
  /// Adding the authored audio bundle never changes the legacy digest;
  /// any stale/malformed or non-current identity remains count-only.
  Future<({String release, Map<String, ShadowingCompletionCoverage> exercises})?>
      _verifiedProjection() async {
    _validate();
    if (kIsWeb || _storage.lease.owner == null) return null;
    final receipts = await read();
    const groups = [
      SpeakingShadowingData.allExercises,
      StudyDeckShadowingAudioData.exercises,
    ];
    final releases = <String>[];
    final releaseByExercise = <String, String>{};
    final keys = <String>{};
    for (final group in groups) {
      if (group.isEmpty || group.first.sentences.isEmpty) return null;
      final release = _releaseFor(group.first, {group.first.sentences.first.id});
      if (release == null) return null;
      releases.add(release);
      for (final exercise in group) {
        if (releaseByExercise.containsKey(exercise.id)) return null;
        releaseByExercise[exercise.id] = release;
        for (final sentence in exercise.sentences) {
          final key = jsonEncode([release, exercise.id, sentence.id]);
          if (!keys.add(key)) return null;
        }
      }
    }
    if (keys.isEmpty || receipts.any((receipt) => !keys.contains(receipt._key))) {
      return null;
    }
    final confirmed = receipts.map((receipt) => receipt._key).toSet();
    final result = <String, ShadowingCompletionCoverage>{};
    for (final group in groups) {
      for (final exercise in group) {
        final release = releaseByExercise[exercise.id]!;
        result[exercise.id] = ShadowingCompletionCoverage(
          release,
          exercise.sentences.where((sentence) => confirmed.contains(
              jsonEncode([release, exercise.id, sentence.id]))).length,
          exercise.sentences.length,
        );
      }
    }
    _validate();
    // Only this read projection uses the combined identity. Persisted receipts
    // always retain the individual, immutable source-release identity.
    final combined = '$_currentSource@${sha256.convert(utf8.encode(jsonEncode(releases)))}';
    return (release: combined, exercises: Map.unmodifiable(result));
  }

  Future<ShadowingCompletionCoverage?> readVerifiedCurrentCoverage() async {
    final projection = await _verifiedProjection();
    if (projection == null) return null;
    final items = projection.exercises.values;
    _validate();
    return ShadowingCompletionCoverage(
      projection.release,
      items.fold(0, (sum, item) => sum + item.completed),
      items.fold(0, (sum, item) => sum + item.total),
    );
  }

  Future<Map<String, ShadowingCompletionCoverage>?> readVerifiedExerciseCoverage() async {
    final projection = await _verifiedProjection();
    _validate();
    return projection?.exercises;
  }

  /// Call ONLY after the learner explicitly finishes the practice session
  /// and the screen has a playable, decoder-validated recording per supplied
  /// sentence. This counts confirmation, not acoustic or pronunciation skill.
  /// Returns number of these requested sentences already/newly stored.
  Future<int> recordExercise({
    required ShadowingExercise exercise,
    required Set<String> recordedSentenceIds,
    required DateTime confirmedAt,
  }) async {
    _validate();
    if (_storage.lease.owner == null || recordedSentenceIds.isEmpty) return 0;
    final ids = Set<String>.unmodifiable(recordedSentenceIds);
    final release = _releaseFor(exercise, ids);
    if (release == null) return 0;
    final sorted = ids.toList()..sort();
    final receipts = [
      for (final id in sorted)
        ShadowingCompletionReceipt._(
            release, exercise.id, id, confirmedAt.toUtc()),
    ];
    _validate(writing: true);
    final storedCount = await _storage.run(() async {
      _validate(writing: true);
      final prefs = await _storage.open();
      final existing = _decode(prefs.getString(storageKey));
      final keys = existing.map((item) => item._key).toSet();
      final newRows = receipts.where((item) => !keys.contains(item._key)).toList();
      if (newRows.isNotEmpty) {
        if (existing.length + newRows.length > _maxReceipts) {
          throw StateError('Shadowing completion receipt limit reached');
        }
        await prefs.setString(storageKey, jsonEncode({
          'version': 1,
          'receipts': [...existing, ...newRows].map((item) => item._json()).toList(),
        }));
      }
      _validate(writing: true);
      return receipts.length;
    });
    _validate(writing: true);
    return storedCount;
  }
}
);
bool _validRelease(String release) => [_source, _authoredSource].any((source) =>
    release.startsWith('$source@') &&
    _hash.hasMatch(release.substring(source.length + 1)));
bool _exact(Map<String, dynamic> value, Set<String> keys) =>
    value.length == keys.length && keys.every(value.containsKey);

/// Match the exact local authored/playable sentence list, including source
/// text and stress markers. Only the digest of public material is retained.
String? _releaseFor(ShadowingExercise exercise, Set<String> recordedIds) {
  const all = SpeakingShadowingData.allExercises;
  if (all.isEmpty || all.map((item) => item.id).toSet().length != all.length) {
    return null;
  }
  final seen = <String>{};
  final projection = <List<Object>>[];
  ShadowingExercise? known;
  for (final item in all) {
    if (!_id.hasMatch(item.id) || item.sentences.isEmpty) return null;
    if (item.id == exercise.id) known = item;
    for (final sentence in item.sentences) {
      if (!_id.hasMatch(sentence.id) || !seen.add(sentence.id) ||
          sentence.englishText.trim().isEmpty) {
        return null;
      }
      projection.add([
        item.id, sentence.id, sentence.englishText, sentence.stressWords,
        sentence.audioUrl ?? '',
      ]);
    }
  }
  if (known == null || exercise.sentences.length != known.sentences.length) {
    return null;
  }
  for (var i = 0; i < known.sentences.length; i++) {
    final shown = exercise.sentences[i];
    final canonical = known.sentences[i];
    if (shown.id != canonical.id || shown.englishText != canonical.englishText ||
        shown.audioUrl != canonical.audioUrl ||
        !listEquals(shown.stressWords, canonical.stressWords)) {
      return null;
    }
  }
  if (recordedIds.isEmpty ||
      !known.sentences.map((sentence) => sentence.id).toSet().containsAll(recordedIds)) {
    return null;
  }
  projection.sort((a, b) {
    final group = (a[0] as String).compareTo(b[0] as String);
    return group != 0 ? group : (a[1] as String).compareTo(b[1] as String);
  });
  return '$_source@${sha256.convert(utf8.encode(jsonEncode(projection)))}';
}

class ShadowingCompletionCoverage {
  const ShadowingCompletionCoverage(this.sourceRelease, this.completed, this.total);
  final String sourceRelease;
  final int completed, total;
}

class ShadowingCompletionStore {
  ShadowingCompletionStore({UserScope? scope, UserLease? expectedLease})
      : _expected = expectedLease,
        _storage = UserScopedStorage(scope: expectedLease?.scope ?? scope);

  static const storageKey = 'speaking.shadowing_completion_receipts.v1';
  static const _maxReceipts = 1024;
  final UserLease? _expected;
  final UserScopedStorage _storage;

  void _validate({bool writing = false}) {
    final expected = _expected;
    if (expected != null) {
      expected.validate(writing: writing);
      if (expected.owner != _storage.lease.owner ||
          expected.generation != _storage.lease.generation ||
          !identical(expected.scope, _storage.lease.scope)) {
        throw const UserScopeException();
      }
    }
    _storage.lease.validate(writing: writing);
  }

  static List<ShadowingCompletionReceipt> _decode(String? raw) {
    if (raw == null) return [];
    if (raw.length > 500000) {
      throw const FormatException('Invalid Shadowing completion store');
    }
    try {
      final value = jsonDecode(raw);
      if (value is! Map<String, dynamic> ||
          !_exact(value, {'version', 'receipts'}) ||
          value['version'] != 1 || value['receipts'] is! List ||
          (value['receipts'] as List).length > _maxReceipts) {
        throw const FormatException('Invalid Shadowing completion store');
      }
      final result = <ShadowingCompletionReceipt>[];
      final seen = <String>{};
      for (final item in value['receipts'] as List) {
        final receipt = ShadowingCompletionReceipt._parse(item);
        if (!seen.add(receipt._key)) {
          throw const FormatException('Duplicate Shadowing completion');
        }
        result.add(receipt);
      }
      return result;
    } catch (_) {
      throw const FormatException('Invalid Shadowing completion store');
    }
  }

  Future<List<ShadowingCompletionReceipt>> read() async {
    _validate();
    if (_storage.lease.owner == null) return const [];
    final result = await _storage.run(() async {
      _validate();
      return _decode((await _storage.open()).getString(storageKey));
    });
    _validate();
    return List.unmodifiable(result);
  }

  Future<int> readCompletedSentenceCount() async => (await read()).length;

  /// Measured only against the exact current, static playable source. A
  /// historical source mismatch remains count-only, not false current zero.
  Future<ShadowingCompletionCoverage?> readVerifiedCurrentCoverage() async {
    _validate();
    if (kIsWeb || _storage.lease.owner == null) return null;
    final receipts = await read();
    const source = SpeakingShadowingData.allExercises;
    if (source.isEmpty || source.first.sentences.isEmpty) return null;
    final release = _releaseFor(source.first, {source.first.sentences.first.id});
    if (release == null) return null;
    final currentKeys = {
      for (final exercise in source)
        for (final sentence in exercise.sentences)
          jsonEncode([release, exercise.id, sentence.id]),
    };
    if (currentKeys.isEmpty || receipts.any((receipt) =>
        receipt.sourceRelease != release || !currentKeys.contains(receipt._key))) {
      return null;
    }
    _validate();
    return ShadowingCompletionCoverage(release, receipts.length, currentKeys.length);
  }

  /// Per-exercise projection against the same exact static release, with
  /// one strict owner read. Web listening-only and mismatching history are
  /// untracked rather than falsely showing a zero recording completion.
  Future<Map<String, ShadowingCompletionCoverage>?> readVerifiedExerciseCoverage() async {
    _validate();
    if (kIsWeb || _storage.lease.owner == null) return null;
    final receipts = await read();
    const source = SpeakingShadowingData.allExercises;
    if (source.isEmpty || source.first.sentences.isEmpty) return null;
    final release = _releaseFor(source.first, {source.first.sentences.first.id});
    if (release == null) return null;
    final keys = {
      for (final exercise in source)
        for (final sentence in exercise.sentences)
          jsonEncode([release, exercise.id, sentence.id]),
    };
    if (keys.isEmpty || receipts.any((receipt) =>
        receipt.sourceRelease != release || !keys.contains(receipt._key))) {
      return null;
    }
    final confirmed = receipts.map((receipt) => receipt._key).toSet();
    final result = {
      for (final exercise in source)
        exercise.id: ShadowingCompletionCoverage(
          release,
          exercise.sentences.where((sentence) => confirmed.contains(
              jsonEncode([release, exercise.id, sentence.id]))).length,
          exercise.sentences.length,
        ),
    };
    _validate();
    return Map.unmodifiable(result);
  }

  /// Call ONLY after the learner explicitly finishes the practice session
  /// and the screen has a playable, decoder-validated recording per supplied
  /// sentence. This counts confirmation, not acoustic or pronunciation skill.
  /// Returns number of these requested sentences already/newly stored.
  Future<int> recordExercise({
    required ShadowingExercise exercise,
    required Set<String> recordedSentenceIds,
    required DateTime confirmedAt,
  }) async {
    _validate();
    if (_storage.lease.owner == null || recordedSentenceIds.isEmpty) return 0;
    final ids = Set<String>.unmodifiable(recordedSentenceIds);
    final release = _releaseFor(exercise, ids);
    if (release == null) return 0;
    final sorted = ids.toList()..sort();
    final receipts = [
      for (final id in sorted)
        ShadowingCompletionReceipt._(
            release, exercise.id, id, confirmedAt.toUtc()),
    ];
    _validate(writing: true);
    final storedCount = await _storage.run(() async {
      _validate(writing: true);
      final prefs = await _storage.open();
      final existing = _decode(prefs.getString(storageKey));
      final keys = existing.map((item) => item._key).toSet();
      final newRows = receipts.where((item) => !keys.contains(item._key)).toList();
      if (newRows.isNotEmpty) {
        if (existing.length + newRows.length > _maxReceipts) {
          throw StateError('Shadowing completion receipt limit reached');
        }
        await prefs.setString(storageKey, jsonEncode({
          'version': 1,
          'receipts': [...existing, ...newRows].map((item) => item._json()).toList(),
        }));
      }
      _validate(writing: true);
      return receipts.length;
    });
    _validate(writing: true);
    return storedCount;
  }
}
