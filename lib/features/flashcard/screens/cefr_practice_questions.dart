import 'dart:math';

import '../../../models/edu_word.dart';

class CefrPracticeQuestion {
  const CefrPracticeQuestion._(this.word, this.options, this.correctIndex);
  final EduWord word;
  final List<String> options;
  final int correctIndex;
}

String cefrPracticeCanonical(String text) =>
    text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

Iterable<String> _glossParts(String text) => text
    .split(RegExp(r'[,;|/]'))
    .map(cefrPracticeCanonical)
    .where((part) => part.isNotEmpty);

/// Uses only actual Vietnamese glosses; never synthesizes filler choices.
/// Shared glosses and duplicate headwords are excluded per question. At
/// least one distinct distractor is required, with a maximum of four choices.
List<CefrPracticeQuestion> buildCefrPracticeQuestions(
  List<EduWord> words, {
  Random? random,
}) {
  final rng = random ?? Random();
  final ids = <int>{};
  final candidates =
      words
          .where(
            (word) =>
                word.title.trim().isNotEmpty &&
                _glossParts(word.viword).isNotEmpty &&
                ids.add(word.id),
          )
          .toList()
        ..shuffle(rng);
  if (candidates.length < 2) return const [];
  final questions = <CefrPracticeQuestion>[];
  final prompted = <String>{};
  for (final word in candidates) {
    final headword = cefrPracticeCanonical(word.title);
    if (prompted.contains(headword)) continue;
    final equivalentGlosses = candidates
        .where((peer) => cefrPracticeCanonical(peer.title) == headword)
        .expand((peer) => _glossParts(peer.viword))
        .toSet();
    final options = [word.viword.trim()];
    // Rotate through the already shuffled pool without copying it per word.
    final offset = rng.nextInt(candidates.length);
    for (var i = 0; i < candidates.length && options.length < 4; i++) {
      final other = candidates[(offset + i) % candidates.length];
      if (cefrPracticeCanonical(other.title) == headword) continue;
      final parts = _glossParts(other.viword);
      if (parts.any(equivalentGlosses.contains)) continue;
      equivalentGlosses.addAll(parts);
      options.add(other.viword.trim());
    }
    if (options.length < 2) continue;
    prompted.add(headword);
    options.shuffle(rng);
    questions.add(
      CefrPracticeQuestion._(
        word,
        List.unmodifiable(options),
        options.indexOf(word.viword.trim()),
      ),
    );
    if (questions.length == 5) break;
  }
  return List.unmodifiable(questions);
}
