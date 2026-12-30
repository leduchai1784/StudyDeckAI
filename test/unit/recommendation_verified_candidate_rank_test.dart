// Rank-only controlled evaluation, not a sample of actual learner histories.
// Candidate IDs/cardinalities verified separately against production #678;
// this exercise does NOT reconstruct a source hash, fetch or reapprove data.
import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/services/hybrid_review_ranker.dart';

const _a1 = 'A1'; // Verified active 40-word CEFR combined deck.
const _education = 'VOCAB_TOPIC_EDUCATION'; // Verified active 20-word expanded topic.
final _old = DateTime.utc(2026, 12, 30, 4);
final _new = DateTime.utc(2026, 12, 30, 4, 5);

typedef _Case = ({
  String id,
  int ceCorrect,
  int ieCorrect,
  bool ceNewer,
  bool admitCE,
  bool admitIE,
  Set<String> skills,
  String? goal,
  String? expected,
});

// Fixed policy-conformance predictions before execution. Scores below are
// controlled test inputs (not real users, not new production attempts).
const _cases = <_Case>[
  (id: 'R01', ceCorrect: 3, ieCorrect: 18, ceNewer: false,
      admitCE: true, admitIE: true, skills: {'cefr', 'ielts'},
      goal: null, expected: _a1),
  (id: 'R02', ceCorrect: 2, ieCorrect: 10, ceNewer: false,
      admitCE: true, admitIE: true, skills: {'cefr', 'ielts'},
      goal: null, expected: _a1),
  (id: 'R03', ceCorrect: 3, ieCorrect: 8, ceNewer: false,
      admitCE: true, admitIE: true, skills: {'cefr', 'ielts'},
      goal: null, expected: _education),
  (id: 'R04', ceCorrect: 3, ieCorrect: 12, ceNewer: false,
      admitCE: true, admitIE: true, skills: {'cefr', 'ielts'},
      goal: null, expected: _education),
  (id: 'R05', ceCorrect: 3, ieCorrect: 12, ceNewer: true,
      admitCE: true, admitIE: true, skills: {'cefr', 'ielts'},
      goal: null, expected: _a1),
  (id: 'R06', ceCorrect: 3, ieCorrect: 18, ceNewer: false,
      admitCE: true, admitIE: true, skills: <String>{},
      goal: 'luyện thi ielts', expected: _education),
  (id: 'R07', ceCorrect: 3, ieCorrect: 2, ceNewer: false,
      admitCE: true, admitIE: true, skills: <String>{},
      goal: 'xây nền tảng', expected: _a1),
  (id: 'R08', ceCorrect: 4, ieCorrect: 18, ceNewer: false,
      admitCE: false, admitIE: true, skills: {'cefr', 'ielts'},
      goal: null, expected: null),
  (id: 'R09', ceCorrect: 3, ieCorrect: 20, ceNewer: false,
      admitCE: true, admitIE: false, skills: {'cefr', 'ielts'},
      goal: null, expected: null),
  (id: 'R10', ceCorrect: 3, ieCorrect: 2, ceNewer: false,
      admitCE: true, admitIE: false, skills: {'cefr'},
      goal: null, expected: null),
  (id: 'R11', ceCorrect: 1, ieCorrect: 18, ceNewer: false,
      admitCE: false, admitIE: true, skills: {'ielts'},
      goal: null, expected: null),
  (id: 'R12', ceCorrect: 1, ieCorrect: 18, ceNewer: false,
      admitCE: true, admitIE: true, skills: <String>{},
      goal: 'cơ hội nghề nghiệp & thăng tiến', expected: null),
];

void main() {
  for (final profile in _cases) {
    test('Known-source rank-only controlled ${profile.id}', () {
      // Admission is deliberate fixture input, not computed from these
      // controlled scores; #695 separately exercises the actual resolver.
      final actions = [
        if (profile.admitCE)
          HybridReviewInput(
            id: _a1, skill: 'cefr',
            timestamp: profile.ceNewer ? _new : _old,
            tieOrder: 0, missRate: (5 - profile.ceCorrect) / 5,
          ),
        if (profile.admitIE)
          HybridReviewInput(
            id: _education, skill: 'ielts',
            timestamp: profile.ceNewer ? _old : _new,
            tieOrder: 1, missRate: (20 - profile.ieCorrect) / 20,
          ),
      ];
      final chosen = HybridReviewRanker.choose(actions, HybridReviewPreferences(
          goal: profile.goal, skills: profile.skills));
      // ignore: avoid_print
      print('KNOWN_SOURCE_RANK ${profile.id} expected=${profile.expected} actual=$chosen');
      expect(chosen, profile.expected);
    });
  }
}
