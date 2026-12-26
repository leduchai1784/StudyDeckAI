import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/flashcard/models/cefr_round_evidence.dart';
import 'package:studydeck_ai/features/flashcard/widgets/flashcard_mode_bottom_bar.dart';

void main() {
  test('round evidence uses latest committed response per distinct current word',
      () {
    final evidence = CefrRoundEvidence();
    expect(evidence.summarize([1, 2]), isEmpty);
    evidence.record(1, FlashcardStudyMode.flipCard, true);
    evidence.record(1, FlashcardStudyMode.flipCard, true);
    evidence.record(1, FlashcardStudyMode.flipCard, false);
    final recall = evidence.summarize([1, 2]).single;
    expect(recall.mode, FlashcardStudyMode.flipCard);
    expect(recall.answered, 1);
    expect(recall.passed, 0);

    evidence.record(1, FlashcardStudyMode.typing, true);
    evidence.record(2, FlashcardStudyMode.listening, false);
    evidence.record(3, FlashcardStudyMode.flipCard, true);
    final groups = evidence.summarize([1, 2]);
    expect(groups.map((group) => group.mode),
        [FlashcardStudyMode.typing, FlashcardStudyMode.listening]);
    expect(groups.map((group) => group.answered), [1, 1]);
    expect(groups.map((group) => group.passed), [1, 0]);
    evidence.clear();
    expect(evidence.summarize([1, 2, 3]), isEmpty);
  });
}
