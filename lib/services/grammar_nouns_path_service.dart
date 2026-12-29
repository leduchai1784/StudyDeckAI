import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../core/storage/user_scoped_storage.dart';
import '../features/grammar/models/grammar_lesson_model.dart';
import '../features/grammar/data/grammar_lessons_repository.dart';
import 'cloud_learning_catalog.dart';
import 'grammar_nouns_assessment_service.dart';
import 'grammar_score_repository.dart';

/// A held six-section Nouns path, independent of ordinary Learning routes.
/// A prior section before [startIndex] was not necessarily completed.
class GrammarNounsPath {
  const GrammarNounsPath._(this.sections, this.startIndex, this.currentIndex,
      this.nominatedAt, this.planKey, this.latestReceipt);

  final List<GrammarSubTopic> sections;
  final int startIndex, currentIndex;
  final DateTime nominatedAt;
  final String planKey;
  final GrammarPracticeScore? latestReceipt;
  bool get finished => currentIndex == sections.length;
  GrammarSubTopic? get current => finished ? null : sections[currentIndex];

  bool completed(int index) => index >= startIndex && index < currentIndex;
  bool upcoming(int index) => index > currentIndex && index < sections.length;
  bool get needsReview => latestReceipt != null &&
      latestReceipt!.total - latestReceipt!.correct >= 2;
}

/// Uses local *acknowledged server* receipts, not an invented proficiency
/// result or a server-synced path. Storage is owner scoped; the catalog and
/// release projection are checked fresh before every resolution. No answer,
/// learner identity, raw history or model request is persisted by this service.
class GrammarNounsPathService {
  GrammarNounsPathService({
    UserScopedStorage? storage,
    Future<List<Map<String, dynamic>>> Function()? loadCatalog,
    Future<void> Function(GrammarSubTopic)? checkSection,
    Future<List<GrammarLessonModel>> Function()? readModels,
    DateTime Function()? now,
  }) : _storage = storage ?? UserScopedStorage(),
       _loadCatalog = loadCatalog ?? (() => CloudLearningCatalog().load('grammar')),
       _checkSectionOverride = checkSection,
       _readModels = readModels ?? GrammarLessonsRepository.instance.getAllLessons,
       _now = now ?? DateTime.now;

  static const key = 'agent-nouns-held-path:v1';
  static const _lesson = GrammarNounsAssessmentService.lessonId;
  static const _counts = GrammarNounsAssessmentService.sectionCounts;
  static final _uuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');
  final UserScopedStorage _storage;
  final Future<List<Map<String, dynamic>>> Function() _loadCatalog;
  final Future<void> Function(GrammarSubTopic)? _checkSectionOverride;
  final Future<List<GrammarLessonModel>> Function() _readModels;
  final DateTime Function() _now;

  Future<List<GrammarSubTopic>> _validatedSource() async {
    final sections = _sections(await _loadCatalog().timeout(const Duration(seconds: 8)));
    _storage.lease.validate(writing: true);
    final models = (await _readModels().timeout(const Duration(seconds: 8))).where((m) =>
        m.id == _lesson || m.slug == _lesson).toList();
    _storage.lease.validate(writing: true);
    if (models.length != 1 || models.single.id != _lesson ||
        _source(models.single.subtopics) != _source(sections)) {
      throw const FormatException('Nouns destination changed');
    }
    return sections;
  }

  /// Used only after explicit user preference/goal change when the selected
  /// path is no longer Nouns. No scores, drafts or checkpoints are removed.
  Future<void> clearForPreferenceChange({
    required String previousPreferenceKey,
    required String newPreferenceKey,
  }) async {
    _storage.lease.validate(writing: true);
    final previous = _planKey(previousPreferenceKey);
    final next = _planKey(newPreferenceKey);
    if (previous == next) return;
    await _storage.run(() async {
      final prefs = await _storage.open();
      final raw = prefs.getString(key);
      if (raw == null) return;
      if (_State.decode(raw).plan != previous) {
        throw StateError('Nouns path changed; retry');
      }
      await prefs.remove(key);
    });
  }

  Future<void> _check(GrammarSubTopic section) async {
    _storage.lease.validate(writing: true);
    final custom = _checkSectionOverride;
    if (custom != null) {
      await custom(section).timeout(const Duration(seconds: 5));
    } else {
      await GrammarNounsAssessmentService(CloudLearningCatalog().client,
          scope: _storage.lease.scope).checkSection(_lesson, section)
          .timeout(const Duration(seconds: 5));
    }
    _storage.lease.validate(writing: true);
  }

  static String _source(List<GrammarSubTopic> sections) =>
      sha256.convert(utf8.encode(jsonEncode([
        for (final section in sections)
          [section.id, section.title, section.orderIndex,
           grammarSectionFingerprint(section)]
      ]))).toString();

  static bool _keyFree(Object? value) {
    if (value is Map) {
      for (final entry in value.entries) {
        final key = entry.key.toString()
            .replaceAll(RegExp('[^a-zA-Z0-9]'), '').toLowerCase();
        if (const {
          'correctindex', 'correctanswer', 'correctanswers', 'answer',
          'answerkey', 'acceptedanswers', 'alternativeanswers', 'iscorrect',
          'explanation', 'answerexplanation', 'transcript', 'fulltranscript',
          'transcriptevidence', 'targettext', 'targetword', 'rubric',
          'scoringrules',
        }.contains(key) || !_keyFree(entry.value)) {
          return false;
        }
      }
    } else if (value is List) {
      return value.every(_keyFree);
    }
    return true;
  }

  static List<GrammarSubTopic> _sections(List<Map<String, dynamic>> rows) {
    final matching = rows.where((row) => row['id'] == _lesson).toList();
    if (matching.length != 1) {
      throw const FormatException('Nouns source unavailable');
    }
    final row = matching.single;
    if (row['review_status'] == 'rejected' ||
        row['id'] != _lesson || row['category'] != 'reference') {
      throw const FormatException('Nouns source unavailable');
    }
    final rawSections = row['subtopics'];
    if (rawSections is! List || rawSections.length != _counts.length) {
      throw const FormatException('Nouns source unavailable');
    }
    final sections = GrammarLessonModel.fromJson(row).subtopics;
    for (var i = 0; i < sections.length; i++) {
      final s = sections[i];
      final raw = rawSections[i];
      if (s.id != _counts.keys.elementAt(i) || s.orderIndex != i + 1 ||
          s.title.trim().isEmpty || s.questions.length != _counts[s.id] ||
          raw is! Map || raw['review_status'] == 'rejected' ||
          raw['questions'] is! List || !_keyFree(raw['questions']) ||
          s.questions.map((q) => q.id).toSet().length != s.questions.length ||
          s.questions.any((q) => q.id.trim().isEmpty ||
              q.questionText.trim().isEmpty || q.correctIndex != -1 ||
              q.explanation.isNotEmpty || q.options.length < 2 ||
              q.options.any((o) => o.trim().isEmpty)) ||
          (raw['questions'] as List).any((q) =>
              q is! Map || q['review_status'] == 'rejected')) {
        throw const FormatException('Nouns source changed');
      }
    }
    return List.unmodifiable(sections);
  }

  static String _planKey(String value) {
    if (value.trim().isEmpty || value.length > 512) {
      throw ArgumentError('Invalid plan preference key');
    }
    return sha256.convert(utf8.encode(value)).toString();
  }

  Future<String?> _readState() => _storage.run(() async =>
      (await _storage.open()).getString(key));

  /// Explicitly create a path, preserving any existing one. Only an explicit
  /// user-confirmed replan may replace the path cursor for new preferences.
  Future<GrammarNounsPath> nominate({
    required String initialSectionId,
    required String preferenceKey,
    bool explicitReplan = false,
  }) async {
    _storage.lease.validate(writing: true);
    final prior = await _readState();
    final plan = _planKey(preferenceKey);
    if (prior != null && !explicitReplan) {
      return resolve(preferenceKey: preferenceKey);
    }
    final sections = await _validatedSource();
    _storage.lease.validate(writing: true);
    final index = sections.indexWhere((s) => s.id == initialSectionId);
    if (index < 0) throw const FormatException('Unsupported Nouns section');
    await _check(sections[index]);
    return _storage.run(() async {
      final prefs = await _storage.open();
      if (prefs.getString(key) != prior) {
        throw StateError('Nouns path changed; retry');
      }
      final now = _now().toUtc();
      final history = await GrammarScoreRepository(storage: _storage)
          .readHistory();
      final latest = _latest(history, sections[index], now);
      final state = _State(_source(sections), plan, index, index, now,
          _baseline(history, sections[index]));
      await prefs.setString(key, state.encode());
      return GrammarNounsPath._(sections, index, index, now, plan, latest);
    });
  }

  /// Time, navigation, reopening and draft changes are intentionally absent
  /// from the cursor decision. A newer acknowledged exact receipt for the
  /// currently nominated section is necessary; >=2 misses keeps the same
  /// lesson for review. One invocation may move at most one step.
  Future<GrammarNounsPath> resolve({required String preferenceKey}) async {
    _storage.lease.validate(writing: true);
    final raw = await _readState();
    if (raw == null) throw StateError('No active Nouns path');
    final state = _State.decode(raw);
    if (state.plan != _planKey(preferenceKey)) {
      throw StateError('Plan preferences changed; explicitly replan');
    }
    final sections = await _validatedSource();
    _storage.lease.validate(writing: true);
    if (_source(sections) != state.source) {
      throw const FormatException('Nouns source changed');
    }
    if (state.cursor == sections.length) {
      return _storage.run(() async {
        if ((await _storage.open()).getString(key) != raw) {
          throw StateError('Nouns path changed; retry');
        }
        return state.view(sections, null);
      });
    }
    final section = sections[state.cursor];
    await _check(section);
    final now = _now().toUtc();
    final repo = GrammarScoreRepository(storage: _storage);
    final latest = _latest(await repo.readHistory(), section, now);
    final advance = _canAdvance(state, latest);
    if (advance && state.cursor + 1 < sections.length) {
      await _check(sections[state.cursor + 1]);
    }
    return _storage.run(() async {
      final prefs = await _storage.open();
      if (prefs.getString(key) != raw) {
        throw StateError('Nouns path changed; retry');
      }
      final current = _latest(await repo.readHistory(), section, _now().toUtc());
      if (jsonEncode(current?.toJson()) != jsonEncode(latest?.toJson())) {
        throw StateError('Nouns result changed; retry');
      }
      if (!advance) return state.view(sections, current);
      final next = state.cursor + 1;
      final nextHistory = await repo.readHistory();
      final checkpoint = _now().toUtc();
      final nextState = _State(state.source, state.plan, state.start,
          next, checkpoint.isAfter(state.nominatedAt) ? checkpoint : state.nominatedAt,
          next < sections.length ? _baseline(nextHistory, sections[next]) : null);
      await prefs.setString(key, nextState.encode());
      return nextState.view(sections, null);
    });
  }

  static bool _canAdvance(_State state, GrammarPracticeScore? score) =>
      score != null && score.attemptId != state.baselineAttempt &&
      score.receivedAt.isAfter(state.nominatedAt) && score.total - score.correct < 2;

  static String? _baseline(List<GrammarPracticeScore> history, GrammarSubTopic section) {
    final matches = history.where((score) =>
        score.lessonId == _lesson && score.subtopicId == section.id &&
        _uuid.hasMatch(score.attemptId)).toList()
      ..sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
    return matches.firstOrNull?.attemptId;
  }

  static GrammarPracticeScore? _latest(List<GrammarPracticeScore> history,
      GrammarSubTopic section, DateTime now) {
    final matches = history.where((score) =>
        score.lessonId == _lesson && score.subtopicId == section.id)
        .toList()..sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
    if (matches.isEmpty) return null;
    final score = matches.first;
    if (!_uuid.hasMatch(score.attemptId) || score.receivedAt.isAfter(now) ||
        score.total != section.questions.length ||
        score.contentFingerprint != grammarSectionFingerprint(section) ||
        (matches.length > 1 && matches[1].receivedAt == score.receivedAt)) {
      // A newer incompatible, future or tied receipt is not evidence of a
      // completed current section; never fall back to an older positive one.
      return null;
    }
    return score;
  }
}

class _State {
  const _State(this.source, this.plan, this.start, this.cursor,
      this.nominatedAt, this.baselineAttempt);
  final String source, plan;
  final int start, cursor;
  final DateTime nominatedAt;
  final String? baselineAttempt;

  GrammarNounsPath view(List<GrammarSubTopic> sections,
      GrammarPracticeScore? receipt) => GrammarNounsPath._(
          sections, start, cursor, nominatedAt, plan, receipt);

  String encode() => jsonEncode({
    'version': 1, 'source': source, 'plan': plan,
    'start': start, 'cursor': cursor,
    'nominatedAt': nominatedAt.toIso8601String(),
    'baselineAttempt': baselineAttempt,
  });

  factory _State.decode(String raw) {
    final row = jsonDecode(raw);
    final hash = RegExp(r'^[0-9a-f]{64}$');
    if (row is! Map || row.length != 7 || row['version'] != 1 ||
        row['source'] is! String || !hash.hasMatch(row['source'] as String) ||
        row['plan'] is! String || !hash.hasMatch(row['plan'] as String) ||
        row['start'] is! int || row['cursor'] is! int ||
        (row['start'] as int) < 0 ||
        (row['start'] as int) >= GrammarNounsPathService._counts.length ||
        (row['cursor'] as int) < (row['start'] as int) ||
        (row['cursor'] as int) > GrammarNounsPathService._counts.length ||
        row['nominatedAt'] is! String ||
        (row['baselineAttempt'] != null &&
          (row['baselineAttempt'] is! String ||
           !GrammarNounsPathService._uuid.hasMatch(row['baselineAttempt'] as String)))) {
      throw const FormatException('Invalid held Nouns path');
    }
    final time = DateTime.tryParse(row['nominatedAt'] as String);
    if (time == null || !time.isUtc ||
        time.toIso8601String() != row['nominatedAt']) {
      throw const FormatException('Invalid path time');
    }
    return _State(row['source'] as String, row['plan'] as String,
        row['start'] as int, row['cursor'] as int, time,
        row['baselineAttempt'] as String?);
  }
}
