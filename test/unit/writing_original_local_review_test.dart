import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_original_local_review.dart';
import 'package:studydeck_ai/features/skills/writing/data/writing_original_task1.dart';

void main() {
  test('bar chart matches exact values, month labels and explicit unit', () {
    final result = WritingLiteralReview.fromVisual(
      originalWritingTask1.originalChart!,
      'In January, 240 visits. In May, 390 visits. 1,390, 240.5 and 500.',
    );
    expect(result.values, ['240', '390']);
    expect(result.labels, ['Jan', 'May']);
    expect(result.units, ['visits']);
    expect(result.periods, isEmpty);
  });

  test('do not treat substrings, signed negatives or lower-case may as matches',
      () {
    final result = WritingLiteralReview.fromVisual(
      originalWritingTask1.originalChart!,
      'Maybe visitors may use janitorial services and earn x240, '
      '240th, +240, -240, −390, 1,390, 390.0, and 3900.',
    );
    expect(result.values, isEmpty);
    expect(result.labels, isEmpty);
    expect(result.units, isEmpty);
  });

  test('Unicode letters, marks, numbers and connector punctuation are boundaries',
      () {
    final result = WritingLiteralReview.fromVisual(
      originalWritingTask1.originalChart!,
      'đ240 390ộ 270_abc ٢210 320\u0301 \u{10400}360 '
      'đJan Febộ Mar_foo chữvisits visitsộ',
    );
    expect(result.values, isEmpty);
    expect(result.labels, isEmpty);
    expect(result.units, isEmpty);
  });

  test('table has independent literal values, years, percent and row labels', () {
    final result = WritingLiteralReview.fromVisual(
      originalWritingTask1Table.originalChart!,
      'Car was 50% in 2025. Bus used 25 percent. Walked past a carpool.',
    );
    expect(result.values, ['50', '25']);
    expect(result.periods, ['2025']);
    expect(result.units, ['%', 'percent']);
    expect(result.labels, ['Car', 'Bus']);
  });

  test('line graph does not infer associations or count axis maximum', () {
    final result = WritingLiteralReview.fromVisual(
      originalWritingTask1Line.originalChart!,
      'Digital recorded 52 thousand loans in 2020, not 60.',
    );
    // Even an incorrect association merely exposes literal overlap;
    // there is deliberately no correctness object or score.
    expect(result.values, ['52']);
    expect(result.periods, ['2020']);
    expect(result.units, ['thousand loans']);
    expect(result.labels, ['Digital']);
  });

  test('pie source labels and explicit units are separate', () {
    final result = WritingLiteralReview.fromVisual(
      originalWritingTask1Pie.originalChart!,
      'Staff had 35 per cent in 2025.',
    );
    expect(result.values, ['35']);
    expect(result.periods, ['2025']);
    expect(result.units, ['per cent']);
    expect(result.labels, ['Staff']);
  });

  test('map matches only periods and literal place names, not a score', () {
    final result = WritingLiteralReview.fromVisual(
      originalWritingTask1Map.originalChart!,
      'Café replaced the Lawn in 2025. Orchid is not Orchardist.',
    );
    expect(result.values, isEmpty);
    expect(result.units, isEmpty);
    expect(result.periods, ['2025']);
    expect(result.labels, ['Lawn', 'Café']);
  });

  test('process matches whole step terms without inventing values or stages', () {
    final result = WritingLiteralReview.fromVisual(
      originalWritingTask1Process.originalChart!,
      'Collection and Sorting precede sheet   forming. Six steps in 2025.',
    );
    expect(result.values, isEmpty);
    expect(result.periods, isEmpty);
    expect(result.units, isEmpty);
    expect(result.labels, ['Collection', 'Sorting', 'Sheet forming']);
  });

  test('mixed figure preserves exact numbers from both datasets', () {
    final result = WritingLiteralReview.fromVisual(
      originalWritingTask1Mixed.originalChart!,
      'There were 40 thousand visitors and £11 per visitor in 2024.',
    );
    expect(result.values, ['40', '11']);
    expect(result.periods, ['2024']);
    expect(result.units, ['thousand visitors', '£']);
  });

  test('all seven canonical visuals can review an unrelated or empty draft', () {
    for (final prompt in originalWritingTask1Prompts) {
      final result =
          WritingLiteralReview.fromVisual(prompt.originalChart!, '...');
      expect(result.values, isEmpty);
      expect(result.periods, isEmpty);
      expect(result.units, isEmpty);
      expect(result.labels, isEmpty);
    }
  });
}
