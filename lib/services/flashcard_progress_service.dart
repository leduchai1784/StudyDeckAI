import 'dart:convert';
import 'dart:math';
import '../core/storage/user_scoped_storage.dart';
import '../core/storage/user_scope.dart';
import '../models/edu_word.dart';
import '../models/user_deck_progress.dart';
import '../models/user_custom_deck.dart';

class FlashcardDueSummary {
  final int unmasteredCount;
  final int periodicDueCount;
  final int totalDueCount;
  final List<EduWord> dueWords;
  final List<int> orderedIds;
  final String statusMessage;

  const FlashcardDueSummary({
    required this.unmasteredCount,
    required this.periodicDueCount,
    required this.totalDueCount,
    required this.dueWords,
    this.orderedIds = const [],
    required this.statusMessage,
  });
}

/// A current, exact personal-deck checkpoint. Never derived from the shared
/// PERSONAL aggregate, whose last index may belong to a different deck.
class PersonalDeckResume {
  PersonalDeckResume({
    required this.deckId,
    required this.title,
    required this.lease,
    required this.wordId,
    required this.index,
    required List<EduWord> words,
    this.viewedAt,
  }) : words = List.unmodifiable(words);

  final String deckId, title;
  final UserLease lease;
  final int wordId, index;
  final List<EduWord> words;
  final DateTime? viewedAt;
}

class PersonalHomeResume {
  const PersonalHomeResume({this.latest, this.needsSelection = false});
  final PersonalDeckResume? latest;
  final bool needsSelection;
}

class FlashcardProgressService {
  FlashcardProgressService({DateTime Function()? now})
      : _now = now ?? DateTime.now;

  final DateTime Function() _now;
  final UserScopedStorage _storage = UserScopedStorage();
  static const String _customWordsKey = 'studydeck_custom_flashcards_v1';
  static const String _customDecksKey = 'studydeck_custom_decks_v1';
  static const String _masteredPrefix = 'studydeck_mastered_words_';
  static const String _favoritesKey = 'studydeck_favorite_word_ids_v1';
  static const String _deckProgressPrefix = 'studydeck_deck_progress_v1_';
  static const String _allTrackedDecksKey = 'studydeck_all_tracked_deck_ids_v1';
  static const String _cardStatsPrefix = 'studydeck_card_stats_v1_';
  static const String _quizResultsPrefix = 'studydeck_quiz_results_v1_';

  /// One existing owner-scoped preferences transaction for a study response.
  /// Self-rating stays local; it is not a trusted assessment/server event.
  Future<void> recordStudyResponse(
          {required EduWord word,
          required String deckId,
          required int totalCards,
          required int cardIndex,
          required bool isMastered,
          required bool studyMode,
          Set<int>? personalWordIds,
          required bool completesSession}) =>
      _storage.run(() async {
        if (studyMode && deckId == 'PERSONAL' && personalWordIds != null) {
          if (!personalWordIds.contains(word.id) ||
              personalWordIds.length != totalCards) {
            throw const FormatException('Invalid personal deck response');
          }
          await _recordPersonalAnswer(word, personalWordIds);
        }
        final target = (word.customDeckId?.isNotEmpty == true)
            ? word.customDeckId!
            : word.level.isNotEmpty
                ? word.level
                : deckId;
        await updateCardAnswerGlobal(word.id, isMastered,
            targetDeckId: target, sessionDeckId: deckId);
        if (studyMode) {
          await recordDeckCardStudied(deckId, totalCards, cardIndex, isMastered,
              personalWordIds: personalWordIds);
        }
        if (!studyMode) {
          // An answered review card is activity even if the learner exits
          // before finishing a session with a tracked deck.
          await recordTodayStudyActivity();
        }
        if (completesSession) {
          if (studyMode &&
              (await getDeckProgress(deckId))?.status == DeckStatus.completed) {
            await recordDeckCompletion(deckId, totalCards,
                preservePosition: personalWordIds != null);
          } else if (!studyMode) {
            await incrementDeckReviewCount(deckId);
          }
        }
      });

  // ==========================================
  // 1. DECK PROGRESS PERSISTENCE
  // ==========================================

  Future<UserDeckProgress?> getDeckProgress(String deckId) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final jsonStr =
          prefs.getString('$_deckProgressPrefix${deckId.toUpperCase()}');
      if (jsonStr == null || jsonStr.isEmpty) return null;
      try {
        final map = jsonDecode(jsonStr) as Map<String, dynamic>;
        return UserDeckProgress.fromJson(map);
      } catch (_) {
        return null;
      }
    });
  }

  Future<void> saveDeckProgress(UserDeckProgress progress) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final key = '$_deckProgressPrefix${progress.deckId.toUpperCase()}';
      await prefs.setString(key, jsonEncode(progress.toJson()));

      // Add to tracked decks list
      final trackedDecks = prefs.getStringList(_allTrackedDecksKey) ?? [];
      final upperId = progress.deckId.toUpperCase();
      if (!trackedDecks.contains(upperId)) {
        trackedDecks.add(upperId);
        await prefs.setStringList(_allTrackedDecksKey, trackedDecks);
      }
    });
  }

  Future<Map<String, UserDeckProgress>> getAllDeckProgress({
    bool strict = false,
  }) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final trackedDecks = prefs.getStringList(_allTrackedDecksKey) ?? [];
      final Map<String, UserDeckProgress> result = {};

      for (final deckId in trackedDecks) {
        final jsonStr = prefs.getString('$_deckProgressPrefix$deckId');
        if (jsonStr != null && jsonStr.isNotEmpty) {
          try {
            final map = jsonDecode(jsonStr) as Map<String, dynamic>;
            result[deckId] = UserDeckProgress.fromJson(map);
          } catch (_) {
            if (strict) rethrow;
          }
        } else if (strict) {
          throw const FormatException('Missing tracked deck');
        }
      }
      return result;
    });
  }

  // Separate from the tracked PERSONAL aggregate: browsing never contributes
  // evidence and stats keyed by word ID alone can span multiple decks.
  static const _personalAnswersKey = 'studydeck_personal_answers_v1';

  Future<Map<String, _PersonalAnswers>> _personalAnswers() async {
    final raw = (await _storage.open()).getString(_personalAnswersKey);
    if (raw != null) {
      final records = jsonDecode(raw) as Map<String, dynamic>;
      return records
          .map((id, data) => MapEntry(id, _PersonalAnswers.fromJson(data)));
    }

    // Before the first new answer, accept historical membership only when
    // every ID occurs exactly once and describes one entire current deck.
    // Never infer a position, use a title, or trust a max-index counter.
    final legacy = await getDeckProgress('PERSONAL');
    final ids = legacy?.contentWordIds;
    if (ids == null || ids.isEmpty || ids.toSet().length != ids.length) {
      return {};
    }
    final members = ids.toSet();
    final words = await getCustomWords();
    final matching = words.where((word) => members.contains(word.id)).toList();
    if (matching.length != members.length ||
        matching.map((word) => word.id).toSet().length != members.length) {
      return {};
    }
    final id = matching.first.customDeckId ?? 'default_personal';
    if (id.isEmpty ||
        words.any((word) =>
            ((word.customDeckId ?? 'default_personal') == id) !=
            members.contains(word.id))) {
      return {};
    }
    final stats = await getCardStats('PERSONAL');
    final answered = members
        .where((wordId) => stats[wordId]?.lastReviewedAt != null)
        .toSet();
    return {id: _PersonalAnswers(members, answered)};
  }

  Future<void> _recordPersonalAnswer(EduWord word, Set<int> members) async {
    final id = word.customDeckId ?? 'default_personal';
    final records = await _personalAnswers();
    final answers = records[id]?.answered.intersection(members) ?? <int>{};
    records[id] = _PersonalAnswers(members, answers..add(word.id));
    await (await _storage.open())
        .setString(_personalAnswersKey, jsonEncode(records));
  }

  // Mirror getCustomDecks' implicit default without creating metadata.
  Future<Set<String>> _personalDeckIds() async {
    final raw = (await _storage.open()).getString(_customDecksKey);
    if (raw == null || raw.isEmpty) return {'default_personal'};
    try {
      final decks = jsonDecode(raw) as List;
      if (decks.isEmpty) return {'default_personal'};
      return decks
          .map((item) =>
              UserCustomDeck.fromJson(item as Map<String, dynamic>).id)
          .where((id) => id.isNotEmpty)
          .toSet();
    } catch (_) {
      return {};
    }
  }

  Future<int> completedPersonalDecks() => _storage.run(() async {
        if (_storage.lease.owner == null) return 0;
        final ids = await _personalDeckIds();
        final current = <String, Set<int>>{};
        for (final word in await getCustomWords()) {
          final id = word.customDeckId ?? 'default_personal';
          if (ids.contains(id)) (current[id] ??= <int>{}).add(word.id);
        }
        final records = await _personalAnswers();
        return current.entries
            .where((deck) =>
                records[deck.key]?.answered.containsAll(deck.value) ?? false)
            .length;
      });

  /// Profile counts real personal decks individually. PERSONAL is a shared
  /// study-session aggregate, not a separate deck; review sessions are not
  /// new decks either.
  Future<int> completedDeckCount() => _storage.run(() async {
        final tracked = await getAllDeckProgress();
        final catalog = tracked.entries.where((entry) =>
            entry.key.toUpperCase() != 'PERSONAL' &&
            entry.key.toUpperCase() != 'SM2_REVIEW' &&
            entry.value.status == DeckStatus.completed).length;
        return catalog + await completedPersonalDecks();
      });

  /// Read-only Profile count. A missing tracked row can also be a legacy
  /// reset: without a marker, neither zero nor a partial count is reliable.
  Future<int?> getVerifiedCompletedDeckCount() async {
    _storage.lease.validate();
    if (_storage.lease.owner == null) return null;
    try {
      final count = await _storage.run(() async {
        final prefs = await _storage.open();
        final tracked = prefs.getStringList(_allTrackedDecksKey) ?? [];
        final seen = <String>{};
        var completed = 0;
        for (final id in tracked) {
          if (id == 'PERSONAL' || id == 'SM2_REVIEW') continue;
          if (id.isEmpty || id != id.trim().toUpperCase() || !seen.add(id)) {
            throw const FormatException('Ambiguous tracked deck');
          }
          final raw = prefs.getString('$_deckProgressPrefix$id');
          if (raw == null) throw const FormatException('Missing tracked deck');
          final row = jsonDecode(raw) as Map<String, dynamic>;
          final total = row['total_cards'] as int;
          final done = row['completed_cards'] as int;
          final status = DeckStatus.values.byName(row['status'] as String);
          final progress = row['progress'] as num?;
          if ((row['deck_id'] as String).toUpperCase() != id ||
              (row['review_count'] as int? ?? 0) < 0 ||
              (progress != null &&
                  (!progress.isFinite || progress < 0 || progress > 100)) ||
              total < 0 ||
              done < 0 ||
              done > total ||
              (status == DeckStatus.completed &&
                  (total == 0 || done != total)) ||
              (status == DeckStatus.notStarted && done != 0) ||
              (status == DeckStatus.inProgress && done == total && total > 0)) {
            throw const FormatException('Inconsistent deck progress');
          }
          if (status == DeckStatus.completed) completed++;
        }
        for (final key in prefs
            .getKeys()
            .where((k) => k.startsWith(_deckProgressPrefix))) {
          final id = key.substring(_deckProgressPrefix.length);
          if (id != 'PERSONAL' && id != 'SM2_REVIEW' && !seen.contains(id)) {
            throw const FormatException('Unindexed deck progress');
          }
        }
        return completed + _verifiedPersonalCount(prefs);
      });
      _storage.lease.validate(writing: true);
      return count;
    } on UserScopeException {
      rethrow;
    } catch (_) {
      _storage.lease.validate(writing: true);
      return null;
    }
  }

  static int _verifiedPersonalCount(ScopedPreferences prefs) {
    final metadata = prefs.getString(_customDecksKey);
    final current = <String, Set<int>>{};
    final decks = metadata == null ? const [] : jsonDecode(metadata) as List;
    // Match getCustomDecks without recreating metadata on a read.
    if (decks.isEmpty) {
      current['default_personal'] = {};
    } else {
      for (final row in decks) {
        final id = row['id'] as String;
        if (id.trim().isEmpty ||
            current.containsKey(id) ||
            (row['name'] != null && row['name'] is! String) ||
            (row['created_at'] != null &&
                DateTime.tryParse(row['created_at'] as String) == null)) {
          throw const FormatException('Ambiguous personal deck');
        }
        current[id] = {};
      }
    }
    final seen = <int>{};
    final retired = <int>{};
    final rawWords = prefs.getString(_customWordsKey);
    for (final row in jsonDecode(rawWords ?? '[]') as List) {
      final id = row['id'] as int;
      final deck = EduWord.fromJson(row).customDeckId ?? 'default_personal';
      if (deck.trim().isEmpty ||
          (metadata == null && deck != 'default_personal') ||
          (current.containsKey(deck) && !seen.add(id))) {
        throw const FormatException('Ambiguous personal card');
      }
      (current[deck] ?? retired).add(id);
    }

    final raw = prefs.getString(_personalAnswersKey);
    if (raw == null) return _verifiedLegacyCount(prefs, current, retired);
    final ledger = jsonDecode(raw) as Map<String, dynamic>;
    var completed = 0;
    for (final entry in ledger.entries) {
      final data = entry.value as Map<String, dynamic>;
      final answers = _PersonalAnswers.fromJson(data);
      if (entry.key.trim().isEmpty ||
          answers.members.isEmpty ||
          answers.members.length != (data['contentWordIds'] as List).length ||
          answers.answered.length != (data['answeredWordIds'] as List).length ||
          !answers.members.containsAll(answers.answered)) {
        throw const FormatException('Invalid personal answers');
      }
      final words = current[entry.key];
      if (words != null && rawWords == null) {
        throw const FormatException('Missing personal word inventory');
      }
      if (words != null &&
          words.isNotEmpty &&
          answers.answered.containsAll(words)) {
        completed++;
      }
    }
    return completed;
  }

  // Like _personalAnswers, require an exact whole-deck match before trusting
  // pre-ledger statistics. Never infer completion from the aggregate status.
  static int _verifiedLegacyCount(
      ScopedPreferences prefs, Map<String, Set<int>> current, Set<int> retired) {
    final raw = prefs.getString('${_deckProgressPrefix}PERSONAL');
    if (raw == null) return 0;
    final missingInventory = !prefs.containsKey(_customWordsKey);
    if (!missingInventory && current.values.every((ids) => ids.isEmpty)) {
      return 0;
    }
    final row = jsonDecode(raw) as Map<String, dynamic>;
    final ids = row['content_word_ids'] as List?;
    if (ids == null || ids.isEmpty) return 0;
    if (missingInventory) {
      throw const FormatException('Missing legacy word inventory');
    }
    final members = Set<int>.from(ids);
    if (members.length != ids.length ||
        (row['deck_id'] as String).toUpperCase() != 'PERSONAL') {
      throw const FormatException('Ambiguous legacy membership');
    }
    if (!current.values.any((words) =>
        words.length == members.length && words.containsAll(members))) {
      return 0;
    }
    // Legacy stats are keyed by word alone. A deleted deck can still own
    // the same ID, unlike the deck-specific answer ledger.
    if (members.any(retired.contains)) {
      throw const FormatException('Ambiguous legacy personal card');
    }
    final stats = prefs.getString('${_cardStatsPrefix}PERSONAL');
    if (stats == null) return 0;
    final rows = jsonDecode(stats) as Map<String, dynamic>;
    var answered = 0;
    for (final entry in rows.entries) {
      final id = int.parse(entry.key);
      if (!members.contains(id)) continue;
      final data = entry.value as Map<String, dynamic>;
      final stat = CardLearningStat.fromJson(data);
      if (entry.key != id.toString() ||
          stat.wordId != id ||
          stat.deckId.toUpperCase() != 'PERSONAL' ||
          stat.incorrectCount < 0 ||
          stat.correctCount < 0 ||
          stat.masteryLevel < 0 ||
          stat.masteryLevel > 3 ||
          !data.containsKey('last_reviewed_at') ||
          (data['last_reviewed_at'] != null && stat.lastReviewedAt == null)) {
        throw const FormatException('Invalid legacy personal answer');
      }
      if (stat.lastReviewedAt != null) answered++;
    }
    return answered == members.length ? 1 : 0;
  }

  // Keep the exact ID outside the uppercase, tracked progress namespace.
  // Legacy PERSONAL has no reliable owner deck, so never use it as fallback.
  String _personalResumeKey(String id) => 'studydeck_personal_resume_v1_$id';

  Future<int?> getPersonalResume(String id) => _storage
      .run(() async => (await _storage.open()).getInt(_personalResumeKey(id)));

  String _personalResumeTimeKey(String id) =>
      'studydeck_personal_resume_viewed_at_v1_$id';

  // Unlike getCustomDecks(), this read must not initialize or write metadata.
  // An explicitly empty list means the learner deleted their current decks.
  Future<Map<String, String>> _personalDeckLabels() async {
    final raw = (await _storage.open()).getString(_customDecksKey);
    if (raw == null || raw.isEmpty) {
      return {'default_personal': 'Bộ từ mặc định'};
    }
    try {
      final records = jsonDecode(raw) as List;
      final labels = <String, String>{};
      final duplicates = <String>{};
      for (final record in records) {
        final deck = UserCustomDeck.fromJson(record as Map<String, dynamic>);
        if (deck.id.isEmpty) continue;
        if (labels.containsKey(deck.id)) duplicates.add(deck.id);
        labels[deck.id] = deck.name;
      }
      for (final id in duplicates) {
        labels.remove(id);
      }
      return labels;
    } catch (_) {
      return {};
    }
  }

  Future<({List<PersonalDeckResume> candidates, bool hasIncompleteDeck})>
      _personalResumeCandidates() async {
    final prefs = await _storage.open();
    final labels = await _personalDeckLabels();
    final grouped = <String, List<EduWord>>{};
    for (final word in await getCustomWords()) {
      final id = word.customDeckId ?? 'default_personal';
      if (labels.containsKey(id)) (grouped[id] ??= []).add(word);
    }
    final answers = await _personalAnswers();
    final candidates = <PersonalDeckResume>[];
    var hasIncompleteDeck = false;
    for (final entry in grouped.entries) {
      final id = entry.key;
      final words = entry.value;
      final members = words.map((word) => word.id).toSet();
      // A deleted, empty, ambiguous or finished deck is not a resume target.
      if (members.length != words.length ||
          (answers[id]?.answered.containsAll(members) ?? false)) {
        continue;
      }
      hasIncompleteDeck = true;
      final wordId = prefs.getInt(_personalResumeKey(id));
      if (wordId == null) continue;
      final index = words.indexWhere((word) => word.id == wordId);
      if (index < 0) continue;
      final ticks = prefs.getInt(_personalResumeTimeKey(id));
      final viewedAt = ticks != null && ticks > 0 &&
              ticks <= DateTime.now().microsecondsSinceEpoch
          ? DateTime.fromMicrosecondsSinceEpoch(ticks, isUtc: true)
          : null;
      candidates.add(PersonalDeckResume(
        deckId: id,
        title: labels[id]!,
        lease: _storage.lease,
        wordId: wordId,
        index: index,
        words: words,
        viewedAt: viewedAt,
      ));
    }
    return (
      candidates: candidates,
      hasIncompleteDeck: hasIncompleteDeck,
    );
  }

  /// Older #74 checkpoints have no timestamp. A single valid checkpoint can
  /// still be resumed, but do not invent an ordering for multiple old decks.
  Future<PersonalHomeResume> getPersonalHomeResume() =>
      _storage.run(() async {
        if (_storage.lease.owner == null) return const PersonalHomeResume();
        final result = await _personalResumeCandidates();
        final dated = result.candidates.where((c) => c.viewedAt != null).toList()
          ..sort((a, b) {
            final time = b.viewedAt!.compareTo(a.viewedAt!);
            return time != 0 ? time : a.deckId.compareTo(b.deckId);
          });
        final latest = dated.isNotEmpty
            ? dated.first
            : result.candidates.length == 1
                ? result.candidates.single
                : null;
        final legacyActive =
            (await getDeckProgress('PERSONAL'))?.status == DeckStatus.inProgress;
        return PersonalHomeResume(
          latest: latest,
          needsSelection: latest == null &&
              (result.candidates.isNotEmpty ||
                  (legacyActive && result.hasIncompleteDeck)),
        );
      });

  /// Re-resolve the exact deck against current membership at the Home tap.
  /// The caller passes the returned owner lease through the existing route.
  Future<PersonalDeckResume?> resolvePersonalHomeResume(String deckId) =>
      _storage.run(() async {
        if (_storage.lease.owner == null) return null;
        final result = await _personalResumeCandidates();
        return result.candidates
            .where((candidate) => candidate.deckId == deckId)
            .firstOrNull;
      });

  /// Viewing saves a stable checkpoint without answering, completing or
  /// awarding activity/streak credit. Uses the existing account-scoped record.
  Future<void> saveDeckCheckpoint(
    String deckId, {
    String? personalDeckId,
    required List<int> wordIds,
    required int index,
    String? title,
    String? catalogLessonId,
    String? catalogCollection,
  }) =>
      _storage.run(() async {
        if (wordIds.isEmpty ||
            wordIds.toSet().length != wordIds.length ||
            index < 0 ||
            index >= wordIds.length) {
          throw const FormatException('Invalid deck checkpoint');
        }
        if (personalDeckId != null) {
          if (deckId != 'PERSONAL' || personalDeckId.isEmpty) {
            throw const FormatException('Invalid personal deck checkpoint');
          }
          final prefs = await _storage.open();
          await prefs.setInt(_personalResumeKey(personalDeckId), wordIds[index]);
          await prefs.setInt(_personalResumeTimeKey(personalDeckId),
              DateTime.now().microsecondsSinceEpoch);
          return;
        }
        final old = await getDeckProgress(deckId) ??
            UserDeckProgress(
                deckId: deckId.toUpperCase(), totalCards: wordIds.length);
        await saveDeckProgress(old.copyWith(
          title: title,
          catalogLessonId: catalogLessonId,
          catalogCollection: catalogCollection,
          contentWordIds: List.of(wordIds),
          totalCards: wordIds.length,
          lastStudiedIndex: index,
          lastViewedWordId: wordIds[index],
          lastStudiedAt: DateTime.now(),
        ));
      });

  Future<double?> getSavedTargetBand() => _storage
      .run(() async => (await _storage.open()).getDouble(_targetBandKey));

  // Update progress only from explicit answers, independently of navigation.
  Future<void> recordDeckCardStudied(
    String deckId,
    int totalCards,
    int cardIndex,
    bool isMastered, {
    Set<int>? personalWordIds,
  }) async {
    return _storage.run(() async {
      final upperId = deckId.toUpperCase();
      final old = await getDeckProgress(upperId) ??
          UserDeckProgress(deckId: upperId, totalCards: totalCards);
      final stats = await getCardStats(upperId);
      // The legacy PERSONAL checkpoint may describe a different deck.
      final ids = personalWordIds ?? old.contentWordIds?.toSet();
      final answered = stats.values
          .where((stat) =>
              stat.lastReviewedAt != null &&
              (ids == null || ids.contains(stat.wordId)))
          .length;
      final count = answered.clamp(0, totalCards);
      final finished = totalCards > 0 && count == totalCards;
      final now = DateTime.now();
      final progress = old.copyWith(
          totalCards: totalCards,
          completedCards: count,
          progress: totalCards > 0 ? count / totalCards * 100 : 0,
          status: finished ? DeckStatus.completed : DeckStatus.inProgress,
          startedAt: old.startedAt ?? now,
          lastStudiedAt: now,
          completedAt: finished ? now : null,
          lastStudiedIndex: personalWordIds == null ? cardIndex : null);

      await saveDeckProgress(progress);
      await recordTodayStudyActivity();
    });
  }

  // Explicit completion when finishing all cards and tapping "Hoàn tất"
  // GUARANTEED: NEVER RESETS TO 0%
  Future<void> recordDeckCompletion(String deckId, int totalCards,
      {bool preservePosition = false}) async {
    return _storage.run(() async {
      final upperId = deckId.toUpperCase();
      var progress = await getDeckProgress(upperId);
      final now = DateTime.now();

      if (progress == null) {
        progress = UserDeckProgress(
          deckId: upperId,
          totalCards: totalCards,
          completedCards: totalCards,
          progress: 100.0,
          status: DeckStatus.completed,
          startedAt: now,
          lastStudiedAt: now,
          completedAt: now,
          lastStudiedIndex: max(0, totalCards - 1),
        );
      } else {
        progress = progress.copyWith(
          totalCards: totalCards > 0 ? totalCards : progress.totalCards,
          completedCards: totalCards > 0 ? totalCards : progress.totalCards,
          progress: 100.0,
          status: DeckStatus.completed,
          lastStudiedAt: now,
          completedAt: progress.completedAt ?? now,
          lastStudiedIndex: preservePosition ? null : max(0, totalCards - 1),
        );
      }

      await saveDeckProgress(progress);
      await recordTodayStudyActivity();
    });
  }

  // Increment review count when user completes a review session
  Future<void> incrementDeckReviewCount(String deckId) async {
    return _storage.run(() async {
      final upperId = deckId.toUpperCase();
      final progress = await getDeckProgress(upperId);
      if (progress != null) {
        await saveDeckProgress(
          progress.copyWith(
            reviewCount: progress.reviewCount + 1,
            lastStudiedAt: DateTime.now(),
          ),
        );
        await recordTodayStudyActivity();
      }
    });
  }

  // ==========================================
  // 2. CARD LEARNING STATS & SPACED REPETITION
  // ==========================================

  Future<Map<int, CardLearningStat>> getCardStats(
    String deckId, {
    bool strict = false,
    bool verifyAnswers = false,
  }) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final key = '$_cardStatsPrefix${deckId.toUpperCase()}';
      final jsonStr = prefs.getString(key);
      if (jsonStr == null || (!verifyAnswers && jsonStr.isEmpty)) return {};
      final failOnError = strict || verifyAnswers;

      try {
        final Map<String, dynamic> rawMap = jsonDecode(jsonStr);
        final Map<int, CardLearningStat> result = {};
        rawMap.forEach((k, v) {
          final intId = int.tryParse(k);
          if (intId != null && v is Map<String, dynamic>) {
            final stat = CardLearningStat.fromJson(v);
            if (failOnError && stat.wordId != intId) {
              throw const FormatException('Mismatched card ID');
            }
            // Material completion needs to distinguish an unanswered card
            // from a timestamp discarded by the tolerant model parser.
            if (verifyAnswers &&
                (k != intId.toString() ||
                    (v['last_reviewed_at'] != null &&
                        stat.lastReviewedAt == null))) {
              throw const FormatException('Invalid card answer evidence');
            }
            result[intId] = stat;
          } else if (failOnError) {
            throw const FormatException('Invalid card progress entry');
          }
        });
        return result;
      } catch (_) {
        if (failOnError) rethrow;
        return {};
      }
    });
  }

  // Dart's ISO parser accepts overflowing dates and times (e.g. February
  // 30). Keep the valid formats it accepts, but reject normalized components
  // rather than presenting a corrupt legacy record as a verified day.
  static final _interactionTimestamp = RegExp(
    r'^([+-]?\d{4,6})-?(\d{2})-?(\d{2})(?:[ T](\d{2})(?::?(\d{2})(?::?(\d{2})(?:[.,]\d+)?)?)?(?: ?[zZ]| ?[+-](\d{2})(?::?(\d{2}))?)?)?$',
  );

  static bool _validInteractionTimestamp(Object? raw, DateTime? parsed) {
    if (raw == null) return parsed == null;
    if (raw is! String || parsed == null) return false;
    final parts = _interactionTimestamp.firstMatch(raw);
    if (parts == null) return false;
    int component(int index) => int.parse(parts.group(index) ?? '0');
    final year = component(1);
    final month = component(2);
    final day = component(3);
    final date = DateTime.utc(year, month, day);
    return date.year == year &&
        date.month == month &&
        date.day == day &&
        component(4) <= 23 &&
        component(5) <= 59 &&
        component(6) <= 59 &&
        component(7) <= 23 &&
        component(8) <= 59;
  }

  /// Count unique word IDs with a saved interaction timestamp on the local
  /// calendar day. Scan the actual scoped stats, not the completion/checkpoint
  /// index: a review can update an A1 or private-deck stat without a checkpoint.
  /// SM2_REVIEW is a virtual queue, never a canonical destination of answers.
  /// A missing or corrupt existing row cannot establish a complete count.
  Future<int?> getVerifiedDailyInteractionCount() async {
    _storage.lease.validate();
    if (_storage.lease.owner == null) return null;
    try {
      final count = await _storage.run(() async {
        final prefs = await _storage.open();
        final today = _formatDateOnly(_now());
        final ids = <int>{};
        for (final key in prefs.getKeys()) {
          if (!key.startsWith(_cardStatsPrefix)) continue;
          final deck = key.substring(_cardStatsPrefix.length);
          if (deck == 'SM2_REVIEW') continue;
          if (deck.isEmpty || deck != deck.trim().toUpperCase()) {
            throw const FormatException('Ambiguous card stats namespace');
          }
          final raw = prefs.getString(key);
          if (raw == null) {
            throw const FormatException('Missing card stats');
          }
          final rows = jsonDecode(raw) as Map<String, dynamic>;
          for (final entry in rows.entries) {
            final id = int.parse(entry.key);
            final row = entry.value as Map<String, dynamic>;
            final stat = CardLearningStat.fromJson(row);
            if (entry.key != id.toString() ||
                stat.wordId != id ||
                stat.deckId.toUpperCase() != deck ||
                !row.containsKey('last_reviewed_at') ||
                !_validInteractionTimestamp(
                    row['last_reviewed_at'], stat.lastReviewedAt)) {
              throw const FormatException('Invalid interaction evidence');
            }
            final stamp = stat.lastReviewedAt;
            if (stamp != null && _formatDateOnly(stamp) == today) {
              ids.add(id);
            }
          }
        }
        return ids.length;
      });
      _storage.lease.validate();
      return count;
    } on UserScopeException {
      rethrow;
    } catch (_) {
      _storage.lease.validate();
      return null;
    }
  }

  Future<void> saveCardStats(
      String deckId, Map<int, CardLearningStat> stats) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final key = '$_cardStatsPrefix${deckId.toUpperCase()}';
      final Map<String, dynamic> rawMap = {};
      stats.forEach((k, v) {
        rawMap[k.toString()] = v.toJson();
      });
      await prefs.setString(key, jsonEncode(rawMap));
    });
  }

  Future<void> updateCardAnswer(
      String deckId, int wordId, bool isMastered) async {
    return _storage.run(() async {
      final stats = await getCardStats(deckId);
      final now = DateTime.now();
      var stat =
          stats[wordId] ?? CardLearningStat(wordId: wordId, deckId: deckId);

      if (isMastered) {
        final newMasteryLevel = min(3, stat.masteryLevel + 1);
        final daysToAdd =
            newMasteryLevel == 1 ? 1 : (newMasteryLevel == 2 ? 3 : 7);
        stat = stat.copyWith(
          correctCount: stat.correctCount + 1,
          incorrectCount: 0,
          masteryLevel: newMasteryLevel,
          isMastered: true,
          lastReviewedAt: now,
          nextReviewDue: now.add(Duration(days: daysToAdd)),
        );
      } else {
        stat = stat.copyWith(
          incorrectCount: stat.incorrectCount + 1,
          masteryLevel: 0,
          isMastered: false,
          lastReviewedAt: now,
          nextReviewDue: now, // Due immediately
        );
      }

      stats[wordId] = stat;
      await saveCardStats(deckId, stats);

      // Also update backward-compatible mastered IDs
      await recordWordProgress(deckId, wordId, stat.isMastered);
    });
  }

  /// Cập nhật kết quả thẻ đồng bộ qua tất cả bộ thẻ mà từ này từng xuất hiện
  Future<void> updateCardAnswerGlobal(
    int wordId,
    bool isMastered, {
    String? targetDeckId,
    String? sessionDeckId,
  }) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final trackedDecks = prefs.getStringList(_allTrackedDecksKey) ?? [];
      const standardLevels = ['A1', 'A2', 'B1', 'B2', 'C1', 'C2', 'PERSONAL'];
      final Set<String> allDeckIds = {
        ...standardLevels,
        ...trackedDecks,
      };
      if (targetDeckId != null && targetDeckId.isNotEmpty) {
        allDeckIds.add(targetDeckId.toUpperCase());
      }

      final destinations = <String>{};
      for (final deck in allDeckIds) {
        if (deck.toUpperCase() == 'SM2_REVIEW') continue;
        final stats = await getCardStats(deck);
        if (stats.containsKey(wordId)) destinations.add(deck);
      }

      if (destinations.isEmpty &&
          targetDeckId != null &&
          targetDeckId.isNotEmpty) {
        destinations.add(targetDeckId);
      }
      // The session aggregate may be missing even when the custom row exists.
      if (sessionDeckId != null && sessionDeckId != targetDeckId) {
        destinations.add(sessionDeckId);
      }

      final updated = <String>{};
      for (final deck in destinations) {
        final key = deck.toUpperCase();
        if (key == 'SM2_REVIEW') continue;
        if (updated.add(key)) {
          await updateCardAnswer(deck, wordId, isMastered);
        } else {
          // Legacy mastered lists use the original case-sensitive deck name.
          await recordWordProgress(deck, wordId, isMastered);
        }
      }
    });
  }

  // ==========================================
  // 3. SMART REVIEW ALGORITHM
  // ==========================================

  Future<List<EduWord>> getSmartReviewWords(
      String deckId, List<EduWord> allWords) async {
    return _storage.run(() async {
      if (allWords.isEmpty) return [];
      final stats = await getCardStats(deckId);
      final now = DateTime.now();

      // Group cards into priority tiers
      final List<EduWord> highPriority = []; // High error count & not mastered
      final List<EduWord> mediumPriority = []; // Due for review or low mastery
      final List<EduWord> remaining = []; // Mastered or not yet reviewed

      for (final word in allWords) {
        final stat = stats[word.id];
        if (stat == null) {
          remaining.add(word);
        } else if (stat.incorrectCount > 0 && !stat.isMastered) {
          highPriority.add(word);
        } else if (stat.masteryLevel < 2 ||
            (stat.nextReviewDue != null && stat.nextReviewDue!.isBefore(now))) {
          mediumPriority.add(word);
        } else {
          remaining.add(word);
        }
      }

      // Sort high priority by most incorrect first
      highPriority.sort((a, b) {
        final aErr = stats[a.id]?.incorrectCount ?? 0;
        final bErr = stats[b.id]?.incorrectCount ?? 0;
        return bErr.compareTo(aErr);
      });

      final List<EduWord> result = [];
      result.addAll(highPriority);
      result.addAll(mediumPriority);

      // If result is empty or small (e.g. user mastered everything), include some cards for practice
      if (result.isEmpty) {
        // Pick up to 10 cards with oldest review time or just first 10
        remaining.sort((a, b) {
          final aTime = stats[a.id]?.lastReviewedAt ??
              DateTime.fromMillisecondsSinceEpoch(0);
          final bTime = stats[b.id]?.lastReviewedAt ??
              DateTime.fromMillisecondsSinceEpoch(0);
          return aTime.compareTo(bTime);
        });
        result.addAll(remaining.take(min(10, remaining.length)));
      }

      return result;
    });
  }

  Future<int> getSmartReviewWordsCount(
      String deckId, List<EduWord> allWords) async {
    return _storage.run(() async {
      final list = await getSmartReviewWords(deckId, allWords);
      return list.length;
    });
  }

  // ==========================================
  // 3.1 GLOBAL SM-2 DUE FLASHCARDS SCANNER
  // ==========================================

  Future<FlashcardDueSummary> getGlobalDueFlashcardsSummary({
    Map<String, List<EduWord>>? groupedWords,
    bool strict = false,
  }) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final trackedDecks = prefs.getStringList(_allTrackedDecksKey) ?? [];
      const standardLevels = ['A1', 'A2', 'B1', 'B2', 'C1', 'C2', 'PERSONAL'];

      final Set<String> allDeckIds = {
        ...standardLevels,
        ...trackedDecks,
      };

      final now = DateTime.now();
      final Set<int> unmasteredIds = {};
      final Set<int> periodicDueIds = {};

      for (final deckId in allDeckIds) {
        final stats = await getCardStats(deckId, strict: strict);
        for (final stat in stats.values) {
          final bool isDuePeriodically = stat.lastReviewedAt != null &&
              stat.nextReviewDue != null &&
              stat.nextReviewDue!.isBefore(now);

          final bool isDueUnmastered = stat.incorrectCount > 0 &&
              !stat.isMastered &&
              (stat.nextReviewDue == null || stat.nextReviewDue!.isBefore(now));

          if (isDueUnmastered) {
            unmasteredIds.add(stat.wordId);
          } else if (isDuePeriodically) {
            periodicDueIds.add(stat.wordId);
          }
        }
      }

      periodicDueIds.removeAll(unmasteredIds);
      final int unmasteredCount = unmasteredIds.length;
      final int periodicDueCount = periodicDueIds.length;
      final int totalCount = unmasteredCount + periodicDueCount;

      // Collect matching EduWord objects if groupedWords is available
      final List<EduWord> dueWords = [];
      if (groupedWords != null && groupedWords.isNotEmpty) {
        final allWordsMap = <int, EduWord>{};
        for (final list in groupedWords.values) {
          for (final w in list) {
            allWordsMap[w.id] = w;
          }
        }

        // Prioritize unmastered first, then periodic due
        for (final id in unmasteredIds) {
          if (allWordsMap.containsKey(id)) {
            dueWords.add(allWordsMap[id]!);
          }
        }
        for (final id in periodicDueIds) {
          if (allWordsMap.containsKey(id)) {
            dueWords.add(allWordsMap[id]!);
          }
        }

        // If user has zero recorded due cards but totalCount == 0, provide sample starter cards
        if (dueWords.isEmpty && totalCount == 0) {
          final a1Words = groupedWords['A1'] ?? [];
          if (a1Words.isNotEmpty) {
            dueWords.addAll(a1Words.take(10));
          }
        }
      }

      String statusMsg;
      if (unmasteredCount > 0 && periodicDueCount > 0) {
        statusMsg =
            'Gồm $unmasteredCount thẻ chưa nhớ & $periodicDueCount thẻ đến hạn ôn định kỳ theo SM-2.';
      } else if (unmasteredCount > 0) {
        statusMsg =
            'Gồm $unmasteredCount thẻ chưa nhớ cần củng cố lại trí nhớ.';
      } else if (periodicDueCount > 0) {
        statusMsg =
            'Gồm $periodicDueCount thẻ đến hạn ôn định kỳ theo chu kỳ SM-2.';
      } else {
        statusMsg =
            'Trí nhớ đang ở trạng thái tối ưu! Tất cả thẻ đã ôn hoặc chưa có thẻ quên.';
      }

      return FlashcardDueSummary(
        unmasteredCount: unmasteredCount,
        periodicDueCount: periodicDueCount,
        totalDueCount: totalCount,
        dueWords: dueWords,
        orderedIds: List.unmodifiable([...unmasteredIds, ...periodicDueIds]),
        statusMessage: statusMsg,
      );
    });
  }

  // ==========================================
  // 4. QUIZ RESULTS PERSISTENCE
  // ==========================================

  Future<List<QuizSession>> getQuizSessions(String deckId) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final key = '$_quizResultsPrefix${deckId.toUpperCase()}';
      final jsonStr = prefs.getString(key);
      if (jsonStr == null || jsonStr.isEmpty) return [];

      try {
        final List<dynamic> list = jsonDecode(jsonStr);
        return list
            .map((e) => QuizSession.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {
        return [];
      }
    });
  }

  /// Read existing local quiz records across decks; never creates learning data.
  Future<List<QuizSession>> getAllQuizSessions() => _storage.run(() async {
        final prefs = await _storage.open();
        final sessions = <QuizSession>[];
        final identities = <(String, String), QuizSession>{};
        for (final key in prefs
            .getKeys()
            .where((key) => key.startsWith(_quizResultsPrefix))) {
          final raw = prefs.getString(key);
          if (raw == null) continue;
          final decoded = jsonDecode(raw);
          if (decoded is! List) {
            throw const FormatException('Invalid quiz history');
          }
          for (final item in decoded) {
            if (item is! Map<String, dynamic> ||
                item['id'] is! String ||
                (item['id'] as String).trim().isEmpty ||
                item['deck_id'] is! String ||
                (item['deck_id'] as String).trim().isEmpty ||
                key !=
                    '$_quizResultsPrefix${(item['deck_id'] as String).toUpperCase()}' ||
                DateTime.tryParse(item['completed_at'] as String? ?? '') ==
                    null ||
                item['total_questions'] is! int ||
                (item['total_questions'] as int) <= 0 ||
                item['correct_answers'] is! int ||
                (item['correct_answers'] as int) < 0 ||
                (item['correct_answers'] as int) >
                    (item['total_questions'] as int) ||
                item['score'] is! num ||
                !(item['score'] as num).isFinite ||
                (item['score'] as num) < 0 ||
                (item['score'] as num) > 100) {
              throw const FormatException('Invalid quiz history');
            }
            final session = QuizSession.fromJson(item);
            final expected =
                session.correctAnswers / session.totalQuestions * 100;
            // The current writer saves the exact ratio. Retain compatible
            // historical scores rounded to a whole point (or finer), but
            // never present a contradictory result or silently recalculate it.
            if ((session.score - expected).abs() > 0.500000001) {
              throw const FormatException('Inconsistent quiz score');
            }
            final identity = (session.deckId.toUpperCase(), session.id);
            final previous = identities[identity];
            if (previous != null) {
              if (previous.deckId != session.deckId ||
                  previous.totalQuestions != session.totalQuestions ||
                  previous.correctAnswers != session.correctAnswers ||
                  previous.score != session.score ||
                  !previous.completedAt.isAtSameMomentAs(session.completedAt)) {
                throw const FormatException('Conflicting quiz history identity');
              }
              // An identical logical attempt should not appear twice.
              // This only deduplicates the returned list, not saved records.
              continue;
            }
            identities[identity] = session;
            sessions.add(session);
          }
        }
        sessions.sort((a, b) => b.completedAt.compareTo(a.completedAt));
        return sessions;
      });

  Future<void> recordQuizResult(QuizSession session) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final key = '$_quizResultsPrefix${session.deckId.toUpperCase()}';
      final existing = await getQuizSessions(session.deckId);
      existing.insert(0, session);

      // Keep last 20 quiz sessions
      final trimmed = existing.take(20).toList();
      await prefs.setString(
          key, jsonEncode(trimmed.map((e) => e.toJson()).toList()));
      await recordTodayStudyActivity();
    });
  }

  // ==========================================
  // 5. EXISTING UTILITIES & CUSTOM FLASHCARDS
  // ==========================================

  Future<List<EduWord>> getCustomWords({bool strict = false}) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final jsonStr = prefs.getString(_customWordsKey);
      if (jsonStr == null) return [];

      try {
        final List<dynamic> list = jsonDecode(jsonStr);
        final words = list
            .map((item) => EduWord.fromJson(item as Map<String, dynamic>))
            .toList();
        if (strict &&
            (words.any((word) => word.id <= 0) ||
                words.map((word) => (word.customDeckId ?? 'default_personal', word.id))
                    .toSet().length != words.length)) {
          throw const FormatException('Ambiguous personal word inventory');
        }
        return words;
      } catch (_) {
        if (strict) rethrow;
        return [];
      }
    });
  }

  // ==========================================
  // 5. USER CUSTOM DECKS MANAGEMENT
  // ==========================================

  Future<List<UserCustomDeck>> getCustomDecks({bool strict = false}) async {
    return _storage.run(() async {
      if (_storage.lease.owner == null) return [];
      final prefs = await _storage.open();
      final jsonStr = prefs.getString(_customDecksKey);
      if (jsonStr == null || (!strict && jsonStr.isEmpty)) {
        final defaultDeck = UserCustomDeck(
          id: 'default_personal',
          name: 'Bộ từ mặc định',
          description: 'Bộ thẻ từ vựng cá nhân tự thêm',
          colorValue: 0xFF6D28D9,
          createdAt: DateTime.now(),
        );
        await saveCustomDecks([defaultDeck]);
        return [defaultDeck];
      }
      try {
        final List<dynamic> list = jsonDecode(jsonStr);
        final decks = list
            .map((e) => UserCustomDeck.fromJson(e as Map<String, dynamic>))
            .toList();
        if (strict &&
            (decks.any((deck) => deck.id.trim().isEmpty) ||
                decks.map((deck) => deck.id).toSet().length != decks.length)) {
          throw const FormatException('Ambiguous personal deck inventory');
        }
        if (decks.isEmpty) {
          final defaultDeck = UserCustomDeck(
            id: 'default_personal',
            name: 'Bộ từ mặc định',
            description: 'Bộ thẻ từ vựng cá nhân tự thêm',
            colorValue: 0xFF6D28D9,
            createdAt: DateTime.now(),
          );
          await saveCustomDecks([defaultDeck]);
          return [defaultDeck];
        }
        return decks;
      } catch (_) {
        if (strict) rethrow;
        return [];
      }
    });
  }

  Future<void> saveCustomDecks(List<UserCustomDeck> decks) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final jsonStr = jsonEncode(decks.map((e) => e.toJson()).toList());
      await prefs.setString(_customDecksKey, jsonStr);
    });
  }

  Future<UserCustomDeck> createCustomDeck({
    required String name,
    String description = '',
    int colorValue = 0xFF6D28D9,
  }) async {
    return _storage.run(() async {
      if (name.trim().isEmpty) {
        throw const FormatException('Empty personal deck name');
      }
      final decks = await getCustomDecks(strict: true);
      var ticks = _now().millisecondsSinceEpoch;
      while (decks.any((deck) => deck.id == 'deck_$ticks')) {
        ticks++;
      }
      final newDeck = UserCustomDeck(
        id: 'deck_$ticks',
        name: name.trim(),
        description: description.trim(),
        colorValue: colorValue,
        createdAt: _now(),
      );
      decks.insert(0, newDeck);
      await saveCustomDecks(decks);
      return newDeck;
    });
  }

  Future<void> renameCustomDeck({
    required String deckId,
    required String name,
    required String description,
    required int colorValue,
  }) =>
      _storage.run(() async {
        if (name.trim().isEmpty) {
          throw const FormatException('Empty personal deck name');
        }
        final decks = await getCustomDecks(strict: true);
        final index = decks.indexWhere((deck) => deck.id == deckId);
        if (index < 0) throw StateError('Personal deck no longer exists');
        decks[index] = decks[index].copyWith(
          name: name.trim(),
          description: description.trim(),
          colorValue: colorValue,
        );
        await saveCustomDecks(decks);
      });

  Future<void> deleteCustomDeck(String id) async {
    return _storage.run(() async {
      final decks = await getCustomDecks(strict: true);
      if (!decks.any((deck) => deck.id == id)) return;
      decks.removeWhere((d) => d.id == id);
      await saveCustomDecks(decks);
      // Explicit deletion invalidates only this deck's presentation checkpoint.
      // Do not erase mature card statistics or historical answers.
      final prefs = await _storage.open();
      await prefs.remove(_personalResumeKey(id));
      await prefs.remove(_personalResumeTimeKey(id));
    });
  }

  /// Count confirmed answers against each *current* private deck. No writes;
  /// never use the shared PERSONAL session's index or completion percentage.
  Future<Map<String, int>?> getVerifiedPersonalReviewedCounts(
      Map<String, Set<int>> expectedMembership) async {
    _storage.lease.validate();
    if (_storage.lease.owner == null) return null;
    try {
      return await _storage.run<Map<String, int>?>(() async {
        final prefs = await _storage.open();
        _verifiedPersonalCount(prefs);
        final deckIds = await _personalDeckIds();
        final membership = {for (final id in deckIds) id: <int>{}};
        for (final word in await getCustomWords(strict: true)) {
          membership[word.customDeckId ?? 'default_personal']?.add(word.id);
        }
        if (membership.length != expectedMembership.length ||
            membership.entries.any((entry) {
              final expected = expectedMembership[entry.key];
              return expected == null || expected.length != entry.value.length ||
                  !expected.containsAll(entry.value);
            })) {
          return null;
        }
        final records = await _personalAnswers();
        return {
          for (final entry in membership.entries)
            entry.key:
                records[entry.key]?.answered.intersection(entry.value).length ?? 0,
        };
      });
    } on UserScopeException {
      rethrow;
    } catch (_) {
      _storage.lease.validate();
      return null;
    }
  }

  Future<List<EduWord>> getWordsForCustomDeck(String deckId) async {
    return _storage.run(() async {
      final allCustom = await getCustomWords();
      return allCustom
          .where((w) => (w.customDeckId ?? 'default_personal') == deckId)
          .toList();
    });
  }

  Future<void> addCustomWord({
    required String title,
    required String viword,
    String? transcription,
    String? description,
    String? videscription,
    String? example,
    String? customDeckId,
  }) async {
    return _storage.run(() async {
      if (title.trim().isEmpty || viword.trim().isEmpty) {
        throw const FormatException('Empty personal word or meaning');
      }
      final prefs = await _storage.open();
      final existing = await getCustomWords(strict: true);
      final targetId = customDeckId ?? 'default_personal';
      final decks = await getCustomDecks(strict: true);
      if (!decks.any((deck) => deck.id == targetId)) {
        throw StateError('Personal deck no longer exists');
      }

      // The legacy six-digit modulo could repeat a card ID. Keep previous
      // identities intact and allocate new IDs from a full timestamp.
      var id = max(1, _now().millisecondsSinceEpoch);
      while (existing.any((word) => word.id == id)) {
        id++;
      }
      final newWord = EduWord(
        id: id,
        title: title.trim(),
        viword: viword.trim(),
        description: description?.trim() ?? '',
        videscription: videscription?.trim() ?? '',
        transcription: transcription?.trim() ?? '',
        example: example?.trim() ?? '',
        level: 'PERSONAL',
        customDeckId: targetId,
      );

      // Preserve each existing raw row, including fields from newer versions.
      final raw = prefs.getString(_customWordsKey);
      final rows = raw == null ? <dynamic>[] : jsonDecode(raw) as List;
      rows.insert(0, newWord.toJson());
      await prefs.setString(_customWordsKey, jsonEncode(rows));
    });
  }

  /// Resolve a private card by exact deck + ID and unchanged content.
  /// A favorite ID alone cannot establish private ownership.
  Future<({List<dynamic> rows, int index, List<EduWord> words})>
      _editablePersonalCard(String deckId, EduWord expected) async {
    final decks = await getCustomDecks(strict: true);
    if (!decks.any((deck) => deck.id == deckId) ||
        (expected.customDeckId ?? 'default_personal') != deckId) {
      throw StateError('Personal deck no longer exists');
    }
    final words = await getCustomWords(strict: true);
    final index = words.indexWhere((word) =>
        word.id == expected.id &&
        (word.customDeckId ?? 'default_personal') == deckId);
    if (index == -1 ||
        jsonEncode(words[index].toJson()) != jsonEncode(expected.toJson())) {
      throw StateError('Personal card changed');
    }
    final raw = (await _storage.open()).getString(_customWordsKey);
    if (raw == null) throw StateError('Missing personal word inventory');
    return (rows: jsonDecode(raw) as List, index: index, words: words);
  }

  Future<void> updateCustomWord({
    required String deckId,
    required EduWord expected,
    required String title,
    required String viword,
    required String transcription,
    required String description,
    required String videscription,
    required String example,
  }) =>
      _storage.run(() async {
        if (title.trim().isEmpty || viword.trim().isEmpty) {
          throw const FormatException('Empty personal word or meaning');
        }
        final card = await _editablePersonalCard(deckId, expected);
        final row = Map<String, dynamic>.from(card.rows[card.index] as Map);
        final acf = Map<String, dynamic>.from(row['acf'] as Map? ?? {});
        final updated = {
          'viword': viword.trim(),
          'transcription': transcription.trim(),
          'description': description.trim(),
          'videscription': videscription.trim(),
          'example': example.trim(),
        };
        // Preserve every unrelated field and the exact historical identity.
        // Both legacy direct fields and ACF fields must agree when cleared.
        row.addAll(updated);
        acf.addAll(updated);
        row['title'] = title.trim();
        row['acf'] = acf;
        card.rows[card.index] = row;
        await (await _storage.open()).setString(
            _customWordsKey, jsonEncode(card.rows));
      });

  /// Retire one card from its visible deck, like deleting deck metadata does.
  /// The word/favorite and historical evidence remain on the device; only the
  /// current membership and an affected presentation checkpoint change.
  Future<void> removeCustomWordFromDeck(String deckId, EduWord expected) =>
      _storage.run(() async {
        final card = await _editablePersonalCard(deckId, expected);
        final decks = await getCustomDecks(strict: true);
        final base = 'retired_word_${Uri.encodeComponent(deckId)}_${expected.id}';
        var retiredId = base;
        var suffix = 0;
        while (decks.any((deck) => deck.id == retiredId) ||
            card.words.any((word) =>
                word.customDeckId == retiredId && word.id == expected.id)) {
          retiredId = '${base}_${++suffix}';
        }
        final row = Map<String, dynamic>.from(card.rows[card.index] as Map);
        final acf = Map<String, dynamic>.from(row['acf'] as Map? ?? {});
        row['custom_deck_id'] = retiredId;
        acf['custom_deck_id'] = retiredId;
        row['acf'] = acf;
        card.rows[card.index] = row;
        final prefs = await _storage.open();
        await prefs.setString(_customWordsKey, jsonEncode(card.rows));
        if (prefs.getInt(_personalResumeKey(deckId)) == expected.id) {
          await prefs.remove(_personalResumeKey(deckId));
          await prefs.remove(_personalResumeTimeKey(deckId));
        }
      });

  static bool isPersonalQuizDeckId(String id) =>
      id == 'default_personal' || RegExp(r'^deck_[0-9]+
  /// The legacy quiz history namespace is case-insensitive, so ambiguous
  /// aliases or reserved catalog identities cannot produce a private receipt.
  Future<List<EduWord>> getPersonalQuizWords(String deckId) =>
      _storage.run(() async {
        final decks = await getCustomDecks(strict: true);
        final key = deckId.toUpperCase();
        final all = await getCustomWords(strict: true);
        // The app's generated private IDs cannot collide with public catalog
        // quiz keys. A legacy arbitrary identity remains browsable/studyable,
        // but cannot safely enter the shared historical quiz namespace.
        if (!isPersonalQuizDeckId(deckId) ||
            !decks.any((deck) => deck.id == deckId) ||
            decks.where((deck) => deck.id.toUpperCase() == key).length != 1 ||
            all.any((word) {
              final id = word.customDeckId ?? 'default_personal';
              return id.toUpperCase() == key && id != deckId;
            })) {
          throw StateError('Private quiz identity is unavailable');
        }
        final words = all.where((word) =>
            (word.customDeckId ?? 'default_personal') == deckId &&
            word.title.trim().isNotEmpty && word.viword.trim().isNotEmpty)
            .toList();
        final titles = <String, int>{};
        for (final word in words) {
          final title = word.title.trim().toLowerCase();
          titles[title] = (titles[title] ?? 0) + 1;
        }
        final eligible = words.where((word) =>
            titles[word.title.trim().toLowerCase()] == 1).toList();
        if (eligible.map((word) => word.viword.trim()).toSet().length < 2) {
          return [];
        }
        return eligible;
      });

  /// Commit one complete private quiz and its exact answers atomically.
  /// A retry is idempotent; corrupt or mismatched history is never replaced.
  Future<void> recordPersonalQuizResult(
      QuizSession session, List<({EduWord word, bool correct})> answers) =>
      _storage.run(() async {
        final current = await getPersonalQuizWords(session.deckId);
        if (session.id.trim().isEmpty ||
            answers.length < 2 || answers.length > 15 ||
            answers.length != session.totalQuestions ||
            answers.where((answer) => answer.correct).length != session.correctAnswers ||
            !session.score.isFinite ||
            (session.score - session.correctAnswers / answers.length * 100).abs() > 1e-8 ||
            answers.map((answer) => answer.word.id).toSet().length != answers.length ||
            answers.any((answer) => !current.any((word) =>
                jsonEncode(word.toJson()) == jsonEncode(answer.word.toJson())))) {
          throw const FormatException('Invalid private quiz receipt');
        }
        final prefs = await _storage.open();
        final key = '$_quizResultsPrefix${session.deckId.toUpperCase()}';
        final raw = prefs.getString(key);
        final rows = raw == null ? <dynamic>[] : jsonDecode(raw) as List;
        for (final item in rows) {
          final row = item as Map<String, dynamic>;
          if (row['id'] is! String || row['deck_id'] != session.deckId ||
              row['total_questions'] is! int || row['correct_answers'] is! int ||
              row['score'] is! num || row['completed_at'] is! String ||
              DateTime.tryParse(row['completed_at'] as String) == null) {
            throw const FormatException('Invalid private quiz history');
          }
          final saved = QuizSession.fromJson(row);
          if (saved.totalQuestions <= 0 ||
              saved.correctAnswers < 0 || saved.correctAnswers > saved.totalQuestions ||
              !saved.score.isFinite || saved.score < 0 || saved.score > 100 ||
              (saved.score - saved.correctAnswers / saved.totalQuestions * 100).abs() > .500000001) {
            throw const FormatException('Invalid private quiz history');
          }
          if (saved.id == session.id) {
            if (jsonEncode(saved.toJson()) != jsonEncode(session.toJson())) {
              throw const FormatException('Conflicting private quiz receipt');
            }
            return;
          }
        }
        // Validate the entire existing stat store before the legacy writer
        // reads it tolerantly. This transaction either commits all or none.
        await getCardStats(session.deckId, strict: true, verifyAnswers: true);
        for (final answer in answers) {
          await updateCardAnswer(session.deckId, answer.word.id, answer.correct);
        }
        rows.insert(0, session.toJson());
        await prefs.setString(key, jsonEncode(rows.take(20).toList()));
        await recordTodayStudyActivity();
      });

  Future<Set<int>> getFavoriteWordIds() async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final list = prefs.getStringList(_favoritesKey);
      if (list == null) return {};
      return list.map((id) => int.tryParse(id) ?? 0).toSet();
    });
  }

  Future<bool> toggleFavoriteWordId(int wordId) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final set = await getFavoriteWordIds();
      final isStarredNow = !set.contains(wordId);
      if (isStarredNow) {
        set.add(wordId);
      } else {
        set.remove(wordId);
      }
      await prefs.setStringList(
          _favoritesKey, set.map((e) => e.toString()).toList());
      return isStarredNow;
    });
  }

  Future<void> removeFavoriteWordId(int wordId) => _storage.run(() async {
        final ids = await getFavoriteWordIds();
        if (!ids.remove(wordId)) return;
        await (await _storage.open()).setStringList(
            _favoritesKey, ids.map((id) => id.toString()).toList());
      });

  Future<Set<int>> getMasteredWordIds(String deckKey) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final list = prefs.getStringList('$_masteredPrefix$deckKey');
      if (list == null) return {};
      return list.map((id) => int.tryParse(id) ?? 0).toSet();
    });
  }

  Future<void> recordWordProgress(
      String deckKey, int wordId, bool isMastered) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final set = await getMasteredWordIds(deckKey);

      if (isMastered) {
        set.add(wordId);
      } else {
        set.remove(wordId);
      }

      await prefs.setStringList(
          '$_masteredPrefix$deckKey', set.map((id) => id.toString()).toList());
    });
  }

  Future<void> resetDeckProgress(String deckKey) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      await prefs.remove('$_masteredPrefix$deckKey');
      await prefs.remove('$_deckProgressPrefix${deckKey.toUpperCase()}');
    });
  }

  // ==========================================
  // 6. PROFILE & TARGET BAND STATS
  // ==========================================

  static const String _targetBandKey = 'studydeck_target_band_v1';
  static const String _streakDaysKey = 'studydeck_streak_days_v1';
  static const String _activeDatesKey = 'studydeck_active_dates_v1';

  static String _formatDateOnly(DateTime date) {
    final dt = date.toLocal();
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  Future<Set<String>> getActiveStudyDates() async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final list = prefs.getStringList(_activeDatesKey) ?? [];
      final dates = list.toSet();

      // Retain every existing activity-ledger day. A deck's lastStudiedAt
      // is also changed by checkpoint browsing, so it is not evidence of
      // learning. Explicit completions remain valid historical evidence.
      final decks = await getAllDeckProgress();
      for (final deck in decks.values) {
        if (deck.completedAt != null) {
          dates.add(_formatDateOnly(deck.completedAt!));
        }
      }

      // Older histories can still have actual card review timestamps.
      // Scan a tracked deck only for a missing ledger or its unaccounted
      // latest activity date. Never trust the browsing timestamp itself.
      // Once today's activity is recorded, ordinary answers do not rescan
      // all historical cards.
      for (final entry in decks.entries) {
        final latest = entry.value.lastStudiedAt;
        if (list.isNotEmpty &&
            (latest == null || dates.contains(_formatDateOnly(latest)))) {
          continue;
        }
        final stats = await getCardStats(entry.key);
        for (final stat in stats.values) {
          if (stat.lastReviewedAt != null) {
            dates.add(_formatDateOnly(stat.lastReviewedAt!));
          }
        }
      }
      return dates;
    });
  }

  Future<void> recordTodayStudyActivity() async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final dates = await getActiveStudyDates();
      final todayStr = _formatDateOnly(_now());
      dates.add(todayStr);
      await prefs.setStringList(_activeDatesKey, dates.toList());

      final streak = calculateRealTimeStreak(dates);
      // Retain this existing derived cache for compatibility, but never
      // use it as proof of a current streak after a date has passed.
      await prefs.setInt(_streakDaysKey, streak);
    });
  }

  /// Current consecutive local calendar days, including yesterday's run
  /// before today's first activity. This is not a lifetime best streak.
  int calculateRealTimeStreak(Set<String> activeDates) {
    if (activeDates.isEmpty) return 0;
    final local = _now().toLocal();
    // Civil-day arithmetic in UTC avoids a 23/25-hour daylight-saving day
    // skipping or repeating a local calendar date.
    final today = DateTime.utc(local.year, local.month, local.day);
    String dayKey(DateTime date) =>
        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    const day = Duration(days: 1);
    final yesterday = today.subtract(day);
    var checkDate = activeDates.contains(dayKey(today)) ? today : yesterday;
    var streak = 0;
    while (activeDates.contains(dayKey(checkDate))) {
      streak++;
      checkDate = checkDate.subtract(day);
    }
    return streak;
  }

  Future<double> getTargetBand() async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      return prefs.getDouble(_targetBandKey) ?? 6.5;
    });
  }

  Future<void> setTargetBand(double band) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      await prefs.setDouble(_targetBandKey, band);
    });
  }

  Future<void> clearTargetBand() => _storage.run(() async {
        final prefs = await _storage.open();
        await prefs.remove(_targetBandKey);
      });

  Future<int> getStreakDays() async {
    return calculateRealTimeStreak(await getActiveStudyDates());
  }

  Future<Set<int>> getStudiedDaysForMonth(int year, int month) async {
    return _storage.run(() async {
      final dates = await getActiveStudyDates();
      final prefix = '$year-${month.toString().padLeft(2, '0')}-';
      final Set<int> result = {};

      for (final d in dates) {
        if (d.startsWith(prefix)) {
          final dayPart = int.tryParse(d.substring(prefix.length));
          if (dayPart != null) {
            result.add(dayPart);
          }
        }
      }

      return result;
    });
  }

  Future<int> getTotalMasteredAndCustomWordsCount() async {
    return _storage.run(() async {
      final customWords = await getCustomWords();
      final favIds = await getFavoriteWordIds();
      return customWords.length + favIds.length;
    });
  }

  static const String _learningProgressKey =
      'studydeck_overall_learning_progress_v1';

  Future<double> getOverallLearningProgress() async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final allProgress = await getAllDeckProgress();
      const standardLevels = ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'];
      double sumProgress = 0.0;
      int trackedCount = 0;

      for (final lvl in standardLevels) {
        final p = allProgress[lvl];
        if (p != null) {
          sumProgress += p.progress.clamp(0.0, 100.0);
          trackedCount++;
        }
      }

      if (trackedCount > 0 && sumProgress > 0) {
        return (sumProgress / standardLevels.length).clamp(0.0, 100.0);
      }

      return prefs.getDouble(_learningProgressKey) ?? 0.0;
    });
  }

  Future<void> setOverallLearningProgress(double progress) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      await prefs.setDouble(_learningProgressKey, progress.clamp(0.0, 100.0));
    });
  }
}

class _PersonalAnswers {
  final Set<int> members;
  final Set<int> answered;
  const _PersonalAnswers(this.members, this.answered);

  factory _PersonalAnswers.fromJson(Map<String, dynamic> data) =>
      _PersonalAnswers(Set<int>.from(data['contentWordIds'] as List),
          Set<int>.from(data['answeredWordIds'] as List));

  Map<String, Object> toJson() => {
        'contentWordIds': members.toList(),
        'answeredWordIds': answered.toList(),
      };
}
).hasMatch(id);

  /// Private quizzes use this exact local deck and only real distinct meanings.
  /// The legacy quiz history namespace is case-insensitive, so ambiguous
  /// aliases or reserved catalog identities cannot produce a private receipt.
  Future<List<EduWord>> getPersonalQuizWords(String deckId) =>
      _storage.run(() async {
        final decks = await getCustomDecks(strict: true);
        final key = deckId.toUpperCase();
        const reserved = {
          'PERSONAL', 'FAVORITES', 'SM2_REVIEW', 'IELTS',
          'SAMPLE_LIBRARY', 'A1', 'A2', 'B1', 'B2', 'C1', 'C2',
        };
        final all = await getCustomWords(strict: true);
        if (reserved.contains(key) ||
            !decks.any((deck) => deck.id == deckId) ||
            decks.where((deck) => deck.id.toUpperCase() == key).length != 1 ||
            all.any((word) {
              final id = word.customDeckId ?? 'default_personal';
              return id.toUpperCase() == key && id != deckId;
            })) {
          throw StateError('Private quiz identity is unavailable');
        }
        final words = all.where((word) =>
            (word.customDeckId ?? 'default_personal') == deckId &&
            word.title.trim().isNotEmpty && word.viword.trim().isNotEmpty)
            .toList();
        final titles = <String, int>{};
        for (final word in words) {
          final title = word.title.trim().toLowerCase();
          titles[title] = (titles[title] ?? 0) + 1;
        }
        final eligible = words.where((word) =>
            titles[word.title.trim().toLowerCase()] == 1).toList();
        if (eligible.map((word) => word.viword.trim()).toSet().length < 2) {
          return [];
        }
        return eligible;
      });

  /// Commit one complete private quiz and its exact answers atomically.
  /// A retry is idempotent; corrupt or mismatched history is never replaced.
  Future<void> recordPersonalQuizResult(
      QuizSession session, List<({EduWord word, bool correct})> answers) =>
      _storage.run(() async {
        final current = await getPersonalQuizWords(session.deckId);
        if (session.id.trim().isEmpty ||
            answers.length < 2 || answers.length > 15 ||
            answers.length != session.totalQuestions ||
            answers.where((answer) => answer.correct).length != session.correctAnswers ||
            !session.score.isFinite ||
            (session.score - session.correctAnswers / answers.length * 100).abs() > 1e-8 ||
            answers.map((answer) => answer.word.id).toSet().length != answers.length ||
            answers.any((answer) => !current.any((word) =>
                jsonEncode(word.toJson()) == jsonEncode(answer.word.toJson())))) {
          throw const FormatException('Invalid private quiz receipt');
        }
        final prefs = await _storage.open();
        final key = '$_quizResultsPrefix${session.deckId.toUpperCase()}';
        final raw = prefs.getString(key);
        final rows = raw == null ? <dynamic>[] : jsonDecode(raw) as List;
        for (final item in rows) {
          final row = item as Map<String, dynamic>;
          if (row['id'] is! String || row['deck_id'] != session.deckId ||
              row['total_questions'] is! int || row['correct_answers'] is! int ||
              row['score'] is! num || row['completed_at'] is! String ||
              DateTime.tryParse(row['completed_at'] as String) == null) {
            throw const FormatException('Invalid private quiz history');
          }
          final saved = QuizSession.fromJson(row);
          if (saved.totalQuestions <= 0 ||
              saved.correctAnswers < 0 || saved.correctAnswers > saved.totalQuestions ||
              !saved.score.isFinite || saved.score < 0 || saved.score > 100 ||
              (saved.score - saved.correctAnswers / saved.totalQuestions * 100).abs() > .500000001) {
            throw const FormatException('Invalid private quiz history');
          }
          if (saved.id == session.id) {
            if (jsonEncode(saved.toJson()) != jsonEncode(session.toJson())) {
              throw const FormatException('Conflicting private quiz receipt');
            }
            return;
          }
        }
        // Validate the entire existing stat store before the legacy writer
        // reads it tolerantly. This transaction either commits all or none.
        await getCardStats(session.deckId, strict: true, verifyAnswers: true);
        for (final answer in answers) {
          await updateCardAnswer(session.deckId, answer.word.id, answer.correct);
        }
        rows.insert(0, session.toJson());
        await prefs.setString(key, jsonEncode(rows.take(20).toList()));
        await recordTodayStudyActivity();
      });

  Future<Set<int>> getFavoriteWordIds() async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final list = prefs.getStringList(_favoritesKey);
      if (list == null) return {};
      return list.map((id) => int.tryParse(id) ?? 0).toSet();
    });
  }

  Future<bool> toggleFavoriteWordId(int wordId) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final set = await getFavoriteWordIds();
      final isStarredNow = !set.contains(wordId);
      if (isStarredNow) {
        set.add(wordId);
      } else {
        set.remove(wordId);
      }
      await prefs.setStringList(
          _favoritesKey, set.map((e) => e.toString()).toList());
      return isStarredNow;
    });
  }

  Future<void> removeFavoriteWordId(int wordId) => _storage.run(() async {
        final ids = await getFavoriteWordIds();
        if (!ids.remove(wordId)) return;
        await (await _storage.open()).setStringList(
            _favoritesKey, ids.map((id) => id.toString()).toList());
      });

  Future<Set<int>> getMasteredWordIds(String deckKey) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final list = prefs.getStringList('$_masteredPrefix$deckKey');
      if (list == null) return {};
      return list.map((id) => int.tryParse(id) ?? 0).toSet();
    });
  }

  Future<void> recordWordProgress(
      String deckKey, int wordId, bool isMastered) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final set = await getMasteredWordIds(deckKey);

      if (isMastered) {
        set.add(wordId);
      } else {
        set.remove(wordId);
      }

      await prefs.setStringList(
          '$_masteredPrefix$deckKey', set.map((id) => id.toString()).toList());
    });
  }

  Future<void> resetDeckProgress(String deckKey) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      await prefs.remove('$_masteredPrefix$deckKey');
      await prefs.remove('$_deckProgressPrefix${deckKey.toUpperCase()}');
    });
  }

  // ==========================================
  // 6. PROFILE & TARGET BAND STATS
  // ==========================================

  static const String _targetBandKey = 'studydeck_target_band_v1';
  static const String _streakDaysKey = 'studydeck_streak_days_v1';
  static const String _activeDatesKey = 'studydeck_active_dates_v1';

  static String _formatDateOnly(DateTime date) {
    final dt = date.toLocal();
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  Future<Set<String>> getActiveStudyDates() async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final list = prefs.getStringList(_activeDatesKey) ?? [];
      final dates = list.toSet();

      // Retain every existing activity-ledger day. A deck's lastStudiedAt
      // is also changed by checkpoint browsing, so it is not evidence of
      // learning. Explicit completions remain valid historical evidence.
      final decks = await getAllDeckProgress();
      for (final deck in decks.values) {
        if (deck.completedAt != null) {
          dates.add(_formatDateOnly(deck.completedAt!));
        }
      }

      // Older histories can still have actual card review timestamps.
      // Scan a tracked deck only for a missing ledger or its unaccounted
      // latest activity date. Never trust the browsing timestamp itself.
      // Once today's activity is recorded, ordinary answers do not rescan
      // all historical cards.
      for (final entry in decks.entries) {
        final latest = entry.value.lastStudiedAt;
        if (list.isNotEmpty &&
            (latest == null || dates.contains(_formatDateOnly(latest)))) {
          continue;
        }
        final stats = await getCardStats(entry.key);
        for (final stat in stats.values) {
          if (stat.lastReviewedAt != null) {
            dates.add(_formatDateOnly(stat.lastReviewedAt!));
          }
        }
      }
      return dates;
    });
  }

  Future<void> recordTodayStudyActivity() async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final dates = await getActiveStudyDates();
      final todayStr = _formatDateOnly(_now());
      dates.add(todayStr);
      await prefs.setStringList(_activeDatesKey, dates.toList());

      final streak = calculateRealTimeStreak(dates);
      // Retain this existing derived cache for compatibility, but never
      // use it as proof of a current streak after a date has passed.
      await prefs.setInt(_streakDaysKey, streak);
    });
  }

  /// Current consecutive local calendar days, including yesterday's run
  /// before today's first activity. This is not a lifetime best streak.
  int calculateRealTimeStreak(Set<String> activeDates) {
    if (activeDates.isEmpty) return 0;
    final local = _now().toLocal();
    // Civil-day arithmetic in UTC avoids a 23/25-hour daylight-saving day
    // skipping or repeating a local calendar date.
    final today = DateTime.utc(local.year, local.month, local.day);
    String dayKey(DateTime date) =>
        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    const day = Duration(days: 1);
    final yesterday = today.subtract(day);
    var checkDate = activeDates.contains(dayKey(today)) ? today : yesterday;
    var streak = 0;
    while (activeDates.contains(dayKey(checkDate))) {
      streak++;
      checkDate = checkDate.subtract(day);
    }
    return streak;
  }

  Future<double> getTargetBand() async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      return prefs.getDouble(_targetBandKey) ?? 6.5;
    });
  }

  Future<void> setTargetBand(double band) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      await prefs.setDouble(_targetBandKey, band);
    });
  }

  Future<void> clearTargetBand() => _storage.run(() async {
        final prefs = await _storage.open();
        await prefs.remove(_targetBandKey);
      });

  Future<int> getStreakDays() async {
    return calculateRealTimeStreak(await getActiveStudyDates());
  }

  Future<Set<int>> getStudiedDaysForMonth(int year, int month) async {
    return _storage.run(() async {
      final dates = await getActiveStudyDates();
      final prefix = '$year-${month.toString().padLeft(2, '0')}-';
      final Set<int> result = {};

      for (final d in dates) {
        if (d.startsWith(prefix)) {
          final dayPart = int.tryParse(d.substring(prefix.length));
          if (dayPart != null) {
            result.add(dayPart);
          }
        }
      }

      return result;
    });
  }

  Future<int> getTotalMasteredAndCustomWordsCount() async {
    return _storage.run(() async {
      final customWords = await getCustomWords();
      final favIds = await getFavoriteWordIds();
      return customWords.length + favIds.length;
    });
  }

  static const String _learningProgressKey =
      'studydeck_overall_learning_progress_v1';

  Future<double> getOverallLearningProgress() async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final allProgress = await getAllDeckProgress();
      const standardLevels = ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'];
      double sumProgress = 0.0;
      int trackedCount = 0;

      for (final lvl in standardLevels) {
        final p = allProgress[lvl];
        if (p != null) {
          sumProgress += p.progress.clamp(0.0, 100.0);
          trackedCount++;
        }
      }

      if (trackedCount > 0 && sumProgress > 0) {
        return (sumProgress / standardLevels.length).clamp(0.0, 100.0);
      }

      return prefs.getDouble(_learningProgressKey) ?? 0.0;
    });
  }

  Future<void> setOverallLearningProgress(double progress) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      await prefs.setDouble(_learningProgressKey, progress.clamp(0.0, 100.0));
    });
  }
}

class _PersonalAnswers {
  final Set<int> members;
  final Set<int> answered;
  const _PersonalAnswers(this.members, this.answered);

  factory _PersonalAnswers.fromJson(Map<String, dynamic> data) =>
      _PersonalAnswers(Set<int>.from(data['contentWordIds'] as List),
          Set<int>.from(data['answeredWordIds'] as List));

  Map<String, Object> toJson() => {
        'contentWordIds': members.toList(),
        'answeredWordIds': answered.toList(),
      };
}
