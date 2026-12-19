import 'dart:convert';

import '../core/storage/user_scoped_storage.dart';
import 'cloud_learning_catalog.dart';

class GrammarStudyCheckpoint {
  const GrammarStudyCheckpoint({
    required this.lessonId,
    required this.subtopicId,
    required this.title,
  });

  final String lessonId;
  final String subtopicId;
  final String title;
}

/// Device-local, owner-scoped pointer to an unfinished, saved practice section.
/// The answer draft and its pointer are committed in the same owner envelope.
class GrammarStudyCheckpointRepository {
  GrammarStudyCheckpointRepository({UserScopedStorage? storage})
      : _storage = storage ?? UserScopedStorage();

  final UserScopedStorage _storage;
  static String get _key =>
      'grammar-active-practice:v1:${CloudLearningCatalog.enabled}';

  static String draftKey(String lessonId) =>
      'grammar-draft:v1:${CloudLearningCatalog.enabled}:$lessonId';

  Future<GrammarStudyCheckpoint?> load() async {
    if (_storage.namespace == null || !_storage.lease.isCurrent) return null;
    return _storage.run(() async {
      final prefs = await _storage.open();
      final pointer = _decode(prefs.getString(_key));
      if (pointer == null) return null;
      return _isUnfinished(
        prefs.getString(draftKey(pointer.lessonId)),
        pointer.subtopicId,
      )
          ? pointer
          : null;
    });
  }

  Future<void> saveDraft({
    required String lessonId,
    required String snapshot,
    GrammarStudyCheckpoint? active,
  }) async {
    if (_storage.namespace == null || !_storage.lease.isCurrent) return;
    await _storage.run(() async {
      final prefs = await _storage.open();
      await prefs.setString(draftKey(lessonId), snapshot);
      if (active != null &&
          active.lessonId == lessonId &&
          _isUnfinished(snapshot, active.subtopicId)) {
        await prefs.setString(_key, jsonEncode({
          'lessonId': active.lessonId,
          'subtopicId': active.subtopicId,
          'title': active.title,
        }));
        return;
      }
      final previous = _decode(prefs.getString(_key));
      if (previous != null &&
          previous.lessonId == lessonId &&
          !_isUnfinished(snapshot, previous.subtopicId)) {
        await prefs.remove(_key);
      }
    });
  }

  Future<void> discard(String lessonId, String subtopicId) async {
    if (_storage.namespace == null || !_storage.lease.isCurrent) return;
    await _storage.run(() async {
      final prefs = await _storage.open();
      final previous = _decode(prefs.getString(_key));
      if (previous?.lessonId == lessonId && previous?.subtopicId == subtopicId) {
        await prefs.remove(_key);
      }
    });
  }

  static GrammarStudyCheckpoint? _decode(String? raw) {
    if (raw == null) return null;
    try {
      final row = jsonDecode(raw);
      if (row is! Map) return null;
      final lessonId = row['lessonId'];
      final subtopicId = row['subtopicId'];
      final title = row['title'];
      if (lessonId is! String ||
          subtopicId is! String ||
          title is! String ||
          lessonId.trim().isEmpty ||
          subtopicId.trim().isEmpty ||
          title.trim().isEmpty) {
        return null;
      }
      return GrammarStudyCheckpoint(
        lessonId: lessonId,
        subtopicId: subtopicId,
        title: title,
      );
    } on FormatException {
      return null;
    }
  }

  static bool _isUnfinished(String? raw, String subtopicId) {
    if (raw == null) return false;
    try {
      final draft = jsonDecode(raw);
      final section = draft is Map ? draft[subtopicId] : null;
      final answers = section is Map ? section['answers'] : null;
      return section is Map &&
          section['submitted'] != true &&
          section['finished'] != true &&
          answers is Map &&
          answers.isNotEmpty;
    } on FormatException {
      return false;
    }
  }
}
