import '../features/onboarding/domain/practice_priority.dart';
import '../features/skills/speaking/data/speaking_forecast_repository.dart';
import '../features/skills/writing/data/writing_catalog_repository.dart';
import 'cloud_learning_catalog.dart';
import 'listening_service.dart';
import 'reading_catalog_service.dart';

class FirstLessonSuggestion {
  const FirstLessonSuggestion(
      {required this.id, required this.title, required this.route, this.extra});
  final String id, title, route;
  final Object? extra;
}

/// One deterministic first-content suggestion. Never ranks history or calls AI.
class FirstLessonService {
  FirstLessonService(
      {Future<FirstLessonSuggestion?> Function(PracticePriority)? load})
      : _load = load ?? _fromCatalog;
  final Future<FirstLessonSuggestion?> Function(PracticePriority) _load;

  Future<FirstLessonSuggestion?> suggest(PracticePriority? priority,
      {bool hasContinuing = false,
      int dueCount = 0,
      bool allowOtherPriorities = false}) async {
    if (hasContinuing || dueCount > 0) return null;
    final selected = priority == PracticePriority.noPreference ? null : priority;
    if (selected != null) {
      final candidate = await _tryLoad(selected);
      if (candidate != null || !allowOtherPriorities) return candidate;
    }
    final priorities = PracticePriority.values
        .where((p) => p != PracticePriority.noPreference && p != selected);
    final candidates = await Future.wait(priorities.map(_tryLoad));
    for (final candidate in candidates) {
      if (candidate != null) return candidate;
    }
    return null;
  }

  Future<FirstLessonSuggestion?> _tryLoad(PracticePriority priority) async {
    try {
      final lesson = await _load(priority).timeout(const Duration(seconds: 6));
      return lesson != null &&
              lesson.id.trim().isNotEmpty &&
              lesson.title.trim().isNotEmpty &&
              lesson.route.startsWith('/') &&
              !lesson.route.startsWith('//')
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
      case PracticePriority.grammar:
        final rows = await CloudLearningCatalog.instance
            .load(priority == PracticePriority.grammar ? 'grammar' : 'cefr');
        for (final row in rows) {
          if (row['catalog_preview'] == true ||
              const ['pending', 'pending_review', 'rejected']
                  .contains(row['review_status'])) {
            continue;
          }
          if (priority == PracticePriority.vocabulary &&
              (row['words'] is! List || (row['words'] as List).isEmpty)) {
            continue;
          }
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
          return FirstLessonSuggestion(
              id: id,
              title: title,
              route: priority == PracticePriority.grammar
                  ? '/grammar/lesson'
                  : '/ielts-topic',
              extra: priority == PracticePriority.grammar
                  ? {'lessonId': id}
                  : row);
        }
        return null;
      case PracticePriority.reading:
        final rows = await ReadingCatalogService().listTests();
        if (rows.isEmpty) return null;
        final lesson = rows.first;
        return FirstLessonSuggestion(
            id: lesson.id,
            title: lesson.title,
            route: Uri(path: '/reading', queryParameters: {'test': lesson.id})
                .toString());
      case PracticePriority.listening:
        final rows = await ListeningService.effective.fetchTests();
        if (rows.isEmpty) return null;
        final lesson = rows.first;
        return FirstLessonSuggestion(
            id: lesson.id,
            title: lesson.title,
            route: '/listening/suggested',
            extra: {'test': lesson});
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
        if (rows.isEmpty) return null;
        final lesson = rows.first;
        return FirstLessonSuggestion(
            id: lesson.id,
            title: lesson.title,
            route: '/writing/practice',
            extra: {'prompt': lesson});
      case PracticePriority.noPreference:
        return null;
    }
  }
}
