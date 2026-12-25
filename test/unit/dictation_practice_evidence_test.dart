import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_model.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_practice_evidence.dart';

const sentences = [
  DictationSentence(sentenceNumber: 1, targetText: 'Robots assist humans.'),
  DictationSentence(sentenceNumber: 2, targetText: 'People build robots.'),
];

void main() {
  test('no explicit check is no score, not a fabricated zero', () {
    final evidence = DictationPracticeEvidence();
    expect(evidence.checkedCount, 0);
    expect(evidence.average(sentences), isNull);
    expect(evidence.accuracyAt(0, sentences[0]), isNull);
    expect(evidence.toReview(sentences), sentences);
  });

  test('reference alignment is optimal and deterministic for repeated words', () {
    const repeated = DictationSentence(sentenceNumber: 1, targetText: 'go go now');
    expect(
      repeated.alignTargetWords('go now').map((word) => word.matched),
      [true, false, true],
    );
    expect(repeated.calculateAccuracy('go now'), 2 / 3);
    expect(repeated.isAccurate('go now'), isFalse);
    const reordered = DictationSentence(sentenceNumber: 1, targetText: 'a b');
    expect(
      reordered.alignTargetWords('b a').map((word) => word.matched),
      [true, false],
    );
    expect(reordered.calculateAccuracy('b a'), .5);
    const omitted = DictationSentence(sentenceNumber: 1, targetText: 'one two one three');
    expect(
      omitted.alignTargetWords('extra one one three').map((word) => word.matched),
      [true, false, true, true],
    );
    expect(omitted.calculateAccuracy('extra one one three'), .75);
  });

  test('punctuation-only reference tokens are neutral, not scored words', () {
    const sentence = DictationSentence(sentenceNumber: 1, targetText: 'Ready — set go!');
    final matches = sentence.alignTargetWords('extra extra Ready set go');
    expect(matches.map((word) => word.text), ['Ready', '—', 'set', 'go!']);
    expect(matches.map((word) => word.matched), [true, null, true, true]);
    expect(sentence.calculateAccuracy('extra extra Ready set go'), 1.0);
    expect(sentence.isAccurate('extra extra Ready set go'), isFalse);
    expect(sentence.alignTargetWords('').map((word) => word.matched),
        [false, null, false, false]);
    expect(sentence.calculateAccuracy(''), 0.0);
  });

  test('new aligned coverage preserves the previous LCS ratio', () {
    List<String> tokens(String text) => text.toLowerCase()
        .replaceAll(RegExp(r'[^\w\s]'), '').trim()
        .split(RegExp(r'\s+')).where((word) => word.isNotEmpty).toList();

    double previousCoverage(String target, String response) {
      final t = tokens(target), u = tokens(response);
      if (t.isEmpty) return 1.0;
      if (u.isEmpty) return 0.0;
      final dp = List.generate(u.length + 1,
          (_) => List<int>.filled(t.length + 1, 0));
      for (var i = 1; i <= u.length; i++) {
        for (var j = 1; j <= t.length; j++) {
          dp[i][j] = u[i - 1] == t[j - 1]
              ? dp[i - 1][j - 1] + 1
              : dp[i - 1][j] > dp[i][j - 1]
                  ? dp[i - 1][j]
                  : dp[i][j - 1];
        }
      }
      return dp[u.length][t.length] / t.length;
    }

    const samples = [
      '', '!', 'a', 'a a', 'a b', 'b a', 'a — b', 'a, b.',
      '  b   a ', 'extra extra a b', 'a b b a',
    ];
    for (final target in samples) {
      final sentence = DictationSentence(sentenceNumber: 1, targetText: target);
      for (final response in samples) {
        expect(sentence.calculateAccuracy(response), previousCoverage(target, response),
            reason: 'LCS parity for target "$target" and response "$response"');
      }
    }
  });

  test('first checked text is immutable after feedback or copy', () {
    final evidence = DictationPracticeEvidence();
    expect(evidence.checked(0, 'Robots'), isTrue);
    evidence.revealed(0);
    expect(evidence.checked(0, sentences[0].targetText), isFalse);
    expect(evidence.answerAt(0), 'Robots');
    expect(evidence.checkedCount, 1);
    expect(evidence.average(sentences), closeTo(1 / 3, .001));
    expect(evidence.exactCount(sentences), 0);
    expect(evidence.toReview(sentences), sentences);
  });

  test('reveal before explicit check cannot manufacture a correct receipt', () {
    final evidence = DictationPracticeEvidence();
    evidence.revealed(0);
    expect(evidence.checked(0, sentences[0].targetText), isFalse);
    expect(evidence.average(sentences), isNull);
    expect(evidence.checkedCount, 0);
  });

  test('coverage, exact match and checked word-match average are distinct', () {
    final evidence = DictationPracticeEvidence();
    expect(evidence.checked(0, 'wrong'), isTrue);
    expect(evidence.average(sentences), 0);
    expect(evidence.checked(1, 'People build robots.'), isTrue);
    expect(evidence.average(sentences), .5);
    expect(evidence.checkedCount, 2);
    expect(evidence.exactCount(sentences), 1);
    expect(evidence.toReview(sentences), [sentences[0]]);
    evidence.clear();
    expect(evidence.average(sentences), isNull);
    expect(evidence.checkedCount, 0);
  });
}
