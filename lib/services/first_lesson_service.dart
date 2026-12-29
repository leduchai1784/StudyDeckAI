import '../core/storage/user_scope.dart';
import '../features/learning/topic_flashcard_entry.dart';
import '../features/onboarding/domain/practice_priority.dart';
import '../models/vocabulary_catalog.dart';
import '../models/vocabulary_completeness.dart';
import '../features/skills/speaking/data/speaking_forecast_repository.dart';
import '../features/skills/writing/data/writing_catalog_repository.dart';
import '../features/skills/writing/models/writing_model.dart';
import 'cloud_learning_catalog.dart';
import 'grammar_recommendation_source.dart';
import 'practice_review_deadline.dart';
import 'reading_review_recommendation.dart';
import 'vocabulary_starter_source.dart';

class FirstLessonSuggestion {
  const FirstLessonSuggestion(
      {required this.id, required this.title, required this.route, this.extra});
  final String id, title, route;
  final Object? extra;
}

/// Retired app-authored lesson routes cannot be recommended from history,
/// stale callbacks or an injected first-lesson adapter. Receipts remain intact.
bool isBundledPracticeRoute(String route) => const {
      '/reading/studydeck-practice',
      '/reading/studydeck-typed-practice',
      '/listening/studydeck-practice',
      '/grammar/studydeck-practice',
      '/dictation/studydeck-practice',
    }.contains(Uri.tryParse(route)?.path);

/// One deterministic first-content suggestion. Never ranks history or calls AI.
class FirstLessonService {
  FirstLessonService(
      {Future<FirstLessonSuggestion?> Function(PracticePriority)? load})
      : _load = load;
  final Future<FirstLessonSuggestion?> Function(PracticePriority)? _load;

  Future<FirstLessonSuggestion?> suggest(PracticePriority? priority,
      {bool hasContinuing = false,
      int dueCount = 0,
      bool allowOtherPriorities = false,
      PracticeReviewDeadline? deadline}) async {
    if (hasContinuing || dueCount > 0 || deadline?.expired == true) {
      return null;
    }
    final selected = priority == PracticePriority.noPreference ? null : priority;
    if (selected != null) {
      final candidate = await _tryLoad(selected, deadline, explicit: true);
      if (deadline?.expired == true) return null;
      if (candidate != null || !allowOtherPriorities) return candidate;
    }
    final priorities = PracticePriority.values
        .where((p) => p != PracticePriority.noPreference && p != selected);
    // Start the same independent catalog reads concurrently, but consume
    // them in the existing stable priority order. A known first eligible
    // candidate does not need to wait for a lower-priority catalog to time
    // out. _tryLoad catches failures for every started future, including
    // reads that finish after we have selected a candidate.
    final candidates =
        priorities.map((priority) => _tryLoad(priority, deadline)).toList();
    for (final pending in candidates) {
      final candidate = await pending;
      if (deadline?.expired == true) return null;
      if (candidate != null) return candidate;
    }
    return null;
  }

  Future<FirstLessonSuggestion?> _tryLoad(
      PracticePriority priority, PracticeReviewDeadline? deadline,
      {bool explicit = false}) async {
    try {
      // The full-exam gate has multiple current source reads. Do not probe
      // Reading speculatively in the parallel generic fallback: it is only
      // appropriate for an explicit Reading priority or entry-check match.
      Future<FirstLessonSuggestion?> load() =>
          (_load?.call(priority) ??
                  (explicit && priority == PracticePriority.reading
                      ? ReadingReviewRecommendation().starter()
                      : _fromCatalog(priority)))
              .timeout(const Duration(seconds: 6));
      final lesson = await (deadline == null ? load() : deadline.run(load));
      return deadline?.expired != true && lesson != null &&
              lesson.id.trim().isNotEmpty &&
              lesson.title.trim().isNotEmpty &&
              lesson.route.startsWith('/') &&
              !lesson.route.startsWith('//') &&
              !isBundledPracticeRoute(lesson.route)
          ? lesson
          : null;
    } catch (_) {
      return null; // Existing default remains usable on empty/offline catalogs.
    }
  }

  static Future<FirstLessonSuggestion?> _fromCatalog(
      PracticePriority priority) async {
    switch (priority) {
      case PracticePriority.vocabulary:
        return CefrStarterResolver().resolve();
      case PracticePriority.grammar:
        final rows = await CloudLearningCatalog().load('grammar');
        for (final row in uniqueGrammarRecommendationLessons(rows)) {
          if (row['words'] is List &&
              (row['words'] as List).any((word) =>
                  word is Map &&
                  const ['pending', 'pending_review', 'rejected']
                      .contains(word['review_status']))) {
            continue;
          }
          final id = row['id'];
          final title = row['title'];
          if (id is! String ||
              id.trim().isEmpty ||
              title is! String ||
              title.trim().isEmpty) {
            continue;
          }
          final target = visibleGrammarSubtopics(row).firstOrNull;
          return FirstLessonSuggestion(
              id: id, title: title, route: '/grammar/lesson',
              extra: {
                'lessonId': id,
                if (target != null) 'initialSubtopicIndex': target.index,
                if (target != null) 'initialSubtopicId': target.id,
              });
        }
        return null;
      case PracticePriority.reading:
      case PracticePriority.listening:
        // The generic fallback cannot promote a reference preview or retired
        // bundled lesson. Reading's exact scoreable source is checked only
        // in the explicit selection path above.
        return null;
      case PracticePriority.speaking:
        await SpeakingForecastRepository.ensureLoaded();
        final rows = SpeakingForecastRepository.getAllTopics()
            .where((t) => t.questions.isNotEmpty);
        if (rows.isEmpty) return null;
        final lesson = rows.first;
        return FirstLessonSuggestion(
            id: lesson.id,
            title: lesson.title,
            route: '/speaking/practice',
            extra: {'topic': lesson});
      case PracticePriority.writing:
        final rows = await WritingCatalogRepository.instance.getPrompts();
        // Task 1 visuals are not a verified playable lesson in the current
        // Writing flow. A missing chart is a preview, and a URL by itself is
        // not evidence of a rendered/available visual. The text Task 2
        // editor is the supported exercise; do not silently substitute a
        // preview (or a builder placeholder) merely due to catalog ordering.
        for (final lesson in rows) {
          if (lesson.taskType != WritingTaskType.task2 ||
              (lesson.imageUrl?.trim().isNotEmpty ?? false) ||
              lesson.id.trim().isEmpty ||
              lesson.title.trim().isEmpty ||
              lesson.promptText.trim().isEmpty ||
              lesson.minWords <= 0 ||
              lesson.timeMinutes <= 0) {
            continue;
          }
          return FirstLessonSuggestion(
              id: lesson.id,
              title: lesson.title,
              route: '/writing/practice',
              extra: {'prompt': lesson});
        }
        return null;
      case PracticePriority.noPreference:
        return null;
    }
  }
}


/// Exact starter and entry-check CEFR matching through the same summary/detail
/// path as the vocabulary directory. A bulk payload never becomes route data.
/// The suggested topic remains a reference, not an access grant or a level test.
class CefrStarterResolver {
  CefrStarterResolver({
    Future<VocabularyCatalogPage> Function()? readPage,
    Future<Map<String, dynamic>> Function(VocabularyTopicSummary)? readTopic,
    UserScope? scope,
  }) : _readPage = readPage,
       _readTopic = readTopic,
       _scope = scope ?? UserScope.instance;

  final Future<VocabularyCatalogPage> Function()? _readPage;
  final Future<Map<String, dynamic>> Function(VocabularyTopicSummary)? _readTopic;
  final UserScope _scope;
  static const maxWait = Duration(seconds: 6);

  Future<FirstLessonSuggestion?> resolve({
    String? matchingWord,
    void Function(String fingerprint)? onVerifiedSource,
  }) async {
    if (!CloudLearningCatalog.enabled) return null;
    final needle = matchingWord?.trim().toLowerCase();
    if (needle == '') return null;
    final lease = _scope.capture();
    final deadline = PracticeReviewDeadline(maxWait);
    // A fresh collection instance avoids reusing a previously hydrated word
    // payload. One shared deadline bounds all detail reads (at most six levels).
    final catalog = CloudLearningCatalog();
    final readPage = _readPage ?? (() => catalog.combinedCefrPage());
    final readTopic = _readTopic ?? catalog.vocabularyTopic;
    try {
      final page = await deadline.run(readPage);
      lease.validate();
      if (deadline.expired || page.nextOffset != null ||
          page.totalTopics != page.items.length ||
          page.totalTopics > cefrLevels.length ||
          page.releaseDescription.trim().isEmpty) {
        return null;
      }
      final levels = <String>{};
      var lastLevel = -1;
      for (final (index, summary) in page.items.indexed) {
        final level = summary.cefrLevel;
        final rank = cefrLevels.indexOf(level ?? '');
        final sources = summary.sources.map((s) => s.collection).toSet();
        if (level == null || rank < 0 || rank <= lastLevel ||
            !levels.add(level) || summary.collection != VocabularyCollection.cefr ||
            summary.courseId != 'combined-cefr' ||
            summary.lessonId != 'combined-cefr-$level' ||
            summary.orderIndex != index ||
            summary.releaseDescription != page.releaseDescription ||
            summary.sources.isEmpty || summary.sources.length > 2 ||
            sources.length != summary.sources.length ||
            summary.sources.any((source) => !source.collection.isCefr ||
                source.sources.isNotEmpty || source.courseId.trim().isEmpty ||
                source.lessonId.trim().isEmpty || source.title.trim().isEmpty ||
                source.releaseDescription.trim().isEmpty || source.orderIndex < 0)) {
          return null;
        }
        lastLevel = rank;
      }
      for (final summary in page.items) {
        try {
          lease.validate();
          final topic = await deadline.run(() => readTopic(summary));
          lease.validate();
          if (deadline.expired) return null;
          final words = topic['words'];
          if (topic['id'] != summary.cefrLevel ||
              topic['title'] is! String ||
              (topic['title'] as String).trim().isEmpty ||
              words is! List || words.isEmpty ||
              const ['pending', 'pending_review', 'rejected']
                  .contains(topic['review_status'])) {
            continue;
          }
          final ids = <int>{};
          if (!words.every((word) => word is Map<String, dynamic> &&
              word['id'] is int && (word['id'] as int) > 0 &&
              ids.add(word['id'] as int) && isCompleteCefrWord(word)) ||
              isVocabularyTopicPreview(topic)) {
            continue;
          }
          if (needle != null && !words.any((word) =>
              (word['title'] as String).trim().toLowerCase() == needle)) {
            continue;
          }
          if (onVerifiedSource != null) {
            onVerifiedSource(vocabularyStarterSourceFingerprint(summary, topic));
          }
          return FirstLessonSuggestion(
              id: summary.cefrLevel!, title: topic['title'] as String,
              route: '/ielts-topic', extra: summary);
        } catch (_) {
          if (!lease.isCurrent || deadline.expired) return null;
          // A missing topic may not supply a target; try another valid level.
        }
      }
    } catch (_) {
      // Unknown catalog/owner evidence or a terminal deadline must abstain.
    }
    return null;
  }
}
