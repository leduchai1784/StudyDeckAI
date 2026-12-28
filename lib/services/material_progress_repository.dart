import '../core/storage/user_scope.dart';
import '../models/material_progress.dart';
import '../models/roadmap_section_progress.dart';
import '../features/grammar/data/grammar_lessons_repository.dart';
import '../features/skills/listening/data/dictation_original_practice.dart';
import 'original_practice_profile_repository.dart';
import 'completion_profile_repository.dart';
import '../features/skills/writing/data/writing_translation_repository.dart';
import '../models/vocabulary_catalog.dart';
import '../models/user_deck_progress.dart';
import '../features/skills/reading/services/reading_progress_service.dart';
import '../features/skills/reading/models/reading_cam15_three_pin.dart';
import 'cloud_learning_catalog.dart';
import 'dictation_score_repository.dart';
import 'flashcard_progress_service.dart';
import 'ipa_progress_service.dart';
import 'listening_service.dart';
import 'roadmap_progress_service.dart';
import 'reading_cam15_three_receipts.dart';
import 'reading_full_score_repository.dart';

/// Local read adapter over existing progress services; no catalog preloading,
/// new storage, cloud writes or calculated skill mastery.
class MaterialProgressRepository {
  MaterialProgressRepository(
      {FlashcardProgressService? flashcards,
      CloudLearningCatalog? catalog,
      this.loadIpa = true,
      this.currentIpaCoverage = false,
      this.freshSpeakingCoverage = false,
      this.includeOriginalPractice = false,
      this.currentCatalogOnly = false})
      : flashcards = flashcards ?? FlashcardProgressService(),
        catalog = catalog ?? CloudLearningCatalog.instance;
  final FlashcardProgressService flashcards;
  final CloudLearningCatalog catalog;
  final bool loadIpa;
  final bool currentIpaCoverage;
  final bool freshSpeakingCoverage;
  final bool includeOriginalPractice;
  final bool currentCatalogOnly;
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
    final readingActivities = <String, MaterialActivity>{};
    try {
      for (final result in await ReadingProgressService().getAllResults()) {
        final answeredCount =
            result.userAnswers.values.where((a) => a.trim().isNotEmpty).length;
        readingActivities[result.testId] = MaterialActivity(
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
                'Kết quả đã nộp trên thiết bị; chưa có bản nháp để tiếp tục đúng câu.');
      }
    } on UserScopeException {
      rethrow;
    } catch (_) {
      errors[MaterialModule.reading] = 'Chưa đọc được kết quả Reading.';
    }
    try {
      final exact = await _readExactReadingActivities();
      // A test appears once. Prefer a server receipt, but an answered
      // retake must not erase a previously completed 40-question result.
      for (final entry in exact.activities.entries) {
        final prior = readingActivities[entry.key];
        final priorComplete = prior?.finished == true &&
            prior?.done == 40 && prior?.total == 40;
        if (!priorComplete || entry.value.finished) {
          readingActivities[entry.key] = entry.value;
        }
      }
      if (exact.uncertainIds.any((id) =>
          (readingActivities[id]?.done ?? 0) == 0)) {
        errors[MaterialModule.reading] =
            'Chưa xác định được hoạt động từ kết quả Reading cũ.';
      }
    } on UserScopeException {
      rethrow;
    } catch (_) {
      errors[MaterialModule.reading] = 'Chưa đọc được kết quả Reading.';
    }
    grouped[MaterialModule.reading]!.addAll(readingActivities.values);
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
    ProfileCoverageEvidence? authoredDictation = includeOriginalPractice
        ? const ProfileCoverageEvidence.readFailed()
        : null;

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
        if (currentCatalogOnly) {
          final current = await catalog.currentVocabularyDecks(
              cefr: section == RoadmapSection.cefr)
              .timeout(const Duration(seconds: 20));
          lease.validate();
          final total = current.fold<int>(
              0, (sum, deck) => sum + deck.wordIds.length);
          if (total == 0) return const RoadmapSectionProgress.notTracked();
          var completed = 0;
          for (final source in current) {
            final deck = availableDecks[source.deckId];
            if (deck == null) continue;
            if (source.collection != null &&
                (deck.catalogCollection != source.collection!.name ||
                    deck.catalogLessonId != source.lessonId)) {
              continue;
            }
            final ids = deck.contentWordIds?.toSet();
            // Unbound legacy checkpoints remain in history, not live coverage.
            if (ids == null || ids.length != deck.totalCards ||
                ids.length != deck.contentWordIds!.length) {
              continue;
            }
            final stats = await flashcards.getCardStats(source.deckId,
                verifyInteractionEvidence: true);
            lease.validate();
            completed += stats.values.where((stat) =>
                stat.lastReviewedAt != null &&
                ids.contains(stat.wordId) &&
                source.wordIds.contains(stat.wordId)).length;
          }
          return RoadmapSectionProgress.count(
              RoadmapProgressUnit.deckCards, completed, total: total);
        }
        final seenDecks = <String>{};
        var completed = 0;
        for (final deck in availableDecks.values) {
          final key = deck.deckId.toUpperCase();
          final module = _vocabularyModule(key, deck.catalogCollection);
          if (module?.name != section.name || !seenDecks.add(key)) continue;
          final ids = deck.contentWordIds?.toSet();
          final stats = await flashcards.getCardStats(
            key,
            verifyInteractionEvidence: true,
          );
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
      if (currentCatalogOnly) return const RoadmapSectionProgress.notTracked();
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
                (!currentCatalogOnly || !const {
                  'studydeck-reading-quick-v1',
                  'studydeck-reading-extended-v1',
                  'studydeck-reading-typed-v1',
                }.contains(result.testId)) &&
                result.totalQuestions > 0 &&
                result.userAnswers.values.any(
                  (answer) => answer.trim().isNotEmpty,
                ),
          )
          .map((result) => result.testId)
          .toSet();
      final exact = await _readExactReadingActivities();
      ids.addAll(exact.activities.keys);
      // A legacy zero-score acknowledgement with no answered count cannot
      // establish either an answered attempt or a confirmed blank attempt.
      // Do not publish zero (or a partial total) until that exam is known.
      if (exact.uncertainIds.any((id) => !ids.contains(id))) {
        return const RoadmapSectionProgress.readFailed();
      }
      return RoadmapSectionProgress.count(
        RoadmapProgressUnit.submittedTests,
        ids.length,
      );
    });
    await read(RoadmapSection.writing, () async {
      final count = await WritingTranslationRepository.instance
          .getTotalCompletedSentences(strict: true);
      return RoadmapSectionProgress.count(RoadmapProgressUnit.sentences, count);
    });
    await read(RoadmapSection.dictation, () async {
      final retained = await DictationScoreRepository().readHistory();
      lease.validate();
      final fullyChecked = <String>{};
      final retiredIds = currentCatalogOnly
          ? DictationOriginalPractice.exercises.map((exercise) => exercise.id).toSet()
          : const <String>{};
      for (final receipt in retained) {
        if (retiredIds.contains(receipt.exerciseId)) continue;
        if (receipt.exerciseId != receipt.exerciseId.trim()) {
          throw const FormatException('Invalid Dictation exercise identity');
        }
        if (receipt.checkedCount == receipt.totalCount) {
          fullyChecked.add(receipt.exerciseId);
        }
      }
      if (includeOriginalPractice) {
        // Read once, so the historical and current authored projections
        // cannot observe different snapshots of the same private ledger.
        try {
          authoredDictation = _authoredDictationCoverage(retained);
        } catch (_) {
          authoredDictation = const ProfileCoverageEvidence.readFailed();
        }
      }
      // The strict receipt history keeps at most 20 original sessions.
      // A partial retake adds no completion and cannot erase a retained one.
      return RoadmapSectionProgress.count(
        RoadmapProgressUnit.lessons,
        fullyChecked.length,
      );
    });
    if (loadIpa) {
      await read(RoadmapSection.ipa, () async {
        final ipa = IpaProgressService();
        try {
          final evidence = await ipa.readCompletedOriginalCoverageEvidence();
          final historical = RoadmapSectionProgress.count(
            RoadmapProgressUnit.soundPairs,
            evidence.historicalCount,
          );
          // Home/Roadmap remain local-only. Only the dedicated learning
          // progress screen requests a bounded current IPA catalogue.
          if (!currentIpaCoverage) return historical;
          try {
            final pairs = await ListeningService.effective
                .fetchIpaProgressCatalog(lease);
            lease.validate();
            final done = <String>{};
            for (final original in evidence.attempts) {
              final questions = pairs[original.categoryId];
              if (questions == null ||
                  questions.length != original.questionIds.length) {
                continue;
              }
              final matches = original.questionIds.every((id) {
                final q = questions[id];
                final answer = original.answers[id];
                return q != null &&
                    q.targetWord == original.targetWords[id] &&
                    (answer == q.wordA || answer == q.wordB);
              });
              if (matches) done.add(original.categoryId);
            }
            if (evidence.uncertainPairIds.any(
                (id) => pairs.containsKey(id) && !done.contains(id))) {
              return historical;
            }
            return RoadmapSectionProgress.count(
              RoadmapProgressUnit.soundPairs,
              done.length,
              total: pairs.length,
            );
          } on UserScopeException {
            rethrow;
          } catch (_) {
            // Offline/partial/changed metadata is historical count only.
            return historical;
          }
        } finally {
          ipa.dispose();
        }
      });
    }
    // No completion ledger for general Listening or session-only Speaking.
    // Separately authored practice has independent versioned local receipts.
    final originals = includeOriginalPractice
        ? await OriginalPracticeProfileRepository(lease: lease).readCoverage()
        : const <OriginalPracticeSection, ProfileCoverageEvidence>{};
    final completionRepository = CompletionProfileRepository(lease: lease);
    final CompletionProfileSnapshot? completion;
    if (currentCatalogOnly) {
      completion = CompletionProfileSnapshot(
        speaking: await completionRepository.readCurrentSpeaking(
            refreshCatalog: freshSpeakingCoverage),
        shadowing: const ProfileCoverageEvidence.notTracked(),
        writing: const ProfileCoverageEvidence.notTracked(),
        currentTask2: await completionRepository.readCurrentWritingTask2(),
      );
    } else {
      completion = includeOriginalPractice ? await completionRepository.read() : null;
    }
    lease.validate();
    return RoadmapProgressSnapshot(sections,
        originalPractice: originals, completion: completion,
        authoredDictation: authoredDictation);
  }

  /// Each exact authored theme contributes the checked count of its latest
  /// retained original attempt. Match the library's latest/tie policy; never
  /// combine retries, fall back to an older compatible receipt, or treat
  /// correct answers as completion. A full 20-row ledger cannot prove a
  /// missing theme is unstarted because an earlier attempt may be evicted.
  static ProfileCoverageEvidence _authoredDictationCoverage(
      List<DictationPracticeScore> retained) {
    final exercises = DictationOriginalPractice.exercises;
    final ids = exercises.map((exercise) => exercise.id).toSet();
    if (exercises.isEmpty || ids.length != exercises.length ||
        exercises.any((exercise) =>
            dictationExerciseFingerprint(exercise) == null)) {
      throw const FormatException('Invalid authored Dictation manifest');
    }

    final now = DateTime.now().toUtc();
    final total = exercises.fold<int>(
        0, (count, exercise) => count + exercise.sentences.length);
    var checked = 0;
    var unknown = false;
    for (final exercise in exercises) {
      // The strict repository returns newest first.
      final attempts =
          retained.where((receipt) => receipt.exerciseId == exercise.id);
      final latest = attempts.firstOrNull;
      if (latest == null) {
        if (retained.length >= DictationScoreRepository.historyLimit) {
          unknown = true;
        }
        continue;
      }
      final tied = attempts.skip(1).any((receipt) =>
          receipt.completedAt == latest.completedAt &&
          receipt.attemptId != latest.attemptId);
      if (tied || latest.completedAt.isAfter(now) ||
          !latest.matchesExercise(exercise)) {
        unknown = true;
        continue;
      }
      checked += latest.checkedCount;
    }
    if (unknown) {
      // A positive lower bound remains useful, but absence of evidence
      // must not masquerade as a verified zero or a current fraction.
      return checked == 0
          ? const ProfileCoverageEvidence.notTracked()
          : ProfileCoverageEvidence.count(checked);
    }
    return ProfileCoverageEvidence.count(checked, total: total);
  }

  /// Read acknowledged server results separately from the old local result
  /// cache. The ID is the pinned canonical exam, not an attempt ID. A blank
  /// submission earns no study coverage and replay cannot create another test.
  Future<({Map<String, MaterialActivity> activities, Set<String> uncertainIds})>
      _readExactReadingActivities() async {
    lease.validate();
    final full = await ReadingFullScoreRepository(scope: lease.scope)
        .readReceipts();
    lease.validate();
    final candidate = await Cam15ThreeReceipts(scope: lease.scope).read();
    lease.validate();
    final activities = <String, MaterialActivity>{};
    final uncertainIds = <String>{};

    MaterialActivity activity({
      required String id,
      required String title,
      required int? answered,
      required DateTime receivedAt,
    }) =>
        MaterialActivity(
          id: id,
          title: title,
          module: MaterialModule.reading,
          status: answered == 40
              ? MaterialProgressStatus.completed
              : MaterialProgressStatus.unavailable,
          done: answered,
          total: 40,
          updatedAt: receivedAt,
          note: answered == null
              ? 'Kết quả máy chủ đã chấm; bản lưu cũ chưa ghi số câu trả lời.'
              : 'Lượt đã nộp có câu trả lời, lưu kết quả máy chủ trên thiết bị.',
        );

    // A positive score on an old receipt proves at least one answer but not
    // the exact number. Do not invent answered counts or current coverage.
    // Cumulative activity coverage uses a confirmed full attempt if retained;
    // later partial/blank retakes do not turn a completed exam into unfinished.
    final fullAnswered =
        full.where((row) => row.answeredCount == 40).firstOrNull ??
        full.where((row) => row.answeredCount != null
            ? row.answeredCount! > 0
            : row.correct > 0).firstOrNull;
    if (fullAnswered != null) {
      activities[ReadingFullPracticeScore.testId] = activity(
        id: ReadingFullPracticeScore.testId,
        title: 'Cambridge 15 Test 4',
        answered: fullAnswered.answeredCount,
        receivedAt: fullAnswered.receivedAt,
      );
    } else if (full.any((row) => row.answeredCount == null)) {
      uncertainIds.add(ReadingFullPracticeScore.testId);
    }
    final candidateAnswered =
        candidate.where((row) => row.answered == 40).firstOrNull ??
        candidate.where((row) => row.answered > 0).firstOrNull;
    if (candidateAnswered != null) {
      activities[ReadingCam15ThreePin.testId] = activity(
        id: ReadingCam15ThreePin.testId,
        title: 'Cambridge 15 Test 3',
        answered: candidateAnswered.answered,
        receivedAt: candidateAnswered.receivedAt,
      );
    }
    return (activities: activities, uncertainIds: uncertainIds);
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
