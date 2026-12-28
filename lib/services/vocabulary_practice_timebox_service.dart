import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../core/storage/user_scope.dart';
import '../models/material_progress.dart';
import '../models/user_deck_progress.dart';
import 'catalog_study_resume.dart';
import 'cloud_learning_catalog.dart';
import 'flashcard_progress_service.dart';

/// A practice suggestion for an existing, currently playable vocabulary
/// checkpoint. The planner assigns minutes; it never estimates completion.
class VocabularyTimeboxTarget {
  VocabularyTimeboxTarget._(
      this._checkpoint, this.module, this.startIndex, this._contentHash);

  final UserDeckProgress _checkpoint;
  final MaterialModule module;
  final int startIndex;
  final String _contentHash;

  String get deckId => _checkpoint.deckId;
  String get title => _checkpoint.title?.trim().isNotEmpty == true
      ? _checkpoint.title!.trim()
      : deckId;
}

/// Read-only adapter. Only a bound original checkpoint with stable card ID,
/// exact current membership and a genuinely incomplete local ledger qualifies.
/// It does not inspect raw bulk words, write a checkpoint or unlock a topic.
class VocabularyPracticeTimeboxService {
  VocabularyPracticeTimeboxService(this.progress, this.lease);

  final FlashcardProgressService progress;
  final UserLease lease;

  static bool supports(MaterialModule module, Set<String> skills) =>
      (module == MaterialModule.cefr || module == MaterialModule.ielts) &&
      (skills.isEmpty || skills.contains(module.name));

  Future<VocabularyTimeboxTarget?> choose(
      MaterialProgressSnapshot data, Set<String> skills) async {
    if (!CloudLearningCatalog.enabled || lease.owner == null ||
        !lease.isCurrent) {
      return null;
    }
    final candidates = <MaterialActivity>[];
    for (final module in [MaterialModule.cefr, MaterialModule.ielts]) {
      if (!supports(module, skills)) continue;
      final groups = data.modules.where((group) => group.module == module);
      if (groups.length != 1 || groups.single.error != null) continue;
      final activities = groups.single.activities;
      candidates.addAll(activities.where((activity) =>
          activity.module == module &&
          activity.deck != null &&
          !activity.finished &&
          (activity.status == MaterialProgressStatus.inProgress ||
              activity.status == MaterialProgressStatus.notStarted) &&
          activities.where((row) => row.id == activity.id).length == 1));
    }
    candidates.sort((a, b) {
      final date = (b.updatedAt ?? DateTime(1970))
          .compareTo(a.updatedAt ?? DateTime(1970));
      return date != 0 ? date : a.id.compareTo(b.id);
    });
    // Bound optional planning work, never scan an unlimited history.
    for (final activity in candidates.take(3)) {
      lease.validate(writing: true);
      final deck = activity.deck!;
      if (activity.id != deck.deckId) continue;
      try {
        final target = await _read(deck, activity.module);
        if (target != null) return target;
      } on UserScopeException {
        rethrow;
      } catch (_) {
        // Unavailable or mismatched data cannot justify a suggestion.
      }
    }
    return null;
  }

  Future<VocabularyTimeboxTarget?> revalidate(
      VocabularyTimeboxTarget target) async {
    if (!CloudLearningCatalog.enabled || lease.owner == null ||
        !lease.isCurrent) {
      return null;
    }
    try {
      final fresh = await _read(target._checkpoint, target.module);
      if (fresh == null || fresh._contentHash != target._contentHash) return null;
      return fresh;
    } on UserScopeException {
      rethrow;
    } on FormatException {
      // A withdrawn/mismatched source is unavailable, not a new lesson.
      return null;
    }
  }

  static bool _sameCheckpoint(UserDeckProgress? a, UserDeckProgress b) =>
      a != null && jsonEncode(a.toJson()) == jsonEncode(b.toJson());

  Future<VocabularyTimeboxTarget?> _read(
      UserDeckProgress checkpoint, MaterialModule module) async {
    lease.validate(writing: true);
    final id = checkpoint.deckId;
    final ids = checkpoint.contentWordIds;
    final stable = checkpoint.lastViewedWordId;
    final collection = checkpoint.catalogCollection;
    if (id.isEmpty || id != id.toUpperCase() ||
        ids == null || ids.isEmpty || ids.any((id) => id <= 0) ||
        ids.toSet().length != ids.length || stable == null ||
        !ids.contains(stable) || checkpoint.lastStudiedAt == null ||
        checkpoint.isCompleted || checkpoint.totalCards != ids.length ||
        checkpoint.completedCards >= ids.length ||
        !(module == MaterialModule.cefr
            ? const {'A1', 'A2', 'B1', 'B2', 'C1', 'C2'}.contains(id) &&
                collection == 'cefr'
            : module == MaterialModule.ielts &&
                const {'ieltsLegacy', 'ieltsOpen', 'expandedTopic'}
                    .contains(collection) &&
                checkpoint.catalogLessonId?.trim().isNotEmpty == true)) {
      return null;
    }
    // A stale, missing or corrupt checkpoint is never interpreted as new.
    if (!_sameCheckpoint(await progress.getDeckProgress(id), checkpoint)) {
      return null;
    }
    lease.validate(writing: true);
    // Exactly the same fresh publication gate used by the destination.
    final words = await resolveCatalogStudyDeck(id, progress, lease);
    lease.validate(writing: true);
    final currentIds = words.map((word) => word.id).toList();
    if (currentIds.length != ids.length ||
        currentIds.toSet().length != ids.length ||
        !currentIds.toSet().containsAll(ids)) {
      return null;
    }
    final index = currentIds.indexOf(stable);
    if (index < 0) return null;
    final Map<int, CardLearningStat> stats;
    try {
      // A tolerant timestamp/key parse can turn corrupt evidence into an
      // apparent unanswered card after the initial progress snapshot.
      stats = await progress.getCardStats(id, verifyAnswers: true);
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
    lease.validate(writing: true);
    if (stats.values.any((stat) => ids.contains(stat.wordId) &&
        stat.deckId.toUpperCase() != id)) {
      return null;
    }
    final reviewed = stats.values.where((stat) =>
        ids.contains(stat.wordId) && stat.lastReviewedAt != null).length;
    // A saved completed counter cannot stand in for missing answer evidence.
    if (reviewed < checkpoint.completedCards ||
        reviewed >= ids.length ||
        !_sameCheckpoint(await progress.getDeckProgress(id), checkpoint)) {
      return null;
    }
    lease.validate(writing: true);
    // Ephemeral equality guard only; no word content or digest is stored.
    final hash = sha256.convert(utf8.encode(jsonEncode(
        words.map((word) => word.toJson()).toList()))).toString();
    return VocabularyTimeboxTarget._(checkpoint, module, index, hash);
  }
}
