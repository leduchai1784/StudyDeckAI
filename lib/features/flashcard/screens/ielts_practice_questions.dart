import 'dart:math';

import '../../../models/edu_word.dart';

class IeltsPracticeQuestion {
  const IeltsPracticeQuestion._(this.word, this.options, this.correctIndex);

  final EduWord word;
  final List<String> options;
  final int correctIndex;
}

String _canonical(String text) =>
    text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

Set<String> _parts(String text) => text
    .split(RegExp(r'[,;|/]'))
    .map(_canonical)
    .where((part) => part.isNotEmpty)
    .toSet();

/// Uses only real glosses of this deck; overlapping senses do not compete.
List<IeltsPracticeQuestion> buildIeltsPracticeQuestions(
  List<EduWord> words, {
  Random? random,
}) {
  final rng = random ?? Random();
  final ids = <int>{};
  final candidates = <({EduWord word, String headword, Set<String> glosses})>[];
  final glossesByHeadword = <String, Set<String>>{};
  for (final word in words) {
    final headword = _canonical(word.title);
    final glosses = _parts(word.viword);
    if (headword.isEmpty || glosses.isEmpty || !ids.add(word.id)) continue;
    candidates.add((word: word, headword: headword, glosses: glosses));
    glossesByHeadword.putIfAbsent(headword, () => <String>{}).addAll(glosses);
  }
  if (glossesByHeadword.length < 2) return const [];
  candidates.shuffle(rng);
  final prompted = <String>{};
  final questions = <IeltsPracticeQuestion>[];
  for (final candidate in candidates) {
    if (prompted.contains(candidate.headword)) continue;
    final seen = {...glossesByHeadword[candidate.headword]!};
    final correct = candidate.word.viword.trim();
    final options = [correct];
    final start = rng.nextInt(candidates.length);
    for (var i = 0; i < candidates.length && options.length < 4; i++) {
      final other = candidates[(start + i) % candidates.length];
      if (other.headword == candidate.headword ||
          other.glosses.any(seen.contains)) {
        continue;
      }
      seen.addAll(other.glosses);
      options.add(other.word.viword.trim());
    }
    if (options.length < 2) continue;
    prompted.add(candidate.headword);
    options.shuffle(rng);
    questions.add(
      IeltsPracticeQuestion._(
        candidate.word,
        List.unmodifiable(options),
        options.indexOf(correct),
      ),
    );
  }
  return List.unmodifiable(questions);
}
