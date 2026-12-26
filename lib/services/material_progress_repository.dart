import '../core/storage/user_scope.dart';
import '../models/material_progress.dart';
import '../models/roadmap_section_progress.dart';
import '../features/grammar/data/grammar_lessons_repository.dart';
import '../features/skills/writing/data/writing_translation_repository.dart';
import '../models/vocabulary_catalog.dart';
import '../models/user_deck_progress.dart';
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

  /// The same local strict historical-ID scan used by Home. Do not hydrate
  /// catalogs here; availability is verified by the existing SM2 destination.
  Future<int?> readSavedDueCount() async {
    lease.validate();
    try {
      final summary =
          await flashcards.getGlobalDueFlashcardsSummary(strict: true);
      lease.validate();
      return summary.totalDueCount;
    } on UserScopeException {
      rethrow;
    } catch (_) {
      lease.validate();
      return null;
    }
  }

  Future<MaterialProgressSnapshot> load() async {
    lease.validate();
    // Profile validates the local index and private ledger. Its status-based
    // number cannot establish completion of a material's current card IDs.
    var verified = await flashcards.getVerifiedCompletedDeckCount() != null;
    lease.validate();
    // Per-deck answers can exist without a shared PERSONAL checkpoint.
    // Count them once, independently of tracked catalog sessions.
    var completedDecks = 0;
    try {
      completedDecks = await flashcards.completedPersonalDecks();
    } on UserScopeException {
      rethrow;
    } catch (_) {
      verified = false;
    }
    Map<String, UserDeckProgress> decks;
    try {
      decks = await flashcards.getAllDeckProgress(strict: true);
    } on UserScopeException {
      rethrow;
    } catch (_) {
      verified = false;
      // Keep readable lessons accessible even if a sibling row is missing.
      try {
        decks = await flashcards.getAllDeckProgress();
      } on UserScopeException {
        rethrow;
      } catch (_) {
        decks = {};
      }
    }
    final grouped = {
      for (final m in MaterialModule.values) m: <MaterialActivity>[]
    };
    final errors = <MaterialModule, String>{};
    final todayIds = <int>{};
    final now = DateTime.now();
    for (final deck in decks.values) {
      final key = deck.deckId.toUpperCase();
      final personal = key == 'PERSONAL';
      final review = key == 'SM2_REVIEW';
      Map<int, CardLearningStat> stats = {};
      Set<int>? ids;
      try {
        stats = await flashcards.getCardStats(key,
            verifyAnswers: !personal && !review);
        if (!personal && !review) {
          final content = deck.contentWordIds?.toSet();
          if (content != null &&
              content.isNotEmpty &&
              content.length == deck.totalCards &&
              content.length == deck.contentWordIds!.length) {
            ids = content;
          }
        }
      } on UserScopeException {
        rethrow;
      } catch (_) {
        if (!review) verified = false;
      }
      if (!personal && !review && ids == null) verified = false;
      final answered = stats.values
          .where((s) =>
              s.lastReviewedAt != null &&
              (ids == null || ids.contains(s.wordId)))
          .toList();
      if (ids != null &&
          (answered.length < deck.completedCards ||
              answered.any((s) => s.deckId.toUpperCase() != key))) {
        // A saved counter alone cannot replace missing answer evidence.
        verified = false;
        ids = null;
      }
      for (final stat in stats.values) {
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
      if (!personal && !review && complete) ++completedDecks;
      final module = _vocabularyModule(key, deck.catalogCollection);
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
              // A finished original can predate questions added to the pair.
              // Retain its entry, but leave current coverage to the IPA screen.
              status: attempt.completed
                  ? MaterialProgressStatus.unavailable
                  : MaterialProgressStatus.inProgress,
              done: attempt.completed ? null : attempt.answers.length,
              total: attempt.completed ? null : attempt.questionIds.length,
              position: attempt.completed ? null : attempt.cursor + 1,
              note: attempt.completed
                  ? 'Lượt đã lưu: ${attempt.answers.length}/${attempt.questionIds.length} câu đã làm. '
                      'Chưa xác định tiến độ của cặp âm hiện tại.'
                  : null,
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
    final verifiedToday = await flashcards.getVerifiedDailyInteractionCount();
    final dueCards = await readSavedDueCount();
    final target = await flashcards.getSavedTargetBand();
    lease.validate();
    return MaterialProgressSnapshot(
        modules: [
          for (final module in MaterialModule.values)
            MaterialModuleProgress(module, List.unmodifiable(grouped[module]!),
                error: errors[module])
        ],
        targetBand: target,
        dueCards: dueCards,
        reviewedToday: verifiedToday ?? todayIds.length,
        hasCompleteReviewedTodayEvidence: verifiedToday != null,
        completedDecks: completedDecks,
        hasCompleteDeckEvidence: verified);
  }

  /// Read-only overview. An existing activity ledger is not a full catalog.
  /// Return a percentage only when completion IDs and catalog IDs correspond.
  Future<RoadmapProgressSnapshot> loadRoadmapProgress() async {
    lease.validate();
    if (lease.owner == null) return RoadmapProgressSnapshot({});
    final sections = <RoadmapSection, RoadmapSectionProgress>{};

    Future<void> read(
      RoadmapSection section,
      Future<RoadmapSectionProgress> Function() loadSection,
    ) async {
      try {
        sections[section] = await loadSection();
      } on UserScopeException {
        rethrow;
      } catch (_) {
        sections[section] = const RoadmapSectionProgress.readFailed();
      }
      lease.validate();
    }

    Map<String, UserDeckProgress>? decks;
    try {
      decks = await flashcards.getAllDeckProgress(strict: true);
    } on UserScopeException {
      rethrow;
    } catch (_) {
      // Both vocab sections depend on the same progress index.
    }
    lease.validate();
    for (final section in [RoadmapSection.cefr, RoadmapSection.ielts]) {
      final availableDecks = decks;
      await read(section, () async {
        if (availableDecks == null) {
          return const RoadmapSectionProgress.readFailed();
        }
        final seenDecks = <String>{};
        var completed = 0;
        for (final deck in availableDecks.values) {
          final key = deck.deckId.toUpperCase();
          final module = _vocabularyModule(key, deck.catalogCollection);
          if (module?.name != section.name || !seenDecks.add(key)) continue;
          final ids = deck.contentWordIds?.toSet();
          final stats = await flashcards.getCardStats(key, strict: true);
          completed += stats.values
              .where(
                (stat) =>
                    stat.lastReviewedAt != null &&
                    (ids == null || ids.contains(stat.wordId)),
              )
              .length;
        }
        return RoadmapSectionProgress.count(
          RoadmapProgressUnit.deckCards,
          completed,
        );
      });
    }

    await read(RoadmapSection.grammar, () async {
      final done = await RoadmapProgressService().getAllCompletedLessonIds();
      done.removeWhere(
        (id) =>
            id.trim().isEmpty ||
            id == 'sample_a2_comparatives' ||
            id == 'sample-a2-comparatives',
      );
      lease.validate();
      try {
        final lessons = await GrammarLessonsRepository.instance.getAllLessons();
        final ids = lessons
            .map((lesson) => lesson.id)
            .where((id) => id.isNotEmpty)
            .toSet();
        if (ids.isNotEmpty) {
          return RoadmapSectionProgress.count(
            RoadmapProgressUnit.lessons,
            done.intersection(ids).length,
            total: ids.length,
          );
        }
      } on UserScopeException {
        rethrow;
      } catch (_) {
        // Keep the verified local historical count if catalog is unavailable.
      }
      return RoadmapSectionProgress.count(
        RoadmapProgressUnit.lessons,
        done.length,
      );
    });
    await read(RoadmapSection.reading, () async {
      final results = await ReadingProgressService().getAllResults(strict: true);
      final ids = results
          .where(
            (result) =>
                result.testId.trim().isNotEmpty &&
                result.totalQuestions > 0 &&
                result.userAnswers.values.any(
                  (answer) => answer.trim().isNotEmpty,
                ),
          )
          .map((result) => result.testId)
          .toSet();
      return RoadmapSectionProgress.count(
        RoadmapProgressUnit.submittedTests,
        ids.length,
      );
    });
    await read(RoadmapSection.writing, () async {
      final count = await WritingTranslationRepository.instance
          .getTotalCompletedSentences();
      return RoadmapSectionProgress.count(RoadmapProgressUnit.sentences, count);
    });
    if (loadIpa) {
      await read(RoadmapSection.ipa, () async {
        final ipa = IpaProgressService();
        try {
          await ipa.load(synchronize: false);
          if (ipa.localError != null) {
            return const RoadmapSectionProgress.readFailed();
          }
          // Local receipts describe past attempts, not the current catalog.
          // Keep read failures distinct and never preload pairs for this view.
          return const RoadmapSectionProgress.notTracked();
        } finally {
          ipa.dispose();
        }
      });
    }
    // No completion ledger for general Listening or session-only Speaking.
    lease.validate();
    return RoadmapProgressSnapshot(sections);
  }

  static MaterialModule? _vocabularyModule(String key, String? collection) =>
      const ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'].contains(key)
      ? MaterialModule.cefr
      : key.startsWith('IELTS') ||
            const [
              'expandedTopic',
              'ieltsLegacy',
              'ieltsOpen',
            ].contains(collection)
      ? MaterialModule.ielts
      : null;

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
