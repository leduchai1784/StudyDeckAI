import '../models/speaking_model.dart';

/// Direct text observations, not an assessment of spoken audio. A vocabulary
/// match means occurrence only; it does not prove appropriate usage or range.
class SpeakingTextEvidence {
  const SpeakingTextEvidence._(this.wordCount, this.vocabularyMatches);

  final int wordCount;
  final List<String> vocabularyMatches;

  // Whole Unicode letter/mark/number runs keep a word with diacritics or
  // an identifier intact. Numbers alone do not count as written words.
  static final _token = RegExp(
    r"[\p{L}\p{M}\p{N}]+(?:['’][\p{L}\p{M}\p{N}]+)*",
    unicode: true,
  );
  static final _letter = RegExp(r'\p{L}', unicode: true);
  static final _space = RegExp(r'\s+');

  static List<RegExpMatch> _tokens(String text) =>
      _token.allMatches(text).toList();

  // Compare the actual source span, not a reconstructed token sequence.
  // Whitespace and apostrophe variants are normalized; punctuation and
  // numbers between words must not silently disappear.
  static String _literal(
      String text, List<RegExpMatch> tokens, int from, int count) =>
      text
          .substring(tokens[from].start, tokens[from + count - 1].end)
          .toLowerCase()
          .replaceAll('’', "'")
          .replaceAll(_space, ' ');

  static SpeakingTextEvidence? observe(
    SpeakingQuestion question,
    String typedAnswer,
  ) {
    final words = _tokens(typedAnswer);
    final wordCount = words
        .where((word) => _letter.hasMatch(word.group(0)!))
        .length;
    if (wordCount == 0) return null;
    final matched = <String>[];
    final seen = <String>{};
    for (final item in question.usefulVocab) {
      final phrase = _tokens(item.word);
      if (phrase.isEmpty ||
          phrase.length > words.length ||
          !phrase.any((word) => _letter.hasMatch(word.group(0)!))) {
        continue;
      }
      final key = _literal(item.word, phrase, 0, phrase.length);
      if (!seen.add(key)) continue;
      for (var i = 0; i <= words.length - phrase.length; i++) {
        if (_literal(typedAnswer, words, i, phrase.length) == key) {
          matched.add(item.word.trim());
          break;
        }
      }
    }
    return SpeakingTextEvidence._(wordCount, List.unmodifiable(matched));
  }
}

/// A learner's explicit content checklist, not an AI or IELTS grade.
/// A missing choice is distinct from a negative choice. No total is returned
/// until every item in the actual question-specific checklist is assessed.
class SpeakingContentReview {
  SpeakingContentReview(SpeakingQuestion question)
      : criteria = List.unmodifiable(_criteria(question));

  final List<String> criteria;
  final _choices = <int, bool>{};

  static List<String> _criteria(SpeakingQuestion question) {
    if (question.part == SpeakingPart.part2) {
      final points = <String>{
        for (final point in question.cueCardPrompts ?? const <String>[])
          if (point.trim().isNotEmpty) point.trim(),
      };
      return [
        'Trả lời đúng chủ đề chính',
        ...points,
        'Trình bày các ý theo thứ tự dễ hiểu',
      ];
    }
    if (question.part == SpeakingPart.part3) {
      return const [
        'Trả lời trực tiếp câu hỏi',
        'Nêu quan điểm và lý do',
        'Có ví dụ hoặc dẫn chứng',
        'Các ý liên kết với nhau',
      ];
    }
    return const [
      'Trả lời trực tiếp câu hỏi',
      'Mở rộng câu trả lời bằng lý do hoặc ví dụ',
      'Trình bày ý dễ hiểu',
    ];
  }

  bool? choice(int index) => _choices[index];
  int get answered => _choices.length;
  bool get isComplete => answered == criteria.length;
  int? get score => isComplete
      ? _choices.values.where((choice) => choice).length
      : null;

  void select(int index, bool value) {
    RangeError.checkValidIndex(index, criteria);
    _choices[index] = value;
  }
}
