import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/skills/speaking/models/speaking_model.dart';
import 'package:studydeck_ai/features/skills/speaking/services/speaking_text_assessment.dart';

SpeakingQuestion question(SpeakingPart part, {List<String>? points}) =>
    SpeakingQuestion(
      id: 'fixture',
      part: part,
      questionText: 'Tell me about a place.',
      cueCardPrompts: points,
      ideaHints: const [],
      usefulVocab: const [
        SpeakingVocabItem(word: 'city', ipa: '', meaning: '', example: ''),
        SpeakingVocabItem(word: 'good idea', ipa: '', meaning: '', example: ''),
        SpeakingVocabItem(word: 'GOOD IDEA', ipa: '', meaning: '', example: ''),
        SpeakingVocabItem(word: "don't", ipa: '', meaning: '', example: ''),
      ],
      sampleAnswerBand8: '',
    );

void main() {
  test('no typed words means no text observation', () {
    final q = question(SpeakingPart.part1);
    expect(SpeakingTextEvidence.observe(q, ' 123 !? '), isNull);
    expect(SpeakingTextEvidence.observe(q, ''), isNull);
  });

  test('direct occurrence is token-bound, case insensitive and distinct', () {
    final q = question(SpeakingPart.part1);
    final result = SpeakingTextEvidence.observe(
        q, 'Electricity! A GOOD IDEA, good idea. I don’t agree.')!;
    expect(result.wordCount, 9);
    expect(result.vocabularyMatches, ['good idea', "don't"]);
    expect(() => result.vocabularyMatches.clear(), throwsUnsupportedError);
  });

  test('reordered vocabulary words and substrings are not phrase matches', () {
    final q = question(SpeakingPart.part1);
    final result = SpeakingTextEvidence.observe(
        q, 'I notice a good new idea and cityscape.')!;
    expect(result.vocabularyMatches, isEmpty);
  });


  test('Unicode words and identifiers never create embedded English matches', () {
    final q = question(SpeakingPart.part1);
    final result = SpeakingTextEvidence.observe(q,
        'đcity city2 2city cityscape cafe\u0301 đừng 城市city city\u0301 123')!;
    expect(result.wordCount, 8);
    expect(result.vocabularyMatches, isEmpty);
  });

  test('Literal phrase does not join across punctuation or intervening numbers',
      () {
    final q = question(SpeakingPart.part1);
    final result = SpeakingTextEvidence.observe(
        q, 'Good. idea; good 123 idea; good—idea.')!;
    expect(result.wordCount, 6);
    expect(result.vocabularyMatches, isEmpty);

    final positive = SpeakingTextEvidence.observe(
        q, 'A GOOD\nIDEA outside the city. I don’t agree.')!;
    expect(positive.wordCount, 9);
    expect(positive.vocabularyMatches, ['city', 'good idea', "don't"]);
  });

  test('all answers are needed before a learner self-review score exists', () {
    final review = SpeakingContentReview(question(SpeakingPart.part1));
    expect(review.score, isNull);
    expect(review.choice(0), isNull);
    review.select(0, false);
    expect(review.choice(0), isFalse);
    expect(review.score, isNull);
    expect(review.answered, 1);
    review.select(1, true);
    review.select(2, false);
    expect(review.isComplete, isTrue);
    expect(review.score, 1);
    review.select(0, true);
    expect(review.score, 2);
    expect(review.answered, 3);
    expect(() => review.select(3, true), throwsRangeError);
  });

  test('cue checklist uses actual prompt points and no blank duplicate rows', () {
    final review = SpeakingContentReview(question(SpeakingPart.part2,
        points: ['Where it is', '', ' Where it is ', 'When you visited']));
    expect(review.criteria, [
      'Trả lời đúng chủ đề chính',
      'Where it is',
      'When you visited',
      'Trình bày các ý theo thứ tự dễ hiểu',
    ]);
    final other = SpeakingContentReview(question(SpeakingPart.part3));
    for (var i = 0; i < other.criteria.length; i++) {
      other.select(i, false);
    }
    expect(other.score, 0);
    expect(review.score, isNull);
  });
}
