import 'dart:math' as math;

/// Existing route actions only; this is not the strict REC-01 content registry.
/// Preferences originate from the already saved roadmap or onboarding choices.
class HybridReviewPreferences {
  HybridReviewPreferences({String? goal, required Set<String> skills})
      : goal = goal?.trim().toLowerCase(),
        skills = Set.unmodifiable({
          for (final skill in skills)
            if (skill != 'noPreference')
              skill == 'vocabulary' ? 'cefr' : skill,
        });

  final String? goal;
  final Set<String> skills;

  bool sameContent(HybridReviewPreferences other) =>
      goal == other.goal && skills.length == other.skills.length &&
      skills.containsAll(other.skills);
}

class HybridReviewInput {
  const HybridReviewInput({
    required this.id,
    required this.skill,
    required this.timestamp,
    required this.tieOrder,
    this.missRate,
  });

  final String id, skill;
  final DateTime timestamp;
  final int tieOrder;

  /// Same-owner, exact current assessed receipt only. Unknown stays null;
  /// never infer gaps from blanks or count a prior source's deck score.
  final double? missRate;
}

/// Versioned action-ranking policy. Reuse the REC-01 weighted feature
/// interpretation, not its content admission flags. Resume and SRS due have
/// hard priority outside this ranker; no synthetic urgency/history or duration.
/// Missing features are excluded from the denominator, not scored as zero.
class HybridReviewRanker {
  static const version = 'rec-action-review-v1';
  static const contentWeight = .30;
  static const missWeight = .25;
  static const goalWeight = .20;

  // Goal affinity follows the existing EntryCheck starter preference. This
  // is an app routing policy, not an inferred CEFR level or expert judgment.
  static double? _goalMatch(String skill, String? goal) {
    if (goal == 'luyện thi ielts' ||
        goal == 'luyện thi chứng chỉ quốc tế') {
      if (const {'grammar', 'reading', 'ielts'}.contains(skill)) return 1;
      if (skill == 'cefr') return 0;
    } else if (const {
      'xây nền tảng', 'giao tiếp', 'giao tiếp hàng ngày trôi chảy',
    }.contains(goal)) {
      if (skill == 'cefr') return 1;
      if (const {'grammar', 'reading', 'ielts'}.contains(skill)) return 0;
    }
    // A Dictation topic has no exact goal affiliation in this action DTO.
    return null;
  }

  static double? score(HybridReviewInput input, HybridReviewPreferences profile) {
    final miss = input.missRate;
    if (miss != null && (!miss.isFinite || miss < 0 || miss > 1)) return null;
    // One-hot module vs existing selected multi-hot module preferences.
    final content = profile.skills.isEmpty ? null :
        (profile.skills.contains(input.skill) ? 1 / math.sqrt(profile.skills.length) : 0.0);
    final goal = _goalMatch(input.skill, profile.goal);
    final features = <(double, double?)>[
      (contentWeight, content),
      (missWeight, miss),
      (goalWeight, goal),
    ];
    var numerator = 0.0, denominator = 0.0;
    for (final (weight, value) in features) {
      if (value == null) continue;
      numerator += weight * value;
      denominator += weight;
    }
    return denominator == 0 ? null : numerator / denominator;
  }

  /// At least two independently validated actions plus actual miss evidence
  /// and an explicit preference feature are necessary to call this Hybrid.
  /// Otherwise the existing deterministic review policy owns selection.
  static String? choose(List<HybridReviewInput> inputs,
      HybridReviewPreferences profile) {
    if (inputs.length < 2 ||
        inputs.map((item) => item.id).toSet().length != inputs.length ||
        inputs.any((item) => item.id.isEmpty || item.skill.isEmpty) ||
        !inputs.any((item) => item.missRate != null) ||
        (profile.skills.isEmpty &&
            !inputs.any((item) => _goalMatch(item.skill, profile.goal) != null))) {
      return null;
    }
    final ranked = <({HybridReviewInput input, double score})>[];
    for (final input in inputs) {
      final value = score(input, profile);
      if (value == null) return null;
      ranked.add((input: input, score: value));
    }
    ranked.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      final byTime = b.input.timestamp.compareTo(a.input.timestamp);
      if (byTime != 0) return byTime;
      final byOrder = a.input.tieOrder.compareTo(b.input.tieOrder);
      return byOrder != 0 ? byOrder : a.input.id.compareTo(b.input.id);
    });
    return ranked.first.input.id;
  }
}
