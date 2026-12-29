import 'dart:math' as math;
import 'hybrid_review_ranker.dart';

/// New reference-practice actions, not mastery or strict REC-01 registry.
class HybridNextActionInput {
  const HybridNextActionInput({required this.id, required this.skill,
    required this.completed, required this.total, required this.order});
  final String id, skill;
  final int completed, total, order;
}

class HybridNextActionRanker {
  static const version = 'rec-action-next-v1';
  static const contentWeight = .30;
  static const goalWeight = .20;
  static const historyWeight = .15;

  static double? score(HybridNextActionInput row,
      HybridReviewPreferences preferences) {
    if (row.id.isEmpty || row.total <= 0 || row.completed < 0 ||
        row.completed >= row.total ||
        !const {'speaking', 'writing'}.contains(row.skill) ||
        !preferences.skills.contains(row.skill)) {
      return null;
    }
    final content = 1 / math.sqrt(preferences.skills.length);
    final gap = (row.total - row.completed) / row.total;
    // Both reference source types are IELTS practice; other goal affinity
    // is unknown, not a deficiency or a proficiency claim.
    final goal = const {'luyện thi ielts', 'luyện thi chứng chỉ quốc tế'}
        .contains(preferences.goal) ? 1.0 : null;
    return (contentWeight * content + historyWeight * gap +
            (goal == null ? 0 : goalWeight * goal)) /
        (contentWeight + historyWeight + (goal == null ? 0 : goalWeight));
  }

  static String? choose(List<HybridNextActionInput> candidates,
      HybridReviewPreferences preferences) {
    if (candidates.length < 2 ||
        candidates.map((row) => row.id).toSet().length != candidates.length) {
      return null;
    }
    final ranked = <({HybridNextActionInput row, double score})>[];
    for (final row in candidates) {
      final value = score(row, preferences);
      if (value == null) return null;
      ranked.add((row: row, score: value));
    }
    ranked.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      final byOrder = a.row.order.compareTo(b.row.order);
      return byOrder != 0 ? byOrder : a.row.id.compareTo(b.row.id);
    });
    return ranked.first.row.id;
  }
}
