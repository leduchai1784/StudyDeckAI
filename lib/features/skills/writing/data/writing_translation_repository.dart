import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../../../../core/storage/user_scoped_storage.dart';
import '../models/writing_translation_model.dart';
import '../../../../services/cloud_learning_catalog.dart';
import 'writing_catalog_repository.dart';

class WritingTranslationRepository {
  final UserScopedStorage _storage = UserScopedStorage();
  // Capture the current user lease for each screen/action, as before Cloud reads.
  static WritingTranslationRepository get instance =>
      WritingTranslationRepository();
  WritingTranslationRepository(
      {WritingCatalogRepository? catalog, bool? useCloud})
      : _catalog = catalog ?? WritingCatalogRepository.instance,
        _useCloud = useCloud ?? CloudLearningCatalog.enabled;
  final WritingCatalogRepository _catalog;
  final bool _useCloud;

  // Only the explicit fixture mode reads source files through a test loader.
  // The normal Cloud-backed catalog never invokes it, even on failure.
  @visibleForTesting
  static Future<String> Function(int step)? fixtureLoaderForTesting;

  final Map<int, List<WritingTranslationExercise>> _cache = {};

  Future<List<WritingTranslationExercise>> getExercisesByStep(int step) async {
    if (step < 1 || step > 5) throw ArgumentError.value(step, 'step');
    if (_cache.containsKey(step)) {
      return _cache[step]!;
    }

    if (_useCloud) {
      final rows = await _catalog.load('writing_translation');
      return _cache[step] = rows
          .map((row) => WritingTranslationExercise.fromJson(row))
          .where((exercise) => exercise.step == step)
          .toList()
        ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
    }

    final load = fixtureLoaderForTesting;
    if (load == null) {
      throw const FormatException('Writing translation fixture unavailable');
    }
    final dynamic raw = jsonDecode(await load(step));
    if (raw is! List) {
      throw const FormatException('Invalid Writing translation fixture');
    }
    final list = raw.map((item) {
      return WritingTranslationExercise.fromJson(
        item as Map<String, dynamic>,
        defaultStep: step,
      );
    }).toList()
      ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
    return _cache[step] = list;
  }

  Future<WritingTranslationExercise?> getExerciseById(String exerciseId) async {
    int targetStep = 1;
    if (exerciseId.startsWith('buoc1-')) {
      targetStep = 1;
    } else if (exerciseId.startsWith('buoc2-')) {
      targetStep = 2;
    } else if (exerciseId.startsWith('buoc3-')) {
      targetStep = 3;
    } else if (exerciseId.startsWith('buoc4-')) {
      targetStep = 4;
    } else if (exerciseId.startsWith('buoc5-')) {
      targetStep = 5;
    }

    final exercises = await getExercisesByStep(targetStep);
    for (final ex in exercises) {
      if (ex.exerciseId == exerciseId || ex.id == exerciseId) {
        return ex;
      }
    }

    // Fallback: search all steps
    for (int s = 1; s <= 5; s++) {
      if (s == targetStep) continue;
      final exList = await getExercisesByStep(s);
      for (final ex in exList) {
        if (ex.exerciseId == exerciseId || ex.id == exerciseId) {
          return ex;
        }
      }
    }
    return null;
  }

  // --- Progress Tracking via SharedPreferences ---

  static const String _progressKeyPrefix = 'writing_trans_progress_';

  Future<Set<int>> getCompletedSentenceIndices(String exerciseId,
      {bool strict = false}) async {
    return _storage.run(() async {
      try {
        final prefs = await _storage.open();
        final list =
            prefs.getStringList('$_progressKeyPrefix$exerciseId') ?? [];
        final indices = <int>{};
        for (final item in list) {
          final index = int.tryParse(item);
          if (index == null || index < 0) {
            if (strict) {
              throw const FormatException('Invalid translation progress.');
            }
            continue;
          }
          indices.add(index);
        }
        return indices;
      } catch (_) {
        if (strict) rethrow;
        return {};
      }
    });
  }

  /// Count explicitly completed translation sentences on this device.
  /// Keys are account-scoped and indices are unique per exercise.
  Future<int> getTotalCompletedSentences({bool strict = false}) =>
      _storage.run(() async {
        final prefs = await _storage.open();
        var count = 0;
        for (final key in prefs.getKeys()) {
          if (!key.startsWith(_progressKeyPrefix) ||
              key.length == _progressKeyPrefix.length) {
            continue;
          }
          final indices = prefs.getStringList(key) ?? const <String>[];
          final unique = <int>{};
          for (final item in indices) {
            final index = int.tryParse(item);
            if (index == null || index < 0) {
              if (strict) {
                throw const FormatException('Invalid translation progress.');
              }
              continue;
            }
            unique.add(index);
          }
          count += unique.length;
        }
        return count;
      });

  Future<void> markSentenceCompleted(
      String exerciseId, int sentenceIndex) async {
    if (sentenceIndex < 0) throw ArgumentError('Invalid sentence index');
    return _storage.run(() async {
      final prefs = await _storage.open();
      final current = await getCompletedSentenceIndices(exerciseId, strict: true);
      current.add(sentenceIndex);
      await prefs.setStringList('$_progressKeyPrefix$exerciseId',
          current.map((e) => e.toString()).toList());
    });
  }

  Future<int> getCompletedCountForExercise(String exerciseId) async {
    return _storage.run(() async {
      final set = await getCompletedSentenceIndices(exerciseId);
      return set.length;
    });
  }
}
