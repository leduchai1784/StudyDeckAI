/// Pure publication/identity boundary shared by Grammar recommendations and
/// the destination. A public row or a matching title does not grant a
/// withdrawn/ambiguous subsection access, and does not establish a score.
typedef VisibleGrammarSubtopic = ({String id, String title, int index});

bool _visible(Map row) =>
    (row['catalog_preview'] == null || row['catalog_preview'] == false) &&
    (row['review_status'] == null || row['review_status'] == 'approved');

bool _text(Object? value) => value is String && value.trim().isNotEmpty;
bool _id(Object? value) => value is String && value.isNotEmpty &&
    value == value.trim();

List<VisibleGrammarSubtopic> visibleGrammarSubtopics(Map row) {
  final sections = row['subtopics'];
  if (sections is! List) return const [];
  final counts = <String, int>{};
  for (final section in sections) {
    if (section is Map && _id(section['id'])) {
      final id = section['id'] as String;
      counts[id] = (counts[id] ?? 0) + 1;
    }
  }
  return [
    for (final (index, section) in sections.indexed)
      if (section is Map && _visible(section) && _id(section['id']) &&
          _text(section['title']) && counts[section['id']] == 1)
        (id: section['id'] as String, title: section['title'] as String,
          index: index),
  ];
}

bool eligibleGrammarRecommendationLesson(Map row) {
  if (!_visible(row) || !_id(row['id']) || !_text(row['title'])) {
    return false;
  }
  final sections = row['subtopics'];
  // A theory-only row may still be browsed as a lesson. A row with declared
  // subsections must expose a real visible stable subsection.
  return sections == null || sections is List &&
      (sections.isEmpty || visibleGrammarSubtopics(row).isNotEmpty);
}

List<Map<String, dynamic>> uniqueGrammarRecommendationLessons(
    List<Map<String, dynamic>> rows) {
  final counts = <String, int>{};
  for (final row in rows) {
    if (_id(row['id'])) {
      final id = row['id'] as String;
      counts[id] = (counts[id] ?? 0) + 1;
    }
  }
  return rows.where((row) => eligibleGrammarRecommendationLesson(row) &&
      counts[row['id']] == 1).toList();
}

/// Re-resolve exactly one current subsection by stable ID, never stale order.
({Map<String, dynamic> lesson, int index})? resolveGrammarRecommendationTarget(
    List<Map<String, dynamic>> rows, String lessonId, String subtopicId) {
  final lessons = rows.where((row) => row['id'] == lessonId).toList();
  if (lessons.length != 1 || !eligibleGrammarRecommendationLesson(lessons.single)) {
    return null;
  }
  final lesson = lessons.single;
  final targets = visibleGrammarSubtopics(lesson)
      .where((target) => target.id == subtopicId).toList();
  if (targets.length != 1) return null;
  return (lesson: lesson, index: targets.single.index);
}
