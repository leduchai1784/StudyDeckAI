import 'dart:convert';

import '../core/storage/user_scoped_storage.dart';
import 'cloud_learning_catalog.dart';
import 'grammar_study_checkpoint_repository.dart';

/// An openable exercise section, not an estimate of learning duration.
class GrammarTimeboxTarget {
  const GrammarTimeboxTarget({
    required this.lessonId,
    required this.lessonTitle,
    required this.subtopicId,
    required this.subtopicTitle,
  });
  final String lessonId, lessonTitle, subtopicId, subtopicTitle;

  String get title => '$lessonTitle · $subtopicTitle';

  static bool _visible(Map row) =>
      row['catalog_preview'] != true &&
      (row['review_status'] == null || row['review_status'] == 'approved');

  static bool _text(Object? value) => value is String && value.trim().isNotEmpty;

  /// The public Grammar projection intentionally omits answer keys. A section
  /// must still contain identifiable exercise prompts and actual options to
  /// open the existing practice flow. Merely reading theory is not a session.
  static List<GrammarTimeboxTarget> candidates(List<Map<String, dynamic>> rows) {
    final counts = <String, int>{};
    for (final row in rows) {
      if (row['id'] is String) {
        final id = row['id'] as String;
        counts[id] = (counts[id] ?? 0) + 1;
      }
    }
    final targets = <GrammarTimeboxTarget>[];
    for (final row in rows) {
      if (!_visible(row) ||
          row['category'] != 'reference' ||
          !_text(row['id']) ||
          !_text(row['title']) ||
          counts[row['id']] != 1 ||
          row['subtopics'] is! List) {
        continue;
      }
      final sections = row['subtopics'] as List;
      final sectionCounts = <String, int>{};
      for (final section in sections) {
        if (section is Map && section['id'] is String) {
          final id = section['id'] as String;
          sectionCounts[id] = (sectionCounts[id] ?? 0) + 1;
        }
      }
      for (final section in sections) {
        if (section is! Map ||
            !_visible(section) ||
            !_text(section['id']) ||
            !_text(section['title']) ||
            sectionCounts[section['id']] != 1 ||
            section['questions'] is! List) {
          continue;
        }
        final questions = section['questions'] as List;
        if (questions.isEmpty) continue;
        final ids = <String>{};
        final playable = questions.every((question) =>
            question is Map &&
            _visible(question) &&
            _text(question['id']) &&
            ids.add(question['id'] as String) &&
            _text(question['questionText']) &&
            question['options'] is List &&
            (question['options'] as List).length >= 2 &&
            (question['options'] as List).every(_text));
        if (!playable) continue;
        targets.add(GrammarTimeboxTarget(
            lessonId: row['id'] as String,
            lessonTitle: row['title'] as String,
            subtopicId: section['id'] as String,
            subtopicTitle: section['title'] as String));
      }
    }
    return targets;
  }
}

class GrammarTimeboxService {
  GrammarTimeboxService({UserScopedStorage? storage})
      : _storage = storage ?? UserScopedStorage();
  final UserScopedStorage _storage;

  Future<GrammarTimeboxTarget?> choose({
    required Set<String> eligibleLongLessonIds,
    required Set<String> completedLessonIds,
  }) async {
    if (!CloudLearningCatalog.enabled || eligibleLongLessonIds.isEmpty ||
        _storage.lease.owner == null) {
      return null;
    }
    _storage.lease.validate();
    final rows = await CloudLearningCatalog.instance.load('grammar');
    final targets = GrammarTimeboxTarget.candidates(rows);
    return _storage.run(() async {
      final prefs = await _storage.open();
      final drafts = <String, Map>{};
      for (final target in targets) {
        if (!eligibleLongLessonIds.contains(target.lessonId) ||
            completedLessonIds.contains(target.lessonId)) {
          continue;
        }
        final draft = drafts.putIfAbsent(target.lessonId, () {
          final raw = prefs.getString(
              GrammarStudyCheckpointRepository.draftKey(target.lessonId));
          if (raw == null) return {};
          final decoded = jsonDecode(raw);
          if (decoded is! Map) {
            throw const FormatException('Unavailable Grammar draft');
          }
          return decoded;
        });
        final entry = draft[target.subtopicId];
        // A new timebox must not start a known finished section. The screen
        // validates the full draft again when opening the specific section.
        if (entry is Map &&
            (entry['submitted'] == true || entry['finished'] == true)) {
          continue;
        }
        if (entry is Map && entry['answers'] is Map &&
            (entry['answers'] as Map).isNotEmpty) {
          continue;
        }
        return target;
      }
      return null;
    });
  }
}
