import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/skills/speaking/services/shadowing_self_review.dart';

void main() {
  test('no total until every explicit learner response; zero is possible', () {
    final review = ShadowingSelfReview('private-fixture-1');
    expect(review.score, isNull);
    expect(review.choice(0), isNull);
    review.select(0, false);
    expect(review.choice(0), isFalse);
    expect(review.score, isNull);
    review.select(1, false);
    review.select(2, false);
    expect(review.score, 0);
    review.select(0, true);
    expect(review.score, 1);
    expect(review.answered, 3);
    expect(() => review.select(3, false), throwsRangeError);
  });

  test('new recording review starts empty and never copies prior score', () {
    final old = ShadowingSelfReview('private-fixture-1');
    for (var i = 0; i < ShadowingSelfReview.criteria.length; i++) {
      old.select(i, true);
    }
    final replacement = ShadowingSelfReview('private-fixture-2');
    expect(old.score, 3);
    expect(replacement.score, isNull);
    expect(replacement.recordingPath, isNot(old.recordingPath));
  });
}
