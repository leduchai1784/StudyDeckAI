final _letter = RegExp(r'[A-Za-zÀ-ÖØ-öø-ÿĀ-žẠ-ỹ]');

/// Approximate English-practice word count. Count whitespace-delimited tokens
/// containing a letter, rather than digits or punctuation alone. This is a
/// minimum-text preflight, not an IELTS assessment or the wire word_count.
int countWritingPracticeWords(String text) =>
    text.split(RegExp(r'\s+')).where(_letter.hasMatch).length;
