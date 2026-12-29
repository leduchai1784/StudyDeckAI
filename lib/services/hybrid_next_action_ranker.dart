import 'dart:math' as math;
import 'hybrid_review_ranker.dart';

/// Source-ready learning actions, not mastery or strict REC-01 admission.
class HybridNextActionInput {
  const HybridNextActionInput({required this.id, required this.skill,
    required this.completed, required this.total, required this.order});
  final String id, skill;
  final int? completed, total;
  final int order;
}

class HybridNextActionRanker {
  static const version = 'rec-action-next-v2';
  static const contentWeight = .30;
  static const goalWeight = .20;
  static const historyWeight = .15;
  static const supported = {'cefr', 'ielts', 'speaking', 'writing'};
  static const _ieltsGoals = {'luyện thi ielts', 'luyện thi chứng chỉ quốc tế'};
  static const _foundationGoals = {
    'xây nền tảng', 'giao tiếp', 'giao tiếp hàng ngày trôi chảy',
  };

  static double? goalAffinity(String skill, String? goal) {
    if (_ieltsGoals.contains(goal)) {
      if (skill == 'cefr') return 0;
      if (const {'ielts', 'speaking', 'writing'}.contains(skill)) return 1;
    }
    if (_foundationGoals.contains(goal)) {
      if (skill == 'cefr') return 1;
      if (skill == 'ielts') return 0;
      // IELTS reference Speaking/Writing are not verified general CEFR or
      // everyday conversation progression; leave affinity unknown.
    }
    return null;
  }

  static Set<String> eligibleSkills(HybridReviewPreferences preferences) =>
      preferences.skills.isNotEmpty
          ? preferences.skills.intersection(supported)
          : supported.where((skill) =>
              goalAffinity(skill, preferences.goal) != null).toSet();

  static double? score(HybridNextActionInput row,
      HybridReviewPreferences preferences) {
    if (row.id.isEmpty || !eligibleSkills(preferences).contains(row.skill) ||
        (row.completed == null) != (row.total == null)) {
      return null;
    }
    final completed = row.completed, total = row.total;
    if (completed != null &&
        (total == null || total <= 0 || completed < 0 || completed >= total)) {
      return null;
    }
    final content = preferences.skills.isEmpty ? null :
        1 / math.sqrt(preferences.skills.length);
    final goal = goalAffinity(row.skill, preferences.goal);
    // No explicit skill filter: rank on mapped goal only, not a synthetic
    // preference vector or history weight. Unknown completion stays null.
    final gap = completed == null || total == null || preferences.skills.isEmpty
        ? null : (total - completed) / total;
    var numerator = 0.0, denominator = 0.0;
    for (final (weight, value) in [
      (contentWeight, content), (goalWeight, goal), (historyWeight, gap),
    ]) {
      if (value == null) continue;
      numerator += weight * value;
      denominator += weight;
    }
    return denominator == 0 ? null : numerator / denominator;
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
