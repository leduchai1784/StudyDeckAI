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
  }) : _contentIdentity = null,
       _questionCount = 0;

  const GrammarTimeboxTarget._({
    required this.lessonId,
    required this.lessonTitle,
    required this.subtopicId,
    required this.subtopicTitle,
    required String contentIdentity,
    required int questionCount,
  }) : _contentIdentity = contentIdentity,
       _questionCount = questionCount;

  final String? _contentIdentity;
  final int _questionCount;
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
            (question['options'] as List).every(_text) &&
            (question['correctIndex'] == null || question['correctIndex'] is int));
        if (!playable) continue;
        targets.add(GrammarTimeboxTarget._(
            lessonId: row['id'] as String,
            lessonTitle: row['title'] as String,
            subtopicId: section['id'] as String,
            subtopicTitle: section['title'] as String,
            // Same question identity as the lesson screen's restored draft.
            // A missing answer key is represented by -1 in the model.
            contentIdentity: jsonEncode([
              for (final question in questions)
                [question['id'], question['questionText'],
                  question['options'], question['correctIndex'] ?? -1],
            ]),
            questionCount: questions.length));
      }
    }
    return targets;
  }
}

class GrammarTimeboxService {
  GrammarTimeboxService({
    UserScopedStorage? storage,
    Future<List<Map<String, dynamic>>> Function()? loadCatalog,
  }) : _storage = storage ?? UserScopedStorage(),
       _loadCatalog = loadCatalog ?? (() => CloudLearningCatalog.instance.load('grammar'));
  final UserScopedStorage _storage;
  final Future<List<Map<String, dynamic>>> Function() _loadCatalog;

  /// An absent section really is new. A present one must be a known,
  /// unopened and current draft shape with no attempt or saved answers.
  /// Do not infer either a new or a completed section from malformed data.
  static bool _canStart(Map draft, GrammarTimeboxTarget target) {
    if (!draft.containsKey(target.subtopicId)) return true;
    final entry = draft[target.subtopicId];
    if (entry is! Map ||
        target._contentIdentity == null ||
        entry['content'] != target._contentIdentity ||
        entry['position'] is! int ||
        (entry['position'] as int) < 0 ||
        (entry['position'] as int) >= target._questionCount ||
        entry['read'] is! bool ||
        entry['answers'] is! Map ||
        (entry['answers'] as Map).isNotEmpty) {
      return false;
    }
    // Unknown keys and even empty opaque attempt markers are ambiguous.
    // Only the current empty snapshot fields (or explicit false flags) count.
    const allowed = {'content', 'position', 'read', 'answers', 'submitted', 'finished'};
    return entry.keys.every(allowed.contains) &&
        (!entry.containsKey('submitted') || entry['submitted'] == false) &&
        (!entry.containsKey('finished') || entry['finished'] == false);
  }

  Future<GrammarTimeboxTarget?> choose({
    required Set<String> eligibleLongLessonIds,
    required Set<String> completedLessonIds,
  }) async {
    if (!CloudLearningCatalog.enabled || eligibleLongLessonIds.isEmpty ||
        _storage.lease.owner == null) {
      return null;
    }
    _storage.lease.validate();
    final rows = await _loadCatalog();
    final targets = GrammarTimeboxTarget.candidates(rows);
    return _storage.run(() async {
      final prefs = await _storage.open();
      final drafts = <String, Map?>{};
      for (final target in targets) {
        if (!eligibleLongLessonIds.contains(target.lessonId) ||
            completedLessonIds.contains(target.lessonId)) {
          continue;
        }
        final draft = drafts.putIfAbsent(target.lessonId, () {
          final key = GrammarStudyCheckpointRepository.draftKey(target.lessonId);
          try {
            if (!prefs.containsKey(key)) return {};
            final raw = prefs.getString(key);
            if (raw == null) return null;
            final decoded = jsonDecode(raw);
            return decoded is Map ? decoded : null;
          } on FormatException {
            return null;
          } on TypeError {
            return null;
          }
        });
        // Invalid lesson-level JSON cannot establish absent sections, but it
        // must not hide an independent valid lesson. A corrupt present entry
        // excludes just that section. Leave all storage untouched.
        if (draft == null || !_canStart(draft, target)) continue;
        return target;
      }
      return null;
    });
  }
}
