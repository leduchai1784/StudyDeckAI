import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/features/placement_test/domain/entry_check.dart';

void main() {
  for (final form in [EntryCheckForms.ten, EntryCheckForms.twelve]) {
    test('${form.id}: stable IDs and exact full scoring', () {
      expect(EntryCheckForms.byId(form.id), same(form));
      expect(form.questions.map((q) => q.id).toSet().length,
          form.questions.length);
      for (final q in form.questions) {
        expect(q.choices.map((c) => c.id), ['a', 'b', 'c', 'd']);
      }
      final answers = {for (final q in form.questions) q.id: q.correctChoiceId};
      final score = form.score(answers);
      expect(score.correct, form.questions.length);
      expect(score.total, form.questions.length);
      expect(score.missedTopics, isEmpty);
      expect(score.sections[EntryCheckSection.vocabulary]!.total, 4);
      expect(score.sections[EntryCheckSection.grammar]!.total, 4);
      expect(score.sections[EntryCheckSection.reading]!.total, 2);
      expect(score.sections[EntryCheckSection.listening]?.total,
          form == EntryCheckForms.twelve ? 2 : null);
      answers['q6'] = 'a';
      final missed = form.score(answers);
      expect(missed.correct, form.questions.length - 1);
      expect(missed.missedTopics, {'past_simple'});
      expect(missed.sections[EntryCheckSection.grammar]!.correct, 3);
    });
    test('${form.id}: incomplete/unknown question/invalid choice rejected', () {
      expect(() => form.score({}), throwsStateError);
      expect(() => form.score({'q1': 'unknown'}), throwsFormatException);
      expect(() => form.score({'q999': 'a'}), throwsFormatException);
    });
  }
  test('owner sample text and answer key retained exactly', () {
    final questions = EntryCheckForms.twelve.questions;
    expect(questions.map((q) => q.correctChoiceId),
        ['a', 'c', 'b', 'd', 'b', 'c', 'a', 'd', 'b', 'c', 'd', 'a']);
    expect(questions[0].prompt, 'It’s raining. Take an ___.');
    expect(questions[5].prompt, 'We ___ the museum last Saturday.');
    expect(questions[5].topic, 'past_simple');
    expect(questions[8].readingText, contains('close at 3 p.m. this Friday'));
    expect(questions[9].readingText, questions[8].readingText);
    expect(questions[10].audioAsset, 'audio/entry_check_v1.mp3');
    expect(questions[11].audioAsset, questions[10].audioAsset);
    expect(EntryCheckForms.ten.questions.map((q) => q.id),
        questions.take(10).map((q) => q.id));
    expect(EntryCheckForms.byId('unknown'), isNull);
  });
  test('state snapshots fail closed and deferred has no score', () {
    final state = EntryCheckState(
        formId: EntryCheckForms.ten.id,
        status: EntryCheckStatus.deferred,
        answers: {'q1': 'a'});
    expect(state.score, isNull);
    expect(EntryCheckState.fromJson(state.toJson()).answers, {'q1': 'a'});
    for (final patch in <Map<String, dynamic>>[
      {'schemaVersion': 99},
      {'formId': 'unknown'},
      {'currentIndex': -1},
      {'currentIndex': 10},
      {'status': 'unknown'},
      {'status': 'completed'},
      {
        'answers': {'q1': 1}
      },
      {
        'answers': {'q11': 'a'}
      },
      {
        'answers': {'q1': 'x'}
      },
      {'formId': null},
      {'status': 'invited'},
    ]) {
      expect(() => EntryCheckState.fromJson({...state.toJson(), ...patch}),
          throwsFormatException,
          reason: patch.toString());
    }
    expect(() => state.answers['q2'] = 'a', throwsUnsupportedError);
  });
}
