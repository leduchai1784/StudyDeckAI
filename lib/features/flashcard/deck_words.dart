import '../../models/edu_word.dart';

/// Resolve a presentation deck using existing IDs, preserving stored card order.
List<EduWord> wordsForDeck(Map<String, List<EduWord>> grouped, String deckId) {
  final key = deckId.toUpperCase();
  if (grouped.containsKey(key)) return List.of(grouped[key]!);
  final seen = <int>{};
  final catalog = [
    for (final entry
        in grouped.entries.where((entry) => entry.key != 'PERSONAL'))
      for (final word in entry.value)
        if (word.customDeckId?.toUpperCase() == key && seen.add(word.id)) word
  ];
  if (catalog.isNotEmpty) return catalog;
  return [
    for (final words in [grouped['PERSONAL'] ?? <EduWord>[]])
      for (final word in words)
        if (word.customDeckId?.toUpperCase() == key && seen.add(word.id)) word
  ];
}
