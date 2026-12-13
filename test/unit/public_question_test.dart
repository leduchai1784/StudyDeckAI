import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/models/question.dart';

void main() {
  Map<String, dynamic> sample() => {
        'question_id': 'synthetic.q',
        'question_type': 'multiple_choice',
        'question_text': 'Synthetic question',
        'question_options': [
          {'id': 'A', 'text': 'A choice'}
        ],
        'display_metadata': <String, dynamic>{},
      };

  test('Public question preserves only five display fields', () {
    expect(PublicQuestionDto.fromJson(sample()).toJson(), sample());
  });
  test('Scorer columns at top level are rejected', () {
    expect(
        () => PublicQuestionDto.fromJson({...sample(), 'correct_answer': 'A'}),
        throwsFormatException);
  });
  test('Scorer flags nested in options are rejected before caching', () {
    final data = sample();
    data['question_options'] = [
      {'id': 'A', 'is_correct': true}
    ];
    expect(() => PublicQuestionDto.fromJson(data), throwsFormatException);
  });
  test('Legacy row DTO no longer accepts or serializes answer keys', () {
    final row = {'id': 'q', 'quiz_id': 'quiz', 'content': 'Synthetic'};
    expect(QuestionModel.fromJson(row).toJson().containsKey('correct_answer'),
        isFalse);
    expect(() => QuestionModel.fromJson({...row, 'correct_answer': 'A'}),
        throwsFormatException);
  });
}
