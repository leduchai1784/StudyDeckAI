import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/services/hybrid_review_ranker.dart';

void main() {
  final now = DateTime.utc(2026, 12, 29);
  HybridReviewInput action(String id, String skill, double? miss,
          {int daysOld = 0, int order = 0}) => HybridReviewInput(
      id: id, skill: skill, missRate: miss,
      timestamp: now.subtract(Duration(days: daysOld)), tieOrder: order);

  test('documented weighted evidence, omission and real task miss ratio', () {
    final prefs = HybridReviewPreferences(
        goal: 'Luyện thi IELTS', skills: {'reading', 'dictation'});
    final reading = action('cam-15-4', 'reading', 15 / 20, daysOld: 1);
    final dictation = action('dictation-fixture', 'dictation', 2 / 5);
    final cosine = 1 / math.sqrt(2);
    expect(HybridReviewRanker.score(reading, prefs),
        closeTo((.30 * cosine + .25 * (15 / 20) + .20) / .75, 1e-9));
    expect(HybridReviewRanker.choose([dictation, reading], prefs), reading.id);
    expect(HybridReviewRanker.choose([reading, dictation], prefs), reading.id);
    // Validated visible vocabulary route without exact attempt-bound source
    // metadata contributes only genuinely available preference evidence.
    final unknown = action('A1', 'cefr', null);
    expect(HybridReviewRanker.score(unknown, prefs), 0);
    expect(HybridReviewRanker.choose([reading], prefs), isNull);
    expect(HybridReviewRanker.choose([unknown, action('travel', 'ielts', null)],
        prefs), isNull);
  });

  test('unknown preferences or invalid/missing evidence cannot claim Hybrid', () {
    final grammar = action('grammar-route', 'grammar', .5);
    final reading = action('reading-route', 'reading', .5);
    expect(HybridReviewRanker.choose([grammar, reading],
        HybridReviewPreferences(skills: {})), isNull);
    final prefs = HybridReviewPreferences(skills: {'grammar', 'reading'});
    expect(HybridReviewRanker.choose([grammar, grammar], prefs), isNull);
    expect(HybridReviewRanker.choose([grammar,
        action('bad', 'reading', double.nan)], prefs), isNull);
    // Deterministic ties use existing recency and priority, then stable ID.
    expect(HybridReviewRanker.choose([reading, grammar], prefs), 'grammar-route');
    expect(HybridReviewRanker.choose([grammar,
        action('older', 'reading', .5, daysOld: 1)], prefs), 'grammar-route');
  });
}
