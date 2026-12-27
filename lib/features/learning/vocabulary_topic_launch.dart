import '../../core/storage/user_scope.dart';
import '../../models/vocabulary_catalog.dart';

/// Transient route payload; never serialized or used as catalog authorization.
/// Keeping the public summary shape preserves existing direct/legacy routes.
final class VocabularyTopicLaunch extends VocabularyTopicSummary {
  VocabularyTopicLaunch(VocabularyTopicSummary summary, this.lease)
      : super(
          collection: summary.collection,
          courseId: summary.courseId,
          lessonId: summary.lessonId,
          title: summary.title,
          orderIndex: summary.orderIndex,
          releaseDescription: summary.releaseDescription,
          cefrLevel: summary.cefrLevel,
          sources: summary.sources,
        );

  final UserLease lease;
}
