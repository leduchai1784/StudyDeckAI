import '../core/storage/user_scope.dart';
import '../models/material_progress.dart';
import '../models/vocabulary_catalog.dart';
import '../features/skills/reading/services/reading_progress_service.dart';
import 'cloud_learning_catalog.dart';
import 'flashcard_progress_service.dart';
import 'ipa_progress_service.dart';
import 'roadmap_progress_service.dart';

/// Local read adapter over existing progress services; no catalog preloading,
/// new storage, cloud writes or calculated skill mastery.
class MaterialProgressRepository {
  MaterialProgressRepository(
      {FlashcardProgressService? flashcards,
      CloudLearningCatalog? catalog,
      this.loadIpa = true})
      : flashcards = flashcards ?? FlashcardProgressService(),
        catalog = catalog ?? CloudLearningCatalog.instance;
  final FlashcardProgressService flashcards;
  final CloudLearningCatalog catalog;
  final bool loadIpa;
  final lease = UserScope.instance.capture();

  Future<MaterialProgressSnapshot> load() async {
    lease.validate();
    final decks = await flashcards.getAllDeckProgress();
    final grouped = {
      for (final m in MaterialModule.values) m: <MaterialActivity>[]
    };
    final errors = <MaterialModule, String>{};
    final dueIds = <int>{}, todayIds = <int>{};
    final now = DateTime.now();
    var completedDecks = 0;
    for (final deck in decks.values) {
      final stats = await flashcards.getCardStats(deck.deckId);
      final ids = deck.contentWordIds?.toSet();
      final answered = stats.values
          .where((s) =>
              s.lastReviewedAt != null &&
              (ids == null || ids.contains(s.wordId)))
          .toList();
      for (final stat in stats.values) {
        if (stat.nextReviewDue?.isAfter(now) == false) dueIds.add(stat.wordId);
        final date = stat.lastReviewedAt?.toLocal();
        if (date != null &&
            date.year == now.year &&
            date.month == now.month &&
            date.day == now.day) {
          todayIds.add(stat.wordId);
        }
      }
      // Historical max-index counters cannot establish answered-card counts.
      final done = ids == null ? null : answered.length.clamp(0, ids.length);
      final total = ids?.length;
      final complete =
          done != null && total != null && total > 0 && done == total;
      if (complete) ++completedDecks;
      final key = deck.deckId.toUpperCase();
      final module = const ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'].contains(key)
          ? MaterialModule.cefr
          : key.startsWith('IELTS') ||
                  const ['expandedTopic', 'ieltsLegacy', 'ieltsOpen']
                      .contains(deck.catalogCollection)
              ? MaterialModule.ielts
              : null;
      if (module == null) continue;
      grouped[module]!.add(MaterialActivity(
          id: key,
          module: module,
          title:
              deck.title ?? (module == MaterialModule.cefr ? 'CEFR $key' : key),
          status: complete
              ? stats.values.any((s) => s.nextReviewDue?.isAfter(now) == false)
                  ? MaterialProgressStatus.reviewDue
                  : MaterialProgressStatus.completed
              : done == null
                  ? MaterialProgressStatus.unavailable
                  : done > 0
                      ? MaterialProgressStatus.inProgress
                      : MaterialProgressStatus.notStarted,
          done: done,
          total: total,
          position: deck.lastStudiedIndex + 1,
          updatedAt: deck.lastStudiedAt,
          deck: deck,
          note: done == null
              ? 'Bản lưu cũ chỉ có vị trí. Mở bài để kiểm tra lại nội dung và tiến độ.'
              : null));
    }
    try {
      for (final id
          in await RoadmapProgressService().getAllCompletedLessonIds()) {
        if (id == 'sample_a2_comparatives') continue;
        grouped[MaterialModule.grammar]!.add(MaterialActivity(
            id: id,
            module: MaterialModule.grammar,
            title: id,
            status: MaterialProgressStatus.completed,
            done: 1,
            total: 1,
            note:
                'Bài đã ghi nhận hoàn tất. Chưa có checkpoint từng câu để khôi phục.'));
      }
    } catch (_) {
      errors[MaterialModule.grammar] = 'Chưa đọc được tiến độ ngữ pháp.';
    }
    try {
      for (final result in await ReadingProgressService().getAllResults()) {
        final answeredCount =
            result.userAnswers.values.where((a) => a.trim().isNotEmpty).length;
        grouped[MaterialModule.reading]!.add(MaterialActivity(
            id: result.testId,
            module: MaterialModule.reading,
            title: result.testTitle,
            status: result.totalQuestions > 0 &&
                    answeredCount == result.totalQuestions
                ? MaterialProgressStatus.completed
                : MaterialProgressStatus.unavailable,
            done: answeredCount,
            total: result.totalQuestions,
            updatedAt: result.completedAt,
            note:
                'Kết quả đã nộp trên thiết bị; chưa có bản nháp để tiếp tục đúng câu.'));
      }
    } catch (_) {
      errors[MaterialModule.reading] = 'Chưa đọc được kết quả Reading.';
    }
    if (loadIpa) {
      IpaProgressService? ipa;
      try {
        ipa = IpaProgressService();
        await ipa.load(synchronize: false); // Existing local outbox only.
        if (ipa.localError != null) {
          throw const FormatException('IPA local read');
        }
        final seenCategories = <String>{};
        for (final attempt in ipa.attempts) {
          // Wrong-only retries are review activity, never extra lessons. Track
          // the newest original practice for each actual sound pair.
          if (attempt.parentId != null ||
              !seenCategories.add(attempt.categoryId)) {
            continue;
          }
          grouped[MaterialModule.listening]!.add(MaterialActivity(
              id: attempt.id,
              module: MaterialModule.listening,
              title: 'Phân biệt âm IPA · ${attempt.categoryId}',
              status: attempt.completed
                  ? MaterialProgressStatus.completed
                  : MaterialProgressStatus.inProgress,
              done: attempt.answers.length,
              total: attempt.questionIds.length,
              position: attempt.cursor + 1,
              updatedAt: attempt.completedAt ?? attempt.startedAt,
              ipaCategoryId: attempt.categoryId,
              syncLabel: ipa.message(attempt.id)));
        }
      } catch (_) {
        errors[MaterialModule.listening] = 'Chưa đọc được tiến độ IPA.';
      } finally {
        ipa?.dispose();
      }
    }
    final target = await flashcards.getSavedTargetBand();
    lease.validate();
    return MaterialProgressSnapshot(
        modules: [
          for (final module in MaterialModule.values)
            MaterialModuleProgress(module, List.unmodifiable(grouped[module]!),
                error: errors[module])
        ],
        targetBand: target,
        dueCards: dueIds.length,
        reviewedToday: todayIds.length,
        completedDecks: completedDecks);
  }

  /// Resolve ONLY the requested topic through the existing current publication
  /// gate. No payload snapshot is stored and no stale approval unlocks study.
  Future<Map<String, dynamic>> vocabularyTopic(
      MaterialActivity activity) async {
    lease.validate();
    final deck = activity.deck!;
    VocabularyTopicSummary? summary;
    if (activity.module == MaterialModule.cefr) {
      final page = await catalog.combinedCefrPage();
      summary = page.items
          .where((s) => s.cefrLevel == deck.deckId.toUpperCase())
          .firstOrNull;
    } else if (deck.catalogCollection != null && deck.catalogLessonId != null) {
      final collection = VocabularyCollection.values
          .where((c) => c.name == deck.catalogCollection)
          .firstOrNull;
      if (collection != null && !collection.isCefr) {
        var offset = 0;
        do {
          final page = await catalog.vocabularyPage(collection, offset: offset);
          summary = page.items
              .where((s) => s.lessonId == deck.catalogLessonId)
              .firstOrNull;
          if (summary != null || page.nextOffset == null) break;
          offset = page.nextOffset!;
        } while (offset < 1000);
      }
    }
    if (summary == null) {
      throw const FormatException(
          'Chưa có liên kết học liệu đã xác minh. Mở bài từ Học tập một lần để liên kết lại.');
    }
    final topic = await catalog.vocabularyTopic(summary);
    lease.validate();
    if (topic['id'].toString().toUpperCase() != activity.id ||
        topic['catalog_preview'] == true) {
      throw const FormatException(
          'Học liệu chưa được phép học hoặc nội dung đã thay đổi.');
    }
    return topic;
  }
}
