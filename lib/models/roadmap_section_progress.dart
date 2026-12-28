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

enum OriginalPracticeSection { reading, readingTyped, listening, grammar }

/// Profile-only coverage from exact local activity receipts, without altering
/// shared roadmap units or combining them with standard IELTS outcomes.
class ProfileCoverageEvidence {
  const ProfileCoverageEvidence._(this.state, this.completed, this.total);

  factory ProfileCoverageEvidence.count(int completed, {int? total}) {
    if (completed < 0 || (total != null && (total <= 0 || completed > total))) {
      throw ArgumentError('Invalid Profile coverage counts');
    }
    return ProfileCoverageEvidence._(
      total == null ? RoadmapProgressState.countOnly : RoadmapProgressState.measured,
      completed,
      total,
    );
  }

  const ProfileCoverageEvidence.notTracked()
      : this._(RoadmapProgressState.notTracked, null, null);

  const ProfileCoverageEvidence.readFailed()
      : this._(RoadmapProgressState.readFailed, null, null);

  final RoadmapProgressState state;
  final int? completed;
  final int? total;
  double? get fraction => total == null ? null : completed! / total!;
}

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

/// Completion-only Profile evidence. A separate measured subpart is useful
/// when the combined Speaking denominator is unavailable; no double-counting.
class CompletionProfileSnapshot {
  const CompletionProfileSnapshot({
    required this.speaking,
    required this.shadowing,
    required this.writing,
    this.starter = const ProfileCoverageEvidence.notTracked(),
    this.forecast,
    this.roulette,
    this.currentTask2,
  });
  final ProfileCoverageEvidence speaking, shadowing, writing, starter;
  // Current published text Task 2 practice is not legacy original Writing.
  final ProfileCoverageEvidence? currentTask2;
  final ProfileCoverageEvidence? forecast, roulette;

  Iterable<ProfileCoverageEvidence> get all => [
    speaking,
    shadowing,
    writing,
    starter,
    if (forecast != null) forecast!,
    if (roulette != null) roulette!,
    if (currentTask2 != null) currentTask2!,
  ];
}

class RoadmapProgressSnapshot {
  RoadmapProgressSnapshot(
    Map<RoadmapSection, RoadmapSectionProgress> sections, {
    Map<OriginalPracticeSection, ProfileCoverageEvidence> originalPractice =
        const {},
    this.completion,
    this.authoredDictation,
  }) : originalPractice = Map.unmodifiable(originalPractice),
       sections = Map.unmodifiable({
        for (final section in RoadmapSection.values)
          section:
              sections[section] ?? const RoadmapSectionProgress.notTracked(),
      });

  final Map<RoadmapSection, RoadmapSectionProgress> sections;

  /// Separately authored StudyDeck practice, never mixed into IELTS results
  /// or the ordinary server-backed Grammar coverage.
  final Map<OriginalPracticeSection, ProfileCoverageEvidence> originalPractice;
  final CompletionProfileSnapshot? completion;

  /// Profile-only latest retained coverage of the exact authored themes.
  /// Kept separate from the bounded historical general Dictation counter.
  final ProfileCoverageEvidence? authoredDictation;

  RoadmapSectionProgress operator [](RoadmapSection section) =>
      sections[section]!;
}
