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
