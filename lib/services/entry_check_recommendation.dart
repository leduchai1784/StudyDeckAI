import '../features/onboarding/domain/practice_priority.dart';
import '../features/placement_test/domain/entry_check.dart';
import 'cloud_learning_catalog.dart';
import 'first_lesson_service.dart';

class EntryCheckRecommendation {
  const EntryCheckRecommendation(this.lesson, this.reason);
  final FirstLessonSuggestion lesson;
  final String reason;
}

/// Bounded, rule-based starting point; not a level or mastery assessment.
class EntryCheckRecommender {
  EntryCheckRecommender({
    Future<List<Map<String, dynamic>>> Function(String)? catalog,
    FirstLessonService? firstLesson,
  })  : _catalog = catalog ?? CloudLearningCatalog.instance.load,
        _firstLesson = firstLesson ?? FirstLessonService();
  final Future<List<Map<String, dynamic>>> Function(String) _catalog;
  final FirstLessonService _firstLesson;

  static const _grammarTopics = {
    'to_be': ['to be', 'động từ be', 'động từ to be'],
    'past_simple': ['past simple', 'simple past', 'quá khứ đơn'],
    'quantifiers': ['quantifier', 'lượng từ', 'any'],
    'second_conditional': ['second conditional', 'type 2', 'loại 2'],
  };

  Future<EntryCheckRecommendation?> suggest(EntryCheckState? state,
      {PracticePriority? priority, String? goal, int? studyMinutes}) async {
    final form = state?.form;
    final score = state?.score;
    final wrong = form == null || score == null
        ? <EntryCheckQuestion>[]
        : form.questions
            .where((q) => state!.answers[q.id] != q.correctChoiceId)
            .toList();
    // Several missed items are too little evidence for a narrow diagnosis.
    if (wrong.isNotEmpty && wrong.length < form!.questions.length / 2) {
      final ordered = [...wrong]..sort((a, b) =>
          (_matchesPriority(b.section, priority) ? 1 : 0) -
          (_matchesPriority(a.section, priority) ? 1 : 0));
      for (final question in ordered) {
        final match = await _match(question);
        if (match != null) return match;
      }
    }
    final fallbackPriority =
        priority == null || priority == PracticePriority.noPreference
            ? (goal?.toLowerCase().contains('thi') == true
                ? PracticePriority.grammar
                : PracticePriority.vocabulary)
            : priority;
    // Use real catalog metadata to select a manageable grammar topic if possible.
    if (fallbackPriority == PracticePriority.grammar) {
      try {
        final rows =
            await _catalog('grammar').timeout(const Duration(seconds: 20));
        final eligible = rows.where(_realLesson).toList()
          ..sort((a, b) {
            if (studyMinutes == null) return 0;
            final aMinutes = a['durationMinutes'] as num?;
            final bMinutes = b['durationMinutes'] as num?;
            return ((aMinutes ?? studyMinutes) - studyMinutes)
                .abs()
                .compareTo(((bMinutes ?? studyMinutes) - studyMinutes).abs());
          });
        if (eligible.isNotEmpty) {
          return EntryCheckRecommendation(
              _grammarLesson(eligible.first), _fallbackReason(score, wrong));
        }
      } catch (_) {
        // Try the existing deterministic catalog adapter, then the real hub.
      }
    }
    final lesson = await _firstLesson.suggest(fallbackPriority);
    return lesson == null
        ? null
        : EntryCheckRecommendation(lesson, _fallbackReason(score, wrong));
  }

  String _fallbackReason(
          EntryCheckScore? score, List<EntryCheckQuestion> wrong) =>
      score == null
          ? 'Gợi ý từ thiết lập học của bạn; bạn chưa làm bài đầu vào.'
          : wrong.isEmpty
              ? 'Bạn trả lời đúng toàn bộ bài ngắn. Đây là bài học tiếp theo theo thiết lập của bạn.'
              : 'Thử một bài trong học liệu hiện có; bài ngắn chưa đủ để kết luận trình độ.';

  Future<EntryCheckRecommendation?> _match(EntryCheckQuestion question) async {
    try {
      if (question.section == EntryCheckSection.grammar) {
        final aliases = _grammarTopics[question.topic] ?? const <String>[];
        final rows =
            await _catalog('grammar').timeout(const Duration(seconds: 20));
        for (final row in rows.where(_realLesson)) {
          final subtopics = row['subtopics'];
          if (subtopics is List) {
            for (var index = 0; index < subtopics.length; index++) {
              final subtopic = subtopics[index];
              if (subtopic is! Map) continue;
              final title = subtopic['title'];
              if (title is String && _contains(title, aliases)) {
                return EntryCheckRecommendation(
                    _grammarLesson(row, title: title, index: index),
                    'Bạn trả lời sai câu ${question.id.substring(1)}. Ôn lại chủ điểm “$title” trong bài học hiện có.');
              }
            }
          }
          if (_contains(row['title'] as String, aliases)) {
            return EntryCheckRecommendation(_grammarLesson(row),
                'Bạn trả lời sai câu ${question.id.substring(1)}; bài này có chủ điểm tương ứng để ôn lại.');
          }
        }
      } else if (question.section == EntryCheckSection.vocabulary) {
        final answer = question.choices
            .firstWhere((choice) => choice.id == question.correctChoiceId)
            .label
            .toLowerCase();
        final rows =
            await _catalog('cefr').timeout(const Duration(seconds: 20));
        for (final row in rows.where(_realLesson)) {
          if (row['catalog_preview'] == true || row['words'] is! List) continue;
          final words = row['words'] as List;
          if (words.any((w) =>
              w is Map &&
              const ['pending', 'pending_review', 'rejected']
                  .contains(w['review_status']))) {
            continue;
          }
          if (words.any((w) =>
              w is Map && (w['title'] as String?)?.toLowerCase() == answer)) {
            return EntryCheckRecommendation(
                FirstLessonSuggestion(
                    id: row['id'] as String,
                    title: row['title'] as String,
                    route: '/ielts-topic',
                    extra: row),
                'Câu ${question.id.substring(1)} có từ “$answer”. Bộ từ này có mục tương ứng để bạn ôn lại.');
          }
        }
      } else {
        final priority = question.section == EntryCheckSection.reading
            ? PracticePriority.reading
            : PracticePriority.listening;
        final lesson = await _firstLesson.suggest(priority);
        if (lesson != null) {
          return EntryCheckRecommendation(lesson,
              'Từ câu ${question.id.substring(1)} bạn làm sai, thử luyện thêm với bài ${priority == PracticePriority.reading ? 'đọc' : 'nghe'} đang có. Đây là gợi ý, chưa phải kết luận kỹ năng.');
        }
      }
    } catch (_) {
      // Missing/offline/unapproved content never becomes an invented lesson.
    }
    return null;
  }

  bool _contains(String title, List<String> aliases) =>
      aliases.any((alias) => title.toLowerCase().contains(alias));

  bool _realLesson(Map<String, dynamic> row) =>
      row['catalog_preview'] != true &&
      !const ['pending', 'pending_review', 'rejected']
          .contains(row['review_status']) &&
      row['id'] is String &&
      (row['id'] as String).isNotEmpty &&
      row['title'] is String &&
      (row['title'] as String).isNotEmpty;

  FirstLessonSuggestion _grammarLesson(Map<String, dynamic> row,
          {String? title, int index = 0}) =>
      FirstLessonSuggestion(
          id: row['id'] as String,
          title: title ?? row['title'] as String,
          route: '/grammar/lesson',
          extra: {'lessonId': row['id'], 'initialSubtopicIndex': index});

  bool _matchesPriority(
          EntryCheckSection section, PracticePriority? priority) =>
      section.name == priority?.name;
}
