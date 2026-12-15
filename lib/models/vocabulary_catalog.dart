/// Existing public catalog releases. Release readiness never grants expert
/// approval. Open's individual pending reviews stay read-only in this browser.
enum VocabularyCollection {
  cefr('cefr', 'Bộ CEFR gốc', false, false),
  ieltsLegacy('ielts_legacy', 'IELTS hiện có', false, false),
  ieltsOpen('ielts_open', 'IELTS Open · Chờ duyệt', false, true),
  expandedCefr('expanded_cefr', 'CEFR mở rộng · Chờ duyệt', true, true),
  expandedTopic('expanded_topic', 'IELTS mở rộng · Chờ duyệt', true, true);

  const VocabularyCollection(
      this.namespace, this.label, this.pendingRelease, this.previewOnly);
  final String namespace;
  final String label;
  final bool pendingRelease;
  final bool previewOnly;
}

/// Summary DTO for the deployed public tables, not the future authorized
/// ContentRef/opaque-cursor API. Source logical topic ID resolves at detail time.
class VocabularyTopicSummary {
  const VocabularyTopicSummary({
    required this.collection,
    required this.courseId,
    required this.lessonId,
    required this.title,
    required this.orderIndex,
    required this.releaseDescription,
  });
  final VocabularyCollection collection;
  final String courseId;
  final String lessonId;
  final String title;
  final int orderIndex;
  final String releaseDescription;
  bool get previewOnly => collection.previewOnly;
}

class VocabularyCatalogPage {
  VocabularyCatalogPage(
      {required List<VocabularyTopicSummary> items,
      required this.totalTopics,
      required this.nextOffset,
      required this.releaseDescription})
      : items = List.unmodifiable(items);
  final List<VocabularyTopicSummary> items;
  final int totalTopics;
  final int? nextOffset;
  final String releaseDescription;
}
