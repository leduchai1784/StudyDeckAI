/// Existing public catalog releases. Release readiness never grants expert
/// approval. Open's individual pending reviews stay read-only in this browser.
enum VocabularyCollection {
  cefr('cefr', 'Bộ CEFR gốc', false, false),
  ieltsLegacy('ielts_legacy', 'Bộ từ vựng cơ bản', false, false),
  ieltsOpen('ielts_open', 'Từ vựng mở rộng', false, true),
  expandedCefr('expanded_cefr', 'CEFR mở rộng · Chờ duyệt', true, true),
  expandedTopic('expanded_topic', 'IELTS theo chủ đề', true, true);

  const VocabularyCollection(
      this.namespace, this.label, this.pendingRelease, this.previewOnly);
  final String namespace;
  final String label;
  final bool pendingRelease;
  final bool previewOnly;

  bool get isCefr => this == cefr || this == expandedCefr;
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
    this.cefrLevel,
    this.sources = const [],
  });
  final VocabularyCollection collection;
  final String courseId;
  final String lessonId;
  final String title;
  final int orderIndex;
  final String releaseDescription;
  final String? cefrLevel;
  final List<VocabularyTopicSummary> sources;
  bool get previewOnly =>
      collection.previewOnly || sources.any((source) => source.previewOnly);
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
