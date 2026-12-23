import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/models/user_deck_progress.dart';
import 'package:studydeck_ai/services/skill_evidence_service.dart';

Map<String, dynamic> row(String id, int correct, int total,
        {String owner = 'A', String origin = 'server_exact_v1',
        String date = '2026-12-23T10:00:00Z'}) =>
    {
      'id': id,
      'user_id': owner,
      'score_origin': origin,
      'completed_at': date,
      'score': correct,
      'total_questions': total,
    };

PracticeEvidence parse(List<Map<String, dynamic>> rows) =>
    SkillEvidenceService.parseRows(rows, 'A', 'score', 'total_questions');

QuizSession quiz(String id, int correct, {String deck = 'A1'}) => QuizSession(
    id: id, deckId: deck, totalQuestions: 10, correctAnswers: correct,
    score: correct * 10.0, completedAt: DateTime.utc(2026, 12, 23));

void main() {
  test('actual zero score is distinct from no scored results', () {
    expect(parse([]).correct, isNull);
    final zero = parse([row('zero', 0, 6)]);
    expect(zero.correct, 0);
    expect(zero.total, 6);
    expect(zero.count, 1);
  });

  test('only exact owner server scores; latest result, not averaged band', () {
    final result = parse([
      row('older', 40, 40, date: '2026-12-20T10:00:00Z'),
      row('new', 4, 6),
      row('foreign', 10, 10, owner: 'B'),
      row('legacy', 40, 40, origin: 'legacy_client_unverified'),
    ]);
    expect(result.correct, 4);
    expect(result.total, 6);
    expect(result.count, 2);
  });

  test('malformed and duplicate server records fail closed', () {
    expect(parse([row('bad', 7, 6)]).unavailable, isTrue);
    expect(parse([row('duplicate', 1, 2), row('duplicate', 2, 2)])
        .unavailable, isTrue);
    expect(parse([row('date', 0, 2, date: 'not-a-date')])
        .unavailable, isTrue);
    expect(parse([row('foreign', 0, 2, owner: 'B')]).correct, isNull);
  });

  test('vocabulary retained practice has unique attempt counts, not mastery', () {
    final attempt = quiz('id', 0);
    final result = PracticeEvidence.vocabulary(
        [attempt, attempt, quiz('id', 8, deck: 'B1')], unavailable: false);
    expect(result.correct, 0);
    expect(result.total, 10);
    expect(result.count, 2);
    expect(PracticeEvidence.vocabulary([attempt, quiz('id', 2)],
        unavailable: false).unavailable, isTrue);
    expect(PracticeEvidence.vocabulary([], unavailable: false).correct, isNull);
    expect(PracticeEvidence.vocabulary([], unavailable: true).unavailable, isTrue);
  });
}
