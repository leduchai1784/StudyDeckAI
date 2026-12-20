import '../core/storage/user_scope.dart';
import '../features/skills/listening/models/dictation_model.dart';
import '../features/skills/listening/models/ipa_practice_attempt.dart';

/// A targeted listening practice suggestion, never a proficiency estimate.
///
/// The caller must obtain [ownerAttempts] from the same authenticated lease
/// and [publishedPairs] from the live approved IPA catalog (not demo data).
/// This selector deliberately does not load data or change Home CTA priority.
IpaMinimalPairCategory? selectIpaReviewPair({
  required UserLease lease,
  required Iterable<IpaPracticeAttempt> ownerAttempts,
  required Iterable<IpaMinimalPairCategory> publishedPairs,
  required DateTime now,
}) {
  if (lease.owner == null || !lease.isCurrent) return null;
  final oldest = now.subtract(const Duration(days: 14));
  final recentOriginals = ownerAttempts.where((attempt) {
    final completedAt = attempt.completedAt;
    return attempt.parentId == null &&
        completedAt != null &&
        !completedAt.isBefore(attempt.startedAt) &&
        !completedAt.isBefore(oldest) &&
        !completedAt.isAfter(now);
  }).toList()
    ..sort((a, b) {
      final latest = b.completedAt!.compareTo(a.completedAt!);
      return latest != 0 ? latest : a.id.compareTo(b.id);
    });

  final uniquePairs = <String, IpaMinimalPairCategory>{};
  final duplicateIds = <String>{};
  for (final pair in publishedPairs) {
    if (uniquePairs.containsKey(pair.id)) {
      duplicateIds.add(pair.id);
    } else {
      uniquePairs[pair.id] = pair;
    }
  }

  final seen = <String>{};
  for (final attempt in recentOriginals) {
    if (!seen.add(attempt.categoryId)) continue;
    final pair = uniquePairs[attempt.categoryId];
    if (pair == null ||
        duplicateIds.contains(pair.id) ||
        pair.soundPairTitle.trim().isEmpty ||
        pair.questions.length != attempt.questionIds.length ||
        pair.questions.map((q) => q.id).toSet().length !=
            pair.questions.length ||
        pair.questions.any((q) =>
            q.wordA.isEmpty ||
            q.wordB.isEmpty ||
            q.wordA == q.wordB ||
            (q.targetWord != q.wordA && q.targetWord != q.wordB)) ||
        !attempt.matches(pair)) {
      continue;
    }
    if (attempt.missed(pair).isNotEmpty) return lease.isCurrent ? pair : null;
  }
  return null;
}
