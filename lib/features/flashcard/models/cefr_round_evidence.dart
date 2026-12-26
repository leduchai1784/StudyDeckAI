import '../widgets/flashcard_mode_bottom_bar.dart';

typedef CefrRoundModeCount = ({
  FlashcardStudyMode mode,
  int answered,
  int passed,
});

/// Ephemeral evidence for a CEFR study round. Only call record after the
/// actual response has been accepted by the existing persistence path.
/// The last committed response to each distinct word wins. No historical
/// mastery is imported, and a binary pronunciation outcome is not an AI score.
class CefrRoundEvidence {
  final _responses = <int, ({FlashcardStudyMode mode, bool passed})>{};

  void record(int wordId, FlashcardStudyMode mode, bool passed) {
    _responses[wordId] = (mode: mode, passed: passed);
  }

  void clear() => _responses.clear();

  List<CefrRoundModeCount> summarize(Iterable<int> currentWordIds) {
    final ids = currentWordIds.toSet();
    final counts = <FlashcardStudyMode, ({int answered, int passed})>{};
    for (final entry in _responses.entries) {
      if (!ids.contains(entry.key)) continue;
      final response = entry.value;
      final previous = counts[response.mode] ?? (answered: 0, passed: 0);
      counts[response.mode] = (
        answered: previous.answered + 1,
        passed: previous.passed + (response.passed ? 1 : 0),
      );
    }
    return [
      for (final mode in FlashcardStudyMode.values)
        if (counts[mode] case final count?)
          (mode: mode, answered: count.answered, passed: count.passed),
    ];
  }
}
