import 'dictation_model.dart';

/// Session-local first-check evidence. Editing, revealing/copying reference
/// text, navigating between sentences, or practicing the same sentence again
/// cannot change the original submitted response.
class DictationPracticeEvidence {
  final Map<int, String> _firstChecks = {};
  final Set<int> _seenReference = {};

  int get checkedCount => _firstChecks.length;
  String? answerAt(int index) => _firstChecks[index];

  bool checked(int index, String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty || _seenReference.contains(index)) return false;
    _firstChecks.putIfAbsent(index, () => trimmed);
    // Feedback displays the reference words even if the learner doesn't press
    // the separate reveal button. A further check is practice, not new evidence.
    _seenReference.add(index);
    return true;
  }

  void revealed(int index) => _seenReference.add(index);

  bool isExact(int index, DictationSentence sentence) {
    final answer = answerAt(index);
    return answer != null && sentence.isAccurate(answer);
  }

  double? accuracyAt(int index, DictationSentence sentence) {
    final answer = answerAt(index);
    return answer == null ? null : sentence.calculateAccuracy(answer);
  }

  /// Existing LCS word-match ratio averaged over checked sentences only.
  double? average(List<DictationSentence> sentences) {
    var sum = 0.0;
    var count = 0;
    for (var i = 0; i < sentences.length; i++) {
      final accuracy = accuracyAt(i, sentences[i]);
      if (accuracy == null) continue;
      sum += accuracy;
      ++count;
    }
    return count == 0 ? null : sum / count;
  }

  int exactCount(List<DictationSentence> sentences) {
    var count = 0;
    for (var i = 0; i < sentences.length; i++) {
      if (isExact(i, sentences[i])) ++count;
    }
    return count;
  }

  List<DictationSentence> toReview(List<DictationSentence> sentences) => [
        for (var i = 0; i < sentences.length; i++)
          if (!isExact(i, sentences[i])) sentences[i],
      ];

  void clear() {
    _firstChecks.clear();
    _seenReference.clear();
  }
}
