import '../core/network/supabase_service.dart';
import '../core/storage/user_scope.dart';
import '../core/storage/user_scoped_storage.dart';
import '../features/grammar/data/grammar_lessons_repository.dart';
import '../features/grammar/models/grammar_lesson_model.dart';
import 'cloud_learning_catalog.dart';
import 'entry_check_recommendation.dart';
import 'first_lesson_service.dart';
import 'grammar_nouns_assessment_service.dart';
import 'grammar_remaining_assessment_service.dart';
import 'grammar_score_repository.dart';
import 'practice_review_deadline.dart';

typedef GrammarReviewHistoryReader = Future<List<GrammarPracticeScore>>
    Function();
typedef GrammarReviewCatalogReader = Future<List<Map<String, dynamic>>>
    Function();
typedef GrammarReviewModelsReader = Future<List<GrammarLessonModel>>
    Function();
typedef GrammarReviewSectionCheck = Future<void> Function(
    String lessonId, GrammarSubTopic section);

/// A recent acknowledged server-exact Grammar section receipt can suggest a
/// review of that exact section. No estimate of CEFR/IELTS, no attempt start,
/// no score/checkpoint writes. Shared optional-review deadline is supplied by
/// the caller and includes every catalog and current release check.
class GrammarReviewRecommendation {
  GrammarReviewRecommendation({
    UserScope? scope,
    bool cloudEnabled = CloudLearningCatalog.enabled,
    GrammarReviewHistoryReader? readHistory,
    GrammarReviewCatalogReader? readCatalog,
    GrammarReviewModelsReader? readModels,
    GrammarReviewSectionCheck? checkSection,
  })  : _lease = (scope ?? UserScope.instance).capture(),
        _cloudEnabled = cloudEnabled,
        _readHistory = readHistory ??
            GrammarScoreRepository(storage: UserScopedStorage(scope: scope))
                .readHistory,
        _readCatalog = readCatalog ??
            (() => CloudLearningCatalog.instance.load('grammar')),
        _readModels = readModels ??
            GrammarLessonsRepository.instance.getAllLessons,
        _checkSection = checkSection ??
            ((lessonId, section) {
              final client = SupabaseService.instance.client;
              if (GrammarNounsAssessmentService.supports(lessonId, section.id)) {
                return GrammarNounsAssessmentService(client, scope: scope)
                    .checkSection(lessonId, section);
              }
              if (GrammarRemainingAssessmentService.supports(
                  lessonId, section.id)) {
                return GrammarRemainingAssessmentService(client, scope: scope)
                    .checkSection(lessonId, section);
              }
              throw const FormatException('Unsupported exact Grammar section');
            });

  final UserLease _lease;
  final bool _cloudEnabled;
  final GrammarReviewHistoryReader _readHistory;
  final GrammarReviewCatalogReader _readCatalog;
  final GrammarReviewModelsReader _readModels;
  final GrammarReviewSectionCheck _checkSection;
  static const recentWindow = Duration(days: 14);
  static final _uuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');

  static Map<String, int>? _manifest(String lessonId) =>
      lessonId == GrammarNounsAssessmentService.lessonId
          ? GrammarNounsAssessmentService.sectionCounts
          : GrammarRemainingAssessmentService.sectionCounts[lessonId];

  /// Latest receipt for each exact section, then most recent missed round.
  /// Never aggregate or compare ratios of heterogeneous practice exercises.
  Future<GrammarPracticeScore?> readCandidate(
      PracticeReviewDeadline deadline, DateTime now) async {
    if (!_cloudEnabled || _lease.owner == null || !_lease.isCurrent) {
      return null;
    }
    final rows = await deadline.run(_readHistory);
    _lease.validate(writing: true);
    if (rows.length > GrammarScoreRepository.historyLimit ||
        deadline.expired) {
      return null;
    }
    final ordered = rows.toList()..sort((a, b) {
        final date = b.receivedAt.compareTo(a.receivedAt);
        return date != 0 ? date : b.attemptId.compareTo(a.attemptId);
      });
    final ids = <String>{};
    final latest = <(String, String), GrammarPracticeScore>{};
    final tied = <(String, String)>{};
    for (final row in ordered) {
      if (!ids.add(row.attemptId)) return null;
      if (!row.hasExactSection) continue;
      final key = (row.lessonId!, row.subtopicId!);
      final prior = latest[key];
      if (prior == null) {
        latest[key] = row;
      } else if (prior.receivedAt == row.receivedAt &&
          (prior.correct != row.correct || prior.total != row.total ||
              prior.contentFingerprint != row.contentFingerprint)) {
        tied.add(key);
      }
    }
    for (final entry in latest.entries) {
      final row = entry.value;
      if (tied.contains(entry.key) ||
          !_uuid.hasMatch(row.attemptId) ||
          row.receivedAt.isAfter(now) ||
          row.receivedAt.isBefore(now.subtract(recentWindow)) ||
          row.total - row.correct < 2 ||
          _manifest(entry.key.$1)?[entry.key.$2] != row.total) {
        continue;
      }
      return row;
    }
    return null;
  }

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

  static bool _matchesManifest(
      GrammarLessonModel model, Map<String, int> manifest) {
    if (model.subtopics.length != manifest.length) return false;
    final expected = manifest.keys.toList(growable: false);
    for (var i = 0; i < expected.length; i++) {
      final section = model.subtopics[i];
      if (section.id != expected[i] ||
          section.questions.length != manifest[section.id]) {
        return false;
      }
    }
    return true;
  }

  static bool _matchesReceipt(GrammarSubTopic section, GrammarPracticeScore score) =>
      section.id == score.subtopicId &&
      section.title.trim().isNotEmpty &&
      section.questions.length == score.total &&
      section.questions.map((q) => q.id).toSet().length == score.total &&
      section.questions.every((q) => q.id.trim().isNotEmpty &&
          q.questionText.trim().isNotEmpty &&
          q.options.length >= 2 &&
          q.options.every((option) => option.trim().isNotEmpty) &&
          !q.hasAnswerKey) &&
      grammarSectionFingerprint(section) == score.contentFingerprint;

  Future<EntryCheckRecommendation?> resolve(
      GrammarPracticeScore score, PracticeReviewDeadline deadline, {
      DateTime Function()? now,
  }) async {
    if (!_cloudEnabled || !_lease.isCurrent || _lease.owner == null ||
        !score.hasExactSection) {
      return null;
    }
    final lessonId = score.lessonId!;
    final sectionId = score.subtopicId!;
    final manifest = _manifest(lessonId);
    if (manifest == null || manifest[sectionId] != score.total) return null;

    // Read the existing key-free public projection. Pending/reference status
    // is deliberately not an expert approval: the actual exact self-practice
    // release/access gate below is authoritative for this review route.
    final rows = await deadline.run(_readCatalog);
    _lease.validate(writing: true);
    final rowsForLesson = rows.where((row) => row['id'] == lessonId).toList();
    if (rowsForLesson.length != 1) return null;
    final row = rowsForLesson.single;
    if (row['title'] is! String ||
        (row['title'] as String).trim().isEmpty ||
        row['review_status'] == 'rejected' ||
        row['subtopics'] is! List) {
      return null;
    }
    final publicModel = GrammarLessonModel.fromJson(row);
    if (!_matchesManifest(publicModel, manifest)) return null;
    final index = publicModel.subtopics.indexWhere((sub) => sub.id == sectionId);
    if (index < 0) return null;
    final rawSection = (row['subtopics'] as List)[index];
    if (rawSection is! Map ||
        rawSection['review_status'] == 'rejected' ||
        rawSection['questions'] is! List ||
        !_keyFree(rawSection['questions']) ||
        (rawSection['questions'] as List).any((q) =>
            q is! Map || q['review_status'] == 'rejected')) {
      return null;
    }
    final section = publicModel.subtopics[index];
    if (!_matchesReceipt(section, score)) return null;

    // The destination uses this repository's model/index, which may already
    // be cached. Do not suggest a wrong index on an ambiguous or stale model.
    final models = await deadline.run(_readModels);
    _lease.validate(writing: true);
    final matches = models.where((lesson) =>
        lesson.id == lessonId || lesson.slug == lessonId).toList();
    if (matches.length != 1 ||
        matches.single.id != lessonId ||
        !_matchesManifest(matches.single, manifest) ||
        !_matchesReceipt(matches.single.subtopics[index], score)) {
      return null;
    }

    // Read-only dedicated RPC revalidates current manifest/catalog pins,
    // exact ordered questions, release enabled and this user's audience.
    // Missing RPC, disabled/revoked release, drift or timeout all fail closed.
    await deadline.run(() => _checkSection(lessonId, section));
    _lease.validate(writing: true);
    if (deadline.expired) return null;

    // A same-owner acknowledged result can arrive while the public/release
    // check is in flight. Reuse the local candidate policy and original shared
    // deadline; no new catalog read, provider call or score write.
    final latest = await readCandidate(
        deadline, (now ?? DateTime.now)().toUtc());
    _lease.validate(writing: true);
    if (deadline.expired ||
        latest == null ||
        latest.attemptId != score.attemptId ||
        latest.lessonId != score.lessonId ||
        latest.subtopicId != score.subtopicId ||
        latest.contentFingerprint != score.contentFingerprint ||
        latest.correct != score.correct ||
        latest.total != score.total ||
        latest.receivedAt != score.receivedAt) {
      return null;
    }
    return EntryCheckRecommendation(
      FirstLessonSuggestion(
        id: lessonId,
        title: section.title,
        route: '/grammar/lesson',
        extra: {'lessonId': lessonId, 'initialSubtopicIndex': index},
      ),
      'Lần làm bài Ngữ pháp gần đây, bạn đúng '
      '${score.correct}/${score.total} câu ở phần “${section.title}”. '
      'Xem lại lý thuyết và bài tập của phần này.',
    );
  }
}
