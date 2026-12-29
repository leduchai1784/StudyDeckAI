import 'dart:convert';

import '../core/storage/user_scoped_storage.dart';
import '../core/storage/user_scope.dart';
import '../features/grammar/models/grammar_lesson_model.dart';
import 'cloud_learning_catalog.dart';
import 'grammar_study_checkpoint_repository.dart';
import 'grammar_nouns_assessment_service.dart';
import 'grammar_remaining_assessment_service.dart';

/// The same actual theory content that the lesson screen can render.
bool hasGrammarTheory(GrammarSubTopic sub) =>
    sub.theoryContent.any((value) => value.trim().isNotEmpty) ||
    sub.theoryTables.any((table) =>
        table.heading.trim().isNotEmpty ||
        table.headers.any((value) => value.trim().isNotEmpty) ||
        table.rows.any((row) => row.any((value) => value.trim().isNotEmpty))) ||
    sub.theoryRows.any((row) =>
        [row.title, row.formula, row.usage, row.example]
            .any((value) => value.trim().isNotEmpty)) ||
    sub.examTips.any((value) => value.trim().isNotEmpty);

/// An identified study section, not an estimate of learning duration.
class GrammarTimeboxTarget {
  const GrammarTimeboxTarget({
    required this.lessonId,
    required this.lessonTitle,
    required this.subtopicId,
    required this.subtopicTitle,
  }) : _contentIdentity = null,
       _questionCount = 0,
       _hasTheory = false,
       isTheory = false;

  const GrammarTimeboxTarget._({
    required this.lessonId,
    required this.lessonTitle,
    required this.subtopicId,
    required this.subtopicTitle,
    required String contentIdentity,
    required int questionCount,
    required bool hasTheory,
    this.isTheory = false,
  }) : _contentIdentity = contentIdentity,
       _questionCount = questionCount,
       _hasTheory = hasTheory;

  final String? _contentIdentity;
  final int _questionCount;
  final bool _hasTheory;
  final bool isTheory;

  GrammarTimeboxTarget _theoryTarget() => GrammarTimeboxTarget._(
    lessonId: lessonId, lessonTitle: lessonTitle,
    subtopicId: subtopicId, subtopicTitle: subtopicTitle,
    contentIdentity: _contentIdentity!, questionCount: _questionCount,
    hasTheory: true, isTheory: true,
  );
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
        GrammarSubTopic projection;
        try {
          projection = GrammarSubTopic.fromJson(Map<String, dynamic>.from(section));
        } catch (_) {
          continue;
        }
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
            questionCount: questions.length,
            hasTheory: hasGrammarTheory(projection)));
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
       _loadCatalog = loadCatalog ?? (() => CloudLearningCatalog.instance.load('grammar')),
       _loadResumeCatalog = loadCatalog ?? (() => CloudLearningCatalog().load('grammar'));
  final UserScopedStorage _storage;
  final Future<List<Map<String, dynamic>>> Function() _loadCatalog;
  final Future<List<Map<String, dynamic>>> Function() _loadResumeCatalog;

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


  /// Current, unfinished draft evidence, not a score or a completion claim.
  /// An opaque submission marker belongs to the direct assessment recovery
  /// flow, not to an automatically proposed practice timebox.
  static bool _canResume(Map entry, GrammarTimeboxTarget target) {
    if (target._contentIdentity == null ||
        entry['content'] != target._contentIdentity ||
        entry['position'] is! int ||
        (entry['position'] as int) < 0 ||
        (entry['position'] as int) >= target._questionCount ||
        entry['read'] is! bool ||
        entry['answers'] is! Map ||
        (entry['answers'] as Map).isEmpty) {
      return false;
    }
    const allowed = {'content', 'position', 'read', 'answers', 'submitted', 'finished'};
    if (!entry.keys.every(allowed.contains) ||
        (entry.containsKey('submitted') && entry['submitted'] != false) ||
        (entry.containsKey('finished') && entry['finished'] != false)) {
      return false;
    }
    final questions = jsonDecode(target._contentIdentity!) as List;
    for (final choice in (entry['answers'] as Map).entries) {
      final key = choice.key;
      final index = key is String ? int.tryParse(key) : null;
      final value = choice.value;
      if (index == null || index.toString() != key ||
          index < 0 || index >= questions.length ||
          value is! int || value < 0 ||
          value >= ((questions[index] as List)[2] as List).length) {
        return false;
      }
    }
    return true;
  }

  static bool _samePointer(
          GrammarStudyCheckpoint? current, GrammarStudyCheckpoint requested) =>
      current?.lessonId == requested.lessonId &&
      current?.subtopicId == requested.subtopicId;

  Future<String?> _readResumeDraft(
      GrammarStudyCheckpoint checkpoint, GrammarTimeboxTarget target) =>
    _storage.run(() async {
      final prefs = await _storage.open();
      final raw = prefs.getString(
          GrammarStudyCheckpointRepository.draftKey(checkpoint.lessonId));
      if (raw == null) return null;
      try {
        final draft = jsonDecode(raw);
        final entry = draft is Map ? draft[checkpoint.subtopicId] : null;
        return entry is Map && _canResume(entry, target) ? raw : null;
      } on FormatException {
        return null;
      } on TypeError {
        return null;
      }
    });

  /// A saved local pointer never authorizes a lesson. Verify it against a
  /// fresh public projection and the same read-only exact assessment
  /// capability used by the exercise screen. Do not begin an attempt or
  /// modify a draft, receipt, pointer or eligibility flag.
  Future<GrammarStudyCheckpoint?> revalidateResume(
      GrammarStudyCheckpoint checkpoint) async {
    if (!CloudLearningCatalog.enabled ||
        _storage.lease.owner == null || !_storage.lease.isCurrent) {
      return null;
    }
    _storage.lease.validate();
    final repo = GrammarStudyCheckpointRepository(storage: _storage);
    if (!_samePointer(await repo.load(), checkpoint)) return null;
    final rows = await _loadResumeCatalog();
    _storage.lease.validate();
    final matches = GrammarTimeboxTarget.candidates(rows).where((target) =>
        target.lessonId == checkpoint.lessonId &&
        target.subtopicId == checkpoint.subtopicId).toList();
    if (matches.length != 1) return null;
    final target = matches.single;
    final draft = await _readResumeDraft(checkpoint, target);
    if (draft == null) return null;
    _storage.lease.validate();
    final lesson = rows.singleWhere((row) => row['id'] == target.lessonId);
    final section = (lesson['subtopics'] as List).whereType<Map>()
        .singleWhere((row) => row['id'] == target.subtopicId);
    final projection = GrammarSubTopic.fromJson(Map<String, dynamic>.from(section));
    // Unknown/reference-only backends are not suggested as assessed practice.
    final scope = _storage.lease.scope;
    final client = CloudLearningCatalog().client;
    if (GrammarNounsAssessmentService.supports(target.lessonId, target.subtopicId)) {
      await GrammarNounsAssessmentService(client, scope: scope)
          .checkSection(target.lessonId, projection);
    } else if (GrammarRemainingAssessmentService.supports(
        target.lessonId, target.subtopicId)) {
      await GrammarRemainingAssessmentService(client, scope: scope)
          .checkSection(target.lessonId, projection);
    } else {
      return null;
    }
    _storage.lease.validate();
    if (!_samePointer(await repo.load(), checkpoint) ||
        await _readResumeDraft(checkpoint, target) != draft) {
      return null;
    }
    _storage.lease.validate();
    return GrammarStudyCheckpoint(
      lessonId: target.lessonId,
      subtopicId: target.subtopicId,
      title: target.title,
    );
  }

  /// Check only the read-only exact backend; never begin or submit an attempt.
  /// An unknown/unsupported/failed check is not a usable assessed exercise.
  Future<bool> _canAssess(GrammarTimeboxTarget target,
      List<Map<String, dynamic>> rows, Duration timeout) async {
    final lesson = rows.singleWhere((row) => row['id'] == target.lessonId);
    final section = (lesson['subtopics'] as List).whereType<Map>()
        .singleWhere((row) => row['id'] == target.subtopicId);
    final projection = GrammarSubTopic.fromJson(Map<String, dynamic>.from(section));
    final scope = _storage.lease.scope;
    try {
      if (GrammarNounsAssessmentService.supports(target.lessonId, target.subtopicId)) {
        await GrammarNounsAssessmentService(CloudLearningCatalog().client, scope: scope)
            .checkSection(target.lessonId, projection)
            .timeout(timeout);
      } else if (GrammarRemainingAssessmentService.supports(target.lessonId, target.subtopicId)) {
        await GrammarRemainingAssessmentService(CloudLearningCatalog().client, scope: scope)
            .checkSection(target.lessonId, projection)
            .timeout(timeout);
      } else {
        return false;
      }
      _storage.lease.validate();
      return true;
    } on UserScopeException {
      rethrow;
    } catch (_) {
      _storage.lease.validate();
      return false;
    }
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
    final eligible = await _storage.run(() async {
      final prefs = await _storage.open();
      final drafts = <String, Map?>{};
      final candidates = <GrammarTimeboxTarget>[];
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
        candidates.add(target);
      }
      return candidates;
    });
    // No network wait while holding the scoped preferences transaction.
    // Bound the total optional capability work, including multiple sections.
    final clock = Stopwatch()..start();
    const budget = Duration(milliseconds: 1800);
    for (final target in eligible) {
      _storage.lease.validate();
      final remaining = budget - clock.elapsed;
      final ready = remaining > Duration.zero && await _canAssess(target, rows,
          remaining < const Duration(milliseconds: 900)
              ? remaining : const Duration(milliseconds: 900));
      if (!ready && !target._hasTheory) continue;
      // Re-read against the same owner after the asynchronous capability read.
      final stillNew = await _storage.run(() async {
        final prefs = await _storage.open();
        final key = GrammarStudyCheckpointRepository.draftKey(target.lessonId);
        if (!prefs.containsKey(key)) return true;
        try {
          final raw = prefs.getString(key);
          final draft = raw == null ? null : jsonDecode(raw);
          return draft is Map && _canStart(draft, target);
        } on FormatException {
          return false;
        } on TypeError {
          return false;
        }
      });
      _storage.lease.validate();
      if (stillNew) return ready ? target : target._theoryTarget();
    }
    return null;
  }
}
