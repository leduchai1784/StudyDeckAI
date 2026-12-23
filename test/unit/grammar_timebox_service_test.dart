import 'package:flutter_test/flutter_test.dart';
import 'package:studydeck_ai/services/grammar_timebox_service.dart';

Map<String, dynamic> question({String id = 'q1'}) => {
      'id': id,
      'questionText': 'Real exercise question',
      'options': ['one', 'two'],
    };
Map<String, dynamic> section({String id = 's1', List? questions}) => {
      'id': id,
      'title': 'Practice section',
      'questions': questions ?? [question()],
    };
Map<String, dynamic> lesson({String id = 'l1', List? sections}) => {
      'id': id,
      'title': 'Long Grammar lesson',
      'category': 'reference',
      'durationMinutes': 120,
      'subtopics': sections ?? [section()],
    };

void main() {
  test('published practice identifies a section, not a duration estimate', () {
    final targets = GrammarTimeboxTarget.candidates([lesson()]);
    expect(targets.single.lessonId, 'l1');
    expect(targets.single.subtopicId, 's1');
    expect(targets.single.title, 'Long Grammar lesson · Practice section');
  });

  test('theory only, preview, pending or malformed exercise are not offered', () {
    final bad = [
      lesson(sections: [section(questions: [])]),
      {...lesson(), 'catalog_preview': true},
      {...lesson(), 'review_status': 'pending'},
      {...lesson(), 'category': 'advanced'},
      lesson(sections: [
        {...section(), 'review_status': 'rejected'}
      ]),
      lesson(sections: [
        section(questions: [
          {...question(), 'options': ['one']}
        ])
      ]),
      lesson(sections: [
        section(questions: [
          {...question(), 'questionText': ''}
        ])
      ]),
      lesson(sections: [
        section(questions: [question(), question()])
      ]),
    ];
    for (final row in bad) {
      expect(GrammarTimeboxTarget.candidates([row]), isEmpty);
    }
  });

  test('ambiguous lesson or section identity is excluded', () {
    expect(GrammarTimeboxTarget.candidates([lesson(), lesson()]), isEmpty);
    expect(
        GrammarTimeboxTarget.candidates([
          lesson(sections: [section(), section()])
        ]),
        isEmpty);
    final valid = GrammarTimeboxTarget.candidates([
      lesson(sections: [section(questions: []), section(id: 's2')])
    ]);
    expect(valid.single.subtopicId, 's2');
  });
}
