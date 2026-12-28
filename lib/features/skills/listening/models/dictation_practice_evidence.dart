import 'dictation_model.dart';

/// Session-local first-check evidence. Editing, revealing/copying reference
/// text, navigating between sentences, or practicing the same sentence again
/// cannot change the original submitted response.
class DictationPracticeEvidence {
  final Map<int, String> _firstChecks = {};
  final Set<int> _seenReference = {};
  final Set<int> _nonSystemTtsAttempted = {};
  final Set<int> _confirmedSystemTts = {};
  final Set<int> _verifiedSystemTtsFirstChecks = {};
  int _latestPlaybackGeneration = -1;
  int? _activePlaybackIndex;
  int? _latestPlaybackIndex;
  bool _activeSystemTts = false;

  /// Record a started attempt, not playback proof. A non-system source
  /// attempted before the first check makes that row ineligible, even if
  /// playback later fails (a partial recording cannot be ruled out).
  void beginPlayback(int index, int generation, {required bool systemTts}) {
    if (index < 0 || generation <= _latestPlaybackGeneration) return;
    _latestPlaybackGeneration = generation;
    _activePlaybackIndex = index;
    _latestPlaybackIndex = index;
    _activeSystemTts = systemTts;
    if (_seenReference.contains(index)) return;
    _confirmedSystemTts.remove(index);
    if (!systemTts) _nonSystemTtsAttempted.add(index);
  }

  /// A playback adapter must supply actual completion acknowledgement, not
  /// dispatch success. Superseded, cancelled, duplicate and post-check events
  /// cannot become fresh evidence for another request or original check.
  void confirmSystemTtsCompletion(int index, int generation,
      {required bool confirmedByPlugin}) {
    if (_activePlaybackIndex != index ||
        generation != _latestPlaybackGeneration || !_activeSystemTts) {
      return;
    }
    _activePlaybackIndex = null;
    _activeSystemTts = false;
    if (confirmedByPlugin && !_seenReference.contains(index)) {
      _confirmedSystemTts.add(index);
    }
  }

  void cancelPlayback(int generation) {
    if (generation != _latestPlaybackGeneration) return;
    _activePlaybackIndex = null;
    _activeSystemTts = false;
  }

  /// A matching current playback error invalidates uncommitted proof even
  /// if an asynchronous completion callback was delivered first.
  void markPlaybackFailed(int index, int generation) {
    if (generation != _latestPlaybackGeneration || _latestPlaybackIndex != index) {
      return;
    }
    if (!_seenReference.contains(index)) _confirmedSystemTts.remove(index);
    cancelPlayback(generation);
  }

  /// A companion may only describe *all* original checked responses; a
  /// mixture remains the original ordinary score, not partial TTS scoring.
  Set<int>? get verifiedSystemTtsFirstCheckIndices =>
      _firstChecks.isNotEmpty &&
          _firstChecks.length == _verifiedSystemTtsFirstChecks.length &&
          _verifiedSystemTtsFirstChecks.containsAll(_firstChecks.keys)
      ? Set.unmodifiable(_verifiedSystemTtsFirstChecks)
      : null;

  int get checkedCount => _firstChecks.length;
  String? answerAt(int index) => _firstChecks[index];

  bool checked(int index, String text, {bool selectedSystemTts = false}) {
    final trimmed = text.trim();
    if (trimmed.isEmpty || _seenReference.contains(index)) return false;
    _firstChecks.putIfAbsent(index, () => trimmed);
    if (selectedSystemTts && _confirmedSystemTts.contains(index) &&
        !_nonSystemTtsAttempted.contains(index)) {
      _verifiedSystemTtsFirstChecks.add(index);
    }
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
    _nonSystemTtsAttempted.clear();
    _confirmedSystemTts.clear();
    _verifiedSystemTtsFirstChecks.clear();
    _activePlaybackIndex = null;
    _latestPlaybackIndex = null;
    _activeSystemTts = false;
    // Keep the generation watermark across the lifetime of this instance.
    // A queued callback after clear must never authorize a new session.
  }
}
