enum RoadmapSection {
  cefr,
  grammar,
  listening,
  reading,
  speaking,
  writing,
  ielts,
  ipa,
  dictation,
}

enum RoadmapProgressUnit {
  deckCards,
  lessons,
  submittedTests,
  sentences,
  soundPairs,
}

enum RoadmapProgressState { measured, countOnly, notTracked, readFailed }

/// Counts describe activity, not mastery or a placement result.
class RoadmapSectionProgress {
  const RoadmapSectionProgress._(
    this.unit,
    this.state,
    this.completed,
    this.total,
  );

  factory RoadmapSectionProgress.count(
    RoadmapProgressUnit unit,
    int completed, {
    int? total,
  }) {
    if (completed < 0 || (total != null && (total <= 0 || completed > total))) {
      throw ArgumentError('Invalid progress counts');
    }
    return RoadmapSectionProgress._(
      unit,
      total == null
          ? RoadmapProgressState.countOnly
          : RoadmapProgressState.measured,
      completed,
      total,
    );
  }

  const RoadmapSectionProgress.notTracked()
    : this._(null, RoadmapProgressState.notTracked, null, null);

  const RoadmapSectionProgress.readFailed()
    : this._(null, RoadmapProgressState.readFailed, null, null);

  final RoadmapProgressUnit? unit;
  final RoadmapProgressState state;
  final int? completed;
  final int? total;

  /// Null means that a percentage cannot be calculated (not zero).
  double? get fraction => total == null ? null : completed! / total!;
}

class RoadmapProgressSnapshot {
  RoadmapProgressSnapshot(Map<RoadmapSection, RoadmapSectionProgress> sections)
    : sections = Map.unmodifiable({
        for (final section in RoadmapSection.values)
          section:
              sections[section] ?? const RoadmapSectionProgress.notTracked(),
      });

  final Map<RoadmapSection, RoadmapSectionProgress> sections;

  RoadmapSectionProgress operator [](RoadmapSection section) =>
      sections[section]!;
}
