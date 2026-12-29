import '../features/onboarding/domain/practice_priority.dart';
import '../features/placement_test/domain/entry_check.dart';
import '../models/vocabulary_catalog.dart';
import 'cloud_learning_catalog.dart';
import 'first_lesson_service.dart';
import 'grammar_recommendation_source.dart';
import 'practice_review_deadline.dart';

class EntryCheckRecommendation {
  const EntryCheckRecommendation(this.lesson, this.reason,
      {this.revalidateHybrid, this.modelChoiceKey});
  final FirstLessonSuggestion lesson;
  final String reason;
  /// Local-only pin for a validated model-selected equal-priority action.
  /// Never transported to the provider or persisted.
  final String? modelChoiceKey;

  /// Transient, owner-bound check for an actual ranked review action. Never
  /// placed into route extras or persisted. Rule suggestions leave it null.
  final Future<bool> Function()? revalidateHybrid;
}

/// Bounded, rule-based starting point; not a level or mastery assessment.
class EntryCheckRecommender {
  EntryCheckRecommender({
    Future<List<Map<String, dynamic>>> Function(String)? catalog,
    FirstLessonService? firstLesson,
    CefrStarterResolver? cefrStarter,
    this.maxWait = const Duration(seconds: 12),
  })  : _catalog = catalog ?? ((kind) => CloudLearningCatalog().load(kind)),
        _firstLesson = firstLesson ?? FirstLessonService(),
        _cefrStarter = cefrStarter ?? CefrStarterResolver();
  final Future<List<Map<String, dynamic>>> Function(String) _catalog;
  final FirstLessonService _firstLesson;
  final CefrStarterResolver _cefrStarter;
  final Duration maxWait;

  static const _grammarTopics = {
    'to_be': ['to be', 'động từ be', 'động từ to be'],
    'past_simple': ['past simple', 'simple past', 'quá khứ đơn'],
    'quantifiers': ['quantifier', 'lượng từ', 'any'],
    'second_conditional': ['second conditional', 'type 2', 'loại 2'],
  };

  Future<EntryCheckRecommendation?> suggest(
    EntryCheckState? state, {
    PracticePriority? priority,
    String? goal,
    int? studyMinutes,
    bool allowOtherPriorities = false,
    Set<PracticePriority>? restrictedPriorities,
    Future<EntryCheckRecommendation?> Function(PracticeReviewDeadline)?
        rankNewAction,
  }) async {
    // One budget for all missed questions and fallback modules. Home can
    // still render its normal catalog CTA if these optional reads stall.
    final deadline = PracticeReviewDeadline(maxWait);
    Future<List<Map<String, dynamic>>>? grammarRead;
    Future<List<Map<String, dynamic>>> currentGrammar() =>
        grammarRead ??= _catalog('grammar');
    final form = state?.form;
    final score = state?.score;
    final wrong = form == null || score == null
        ? <EntryCheckQuestion>[]
        : form.questions
            .where((q) => state!.answers[q.id] != q.correctChoiceId)
            .toList();
    // Several missed items are too little evidence for a narrow diagnosis.
    if (wrong.isNotEmpty && wrong.length < form!.questions.length / 2) {
      // Keep the assessment's canonical question order within each group.
      final ordered = restrictedPriorities == null
          ? [
              ...wrong.where((q) => _matchesPriority(q.section, priority)),
              ...wrong.where((q) => !_matchesPriority(q.section, priority)),
            ]
          : wrong
              .where(
                (q) => restrictedPriorities.any(
                  (p) => _matchesPriority(q.section, p),
                ),
              )
              .toList();
      for (final question in ordered) {
        if (deadline.expired) return null;
        final match = await _match(question, deadline, currentGrammar);
        if (deadline.expired) return null;
        if (match != null) return match;
      }
    }
    if (rankNewAction != null && !deadline.expired) {
      try {
        final ranked = await deadline.run(() => rankNewAction(deadline));
        if (!deadline.expired && ranked != null) return ranked;
      } catch (_) {
        // Optional next-action evidence cannot replace the existing fallback.
      }
    }
    if (restrictedPriorities != null) {
      // No priority ranking is supplied by the multi-select UI. Use a stable
      // enum order and try the remaining selected modules if one is empty.
      for (final selected in PracticePriority.values.where(
        restrictedPriorities.contains,
      )) {
        if (deadline.expired) return null;
        final result = await _fallback(
          selected,
          studyMinutes,
          score,
          wrong,
          deadline,
          currentGrammar,
          allowOtherPriorities: false,
          explicitPriority: true,
        );
        if (deadline.expired) return null;
        if (result != null) return result;
      }
      return null;
    }
    final fallbackPriority =
        priority == null || priority == PracticePriority.noPreference
            ? (const {
                'luyện thi chứng chỉ quốc tế',
                'luyện thi ielts',
              }.contains(goal?.trim().toLowerCase())
                ? PracticePriority.grammar
                : PracticePriority.vocabulary)
            : priority;
    return _fallback(
      fallbackPriority,
      studyMinutes,
      score,
      wrong,
      deadline,
      currentGrammar,
      allowOtherPriorities: allowOtherPriorities,
      explicitPriority: priority != null &&
          priority != PracticePriority.noPreference,
    );
  }

  Future<EntryCheckRecommendation?> _fallback(
    PracticePriority fallbackPriority,
    int? studyMinutes,
    EntryCheckScore? score,
    List<EntryCheckQuestion> wrong,
    PracticeReviewDeadline deadline,
    Future<List<Map<String, dynamic>>> Function() currentGrammar, {
    required bool allowOtherPriorities,
    required bool explicitPriority,
  }) async {
    if (deadline.expired) return null;
    // Use real catalog metadata to select a manageable grammar topic if possible.
    if (fallbackPriority == PracticePriority.grammar) {
      try {
        final rows = await deadline.run(currentGrammar);
        if (deadline.expired) return null;
        final eligible = uniqueGrammarRecommendationLessons(rows);
        if (studyMinutes != null) {
          // Unknown duration is not an exact match for the learner's time.
          num distance(Map<String, dynamic> row) {
            final minutes = row['durationMinutes'];
            return minutes is num && minutes.isFinite && minutes > 0
                ? (minutes - studyMinutes).abs()
                : double.infinity;
          }

          eligible.sort((a, b) {
            final byDistance = distance(a).compareTo(distance(b));
            if (byDistance != 0) return byDistance;
            return (a['id'] as String).compareTo(b['id'] as String);
          });
        }
        if (eligible.isNotEmpty) {
          final lesson = _grammarLesson(eligible.first);
          return EntryCheckRecommendation(
            lesson,
            _fallbackReason(score, wrong, explicitPriority
                ? _matchedPriority(fallbackPriority, lesson)
                : null),
          );
        }
      } catch (_) {
        // Try the existing deterministic catalog adapter, then the real hub.
      }
    }
    if (deadline.expired) return null;
    final lesson = await _firstLesson.suggest(
      fallbackPriority,
      allowOtherPriorities: allowOtherPriorities,
      deadline: deadline,
    );
    return deadline.expired || lesson == null
        ? null
        : EntryCheckRecommendation(
            lesson,
            _fallbackReason(score, wrong, explicitPriority
                ? _matchedPriority(fallbackPriority, lesson)
                : null),
          );
  }

  // A selected module can fall back to another available module. Explain an
  // explicit priority only if the actual returned lesson belongs to it.
  // In particular, the shared IELTS-topic route does not by itself prove CEFR.
  PracticePriority? _matchedPriority(
      PracticePriority requested, FirstLessonSuggestion lesson) {
    final route = Uri.tryParse(lesson.route);
    if (route == null) return null;
    final extra = lesson.extra;
    final matched = switch (requested) {
      PracticePriority.vocabulary => route.path == '/ielts-topic' &&
          extra is VocabularyTopicSummary && extra.collection.isCefr,
      PracticePriority.grammar => route.path == '/grammar/lesson',
      PracticePriority.reading => route.path == '/reading' &&
          route.queryParameters['test'] == lesson.id,
      PracticePriority.listening => route.path == '/listening/suggested',
      PracticePriority.speaking => route.path == '/speaking/practice',
      PracticePriority.writing => route.path == '/writing/practice',
      PracticePriority.noPreference => false,
    };
    return matched ? requested : null;
  }

  String _fallbackReason(EntryCheckScore? score,
      List<EntryCheckQuestion> wrong, PracticePriority? matchedPriority) {
    if (matchedPriority != null) {
      final preference = 'Theo ưu tiên ${matchedPriority.label}';
      return score == null
          ? '$preference của bạn; bạn chưa làm bài đầu vào.'
          : wrong.isEmpty
              ? '$preference của bạn; bài đầu vào ngắn đã trả lời đúng toàn bộ.'
              : '$preference của bạn; bài đầu vào ngắn chưa đủ để kết luận trình độ.';
    }
    return score == null
        ? 'Bạn chưa làm bài đầu vào; đây là một bài để bắt đầu trong học liệu hiện có.'
        : wrong.isEmpty
            ? 'Bạn trả lời đúng toàn bộ bài ngắn. Đây là bài học tiếp theo theo thiết lập của bạn.'
            : 'Thử một bài trong học liệu hiện có; bài ngắn chưa đủ để kết luận trình độ.';
  }

  Future<EntryCheckRecommendation?> _match(
    EntryCheckQuestion question,
    PracticeReviewDeadline deadline,
    Future<List<Map<String, dynamic>>> Function() currentGrammar,
  ) async {
    try {
      if (question.section == EntryCheckSection.grammar) {
        final aliases = _grammarTopics[question.topic] ?? const <String>[];
        final rows = await deadline.run(currentGrammar);
        if (deadline.expired) return null;
        for (final row in uniqueGrammarRecommendationLessons(rows)) {
          for (final subtopic in visibleGrammarSubtopics(row)) {
            final title = subtopic.title;
            if (_contains(title, aliases)) {
              return EntryCheckRecommendation(
                  _grammarLesson(row, title: title, target: subtopic),
                  'Bạn trả lời sai câu ${question.id.substring(1)}. Ôn lại chủ điểm “$title” trong bài học hiện có.');
            }
          }
          final declared = row['subtopics'];
          // A matching lesson title cannot stand in for a hidden subsection.
          // Only an actual theory-only row can be matched as a whole lesson.
          if ((declared == null || declared is List && declared.isEmpty) &&
              _contains(row['title'] as String, aliases)) {
            return EntryCheckRecommendation(_grammarLesson(row),
                'Bạn trả lời sai câu ${question.id.substring(1)}; bài này có chủ điểm tương ứng để ôn lại.');
          }
        }
      } else if (question.section == EntryCheckSection.vocabulary) {
        final answer = question.choices
            .firstWhere((choice) => choice.id == question.correctChoiceId)
            .label
            .toLowerCase();
        final lesson = await deadline.run(
            () => _cefrStarter.resolve(matchingWord: answer));
        if (!deadline.expired && lesson != null) {
          return EntryCheckRecommendation(lesson,
              'Câu ${question.id.substring(1)} có từ “$answer”. Bộ từ này có mục tương ứng để bạn ôn lại.');
        }
      } else {
        final priority = question.section == EntryCheckSection.reading
            ? PracticePriority.reading
            : PracticePriority.listening;
        final lesson = await _firstLesson.suggest(priority, deadline: deadline);
        if (!deadline.expired && lesson != null) {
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

  FirstLessonSuggestion _grammarLesson(Map<String, dynamic> row,
      {String? title, VisibleGrammarSubtopic? target}) {
    final section = target ?? visibleGrammarSubtopics(row).firstOrNull;
    return FirstLessonSuggestion(
      id: row['id'] as String,
      title: title ?? row['title'] as String,
      route: '/grammar/lesson',
      extra: {
        'lessonId': row['id'],
        'initialSubtopicIndex': section?.index ?? 0,
        if (section != null) 'initialSubtopicId': section.id,
      },
    );
  }

  bool _matchesPriority(
          EntryCheckSection section, PracticePriority? priority) =>
      section.name == priority?.name;
}
