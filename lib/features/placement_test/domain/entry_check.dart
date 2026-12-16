/// A short local self-check. Scores describe these questions only, never a level.
enum EntryCheckSection { vocabulary, grammar, reading, listening }

enum EntryCheckStatus { invited, inProgress, deferred, completed }

class EntryCheckChoice {
  final String id;
  final String label;
  const EntryCheckChoice({required this.id, required this.label});
}

class EntryCheckQuestion {
  final String id;
  final EntryCheckSection section;
  final String prompt;
  final List<EntryCheckChoice> choices;
  final String correctChoiceId;
  final String topic;
  final String? readingText;
  final String? audioAsset;
  const EntryCheckQuestion({
    required this.id,
    required this.section,
    required this.prompt,
    required this.choices,
    required this.correctChoiceId,
    required this.topic,
    this.readingText,
    this.audioAsset,
  });
}

class EntryCheckSectionScore {
  final int correct;
  final int total;
  const EntryCheckSectionScore({required this.correct, required this.total});
}

class EntryCheckScore {
  final int correct;
  final int total;
  final Map<EntryCheckSection, EntryCheckSectionScore> sections;
  final Set<String> missedTopics;
  EntryCheckScore(
      {required this.correct,
      required this.total,
      required Map<EntryCheckSection, EntryCheckSectionScore> sections,
      required Set<String> missedTopics})
      : sections = Map.unmodifiable(sections),
        missedTopics = Set.unmodifiable(missedTopics);
}

class EntryCheckForm {
  final String id;
  final List<EntryCheckQuestion> questions;
  EntryCheckForm(
      {required this.id, required List<EntryCheckQuestion> questions})
      : questions = List.unmodifiable(questions);

  void validateAnswers(Map<String, String> answers) {
    for (final entry in answers.entries) {
      final matches = questions.where((q) => q.id == entry.key);
      if (matches.length != 1 ||
          !matches.single.choices.any((c) => c.id == entry.value)) {
        throw const FormatException('Invalid entry-check answer');
      }
    }
  }

  EntryCheckScore score(Map<String, String> answers) {
    validateAnswers(answers);
    if (answers.length != questions.length) {
      throw StateError('Every question must be answered before scoring');
    }
    var correct = 0;
    final sections = <EntryCheckSection, EntryCheckSectionScore>{};
    final missed = <String>{};
    for (final q in questions) {
      final hit = answers[q.id] == q.correctChoiceId;
      if (hit) {
        correct++;
      } else {
        missed.add(q.topic);
      }
      final previous = sections[q.section];
      sections[q.section] = EntryCheckSectionScore(
        correct: (previous?.correct ?? 0) + (hit ? 1 : 0),
        total: (previous?.total ?? 0) + 1,
      );
    }
    return EntryCheckScore(
        correct: correct,
        total: questions.length,
        sections: sections,
        missedTopics: missed);
  }
}

class EntryCheckState {
  final String? formId;
  final EntryCheckStatus status;
  final int currentIndex;
  final Map<String, String> answers;
  EntryCheckState(
      {this.formId,
      required this.status,
      this.currentIndex = 0,
      Map<String, String> answers = const {}})
      : answers = Map.unmodifiable(answers);

  EntryCheckForm? get form =>
      formId == null ? null : EntryCheckForms.byId(formId!);
  EntryCheckScore? get score =>
      status == EntryCheckStatus.completed ? form?.score(answers) : null;
  bool get isComplete => status == EntryCheckStatus.completed;

  Map<String, Object?> toJson() => {
        'schemaVersion': 1,
        'formId': formId,
        'status': status.name,
        'currentIndex': currentIndex,
        'answers': answers
      };

  factory EntryCheckState.fromJson(Map<String, dynamic> json) {
    try {
      if (json['schemaVersion'] != 1 ||
          json['currentIndex'] is! int ||
          json['answers'] is! Map ||
          (json['formId'] != null && json['formId'] is! String)) {
        throw const FormatException();
      }
      final state = EntryCheckState(
          formId: json['formId'] as String?,
          status: EntryCheckStatus.values.byName(json['status'] as String),
          currentIndex: json['currentIndex'] as int,
          answers: Map<String, String>.from(json['answers'] as Map));
      final form = state.form;
      if (form == null) {
        if (state.formId != null ||
            state.answers.isNotEmpty ||
            state.currentIndex != 0 ||
            (state.status != EntryCheckStatus.invited &&
                state.status != EntryCheckStatus.deferred)) {
          throw const FormatException();
        }
      } else {
        if (state.status == EntryCheckStatus.invited ||
            state.currentIndex < 0 ||
            state.currentIndex >= form.questions.length) {
          throw const FormatException();
        }
        form.validateAnswers(state.answers);
        if (state.isComplete) form.score(state.answers);
      }
      return state;
    } catch (_) {
      throw const FormatException('Invalid entry-check state');
    }
  }
}

// Versioned form content is declared below; persisted drafts always pin its ID.
abstract final class EntryCheckForms {
  static final ten = EntryCheckForm(
      id: 'entry_check_10_v1', questions: _questions.take(10).toList());
  static final twelve =
      EntryCheckForm(id: 'entry_check_12_v1', questions: _questions);
  static const _questions = <EntryCheckQuestion>[
    EntryCheckQuestion(
      id: 'q1',
      section: EntryCheckSection.vocabulary,
      prompt: "It’s raining. Take an ___.",
      choices: [
        EntryCheckChoice(id: 'a', label: "umbrella"),
        EntryCheckChoice(id: 'b', label: "notebook"),
        EntryCheckChoice(id: 'c', label: "oven"),
        EntryCheckChoice(id: 'd', label: "ticket")
      ],
      correctChoiceId: 'a',
      topic: 'everyday_objects',
    ),
    EntryCheckQuestion(
      id: 'q2',
      section: EntryCheckSection.vocabulary,
      prompt:
          "Could I ___ your pen for a minute? I’ll give it back after class.",
      choices: [
        EntryCheckChoice(id: 'a', label: "lend"),
        EntryCheckChoice(id: 'b', label: "keep"),
        EntryCheckChoice(id: 'c', label: "borrow"),
        EntryCheckChoice(id: 'd', label: "sell")
      ],
      correctChoiceId: 'c',
      topic: 'borrow_lend',
    ),
    EntryCheckQuestion(
      id: 'q3',
      section: EntryCheckSection.vocabulary,
      prompt: "The train was ___. It left 30 minutes later than planned.",
      choices: [
        EntryCheckChoice(id: 'a', label: "empty"),
        EntryCheckChoice(id: 'b', label: "delayed"),
        EntryCheckChoice(id: 'c', label: "direct"),
        EntryCheckChoice(id: 'd', label: "cancelled")
      ],
      correctChoiceId: 'b',
      topic: 'travel_delay',
    ),
    EntryCheckQuestion(
      id: 'q4',
      section: EntryCheckSection.vocabulary,
      prompt: "We need to cut down on plastic. What does “cut down on” mean?",
      choices: [
        EntryCheckChoice(id: 'a', label: "buy more"),
        EntryCheckChoice(id: 'b', label: "throw away"),
        EntryCheckChoice(id: 'c', label: "replace completely"),
        EntryCheckChoice(id: 'd', label: "use less")
      ],
      correctChoiceId: 'd',
      topic: 'phrasal_verbs',
    ),
    EntryCheckQuestion(
      id: 'q5',
      section: EntryCheckSection.grammar,
      prompt: "My sister ___ a student.",
      choices: [
        EntryCheckChoice(id: 'a', label: "are"),
        EntryCheckChoice(id: 'b', label: "is"),
        EntryCheckChoice(id: 'c', label: "am"),
        EntryCheckChoice(id: 'd', label: "be")
      ],
      correctChoiceId: 'b',
      topic: 'to_be',
    ),
    EntryCheckQuestion(
      id: 'q6',
      section: EntryCheckSection.grammar,
      prompt: "We ___ the museum last Saturday.",
      choices: [
        EntryCheckChoice(id: 'a', label: "visit"),
        EntryCheckChoice(id: 'b', label: "are visiting"),
        EntryCheckChoice(id: 'c', label: "visited"),
        EntryCheckChoice(id: 'd', label: "have visited")
      ],
      correctChoiceId: 'c',
      topic: 'past_simple',
    ),
    EntryCheckQuestion(
      id: 'q7',
      section: EntryCheckSection.grammar,
      prompt: "There isn’t ___ milk left.",
      choices: [
        EntryCheckChoice(id: 'a', label: "any"),
        EntryCheckChoice(id: 'b', label: "many"),
        EntryCheckChoice(id: 'c', label: "a few"),
        EntryCheckChoice(id: 'd', label: "several")
      ],
      correctChoiceId: 'a',
      topic: 'quantifiers',
    ),
    EntryCheckQuestion(
      id: 'q8',
      section: EntryCheckSection.grammar,
      prompt: "If I had more free time, I ___ a cooking class.",
      choices: [
        EntryCheckChoice(id: 'a', label: "will take"),
        EntryCheckChoice(id: 'b', label: "had taken"),
        EntryCheckChoice(id: 'c', label: "am taking"),
        EntryCheckChoice(id: 'd', label: "would take")
      ],
      correctChoiceId: 'd',
      topic: 'second_conditional',
    ),
    EntryCheckQuestion(
      id: 'q9',
      section: EntryCheckSection.reading,
      prompt: "What time will the library close this Friday?",
      choices: [
        EntryCheckChoice(id: 'a', label: "1 p.m."),
        EntryCheckChoice(id: 'b', label: "3 p.m."),
        EntryCheckChoice(id: 'c', label: "4 p.m."),
        EntryCheckChoice(id: 'd', label: "5 p.m.")
      ],
      correctChoiceId: 'b',
      topic: 'notice_details',
      readingText:
          "The library will close at 3 p.m. this Friday for staff training. You can still return books after closing by using the box outside the main entrance.",
    ),
    EntryCheckQuestion(
      id: 'q10',
      section: EntryCheckSection.reading,
      prompt: "How can you return a book at 4 p.m. that day?",
      choices: [
        EntryCheckChoice(id: 'a', label: "Give it to a member of staff."),
        EntryCheckChoice(id: 'b', label: "Leave it on the front desk."),
        EntryCheckChoice(id: 'c', label: "Put it in the box outside."),
        EntryCheckChoice(id: 'd', label: "You have to wait until Saturday.")
      ],
      correctChoiceId: 'c',
      topic: 'notice_details',
      readingText:
          "The library will close at 3 p.m. this Friday for staff training. You can still return books after closing by using the box outside the main entrance.",
    ),
    EntryCheckQuestion(
      id: 'q11',
      section: EntryCheckSection.listening,
      prompt: "When will Mai and Ben meet?",
      choices: [
        EntryCheckChoice(id: 'a', label: "Friday morning"),
        EntryCheckChoice(id: 'b', label: "Friday afternoon"),
        EntryCheckChoice(id: 'c', label: "Saturday afternoon"),
        EntryCheckChoice(id: 'd', label: "Saturday morning")
      ],
      correctChoiceId: 'd',
      topic: 'meeting_details',
      audioAsset: 'audio/entry_check_v1.mp3',
    ),
    EntryCheckQuestion(
      id: 'q12',
      section: EntryCheckSection.listening,
      prompt: "Where will they meet?",
      choices: [
        EntryCheckChoice(id: 'a', label: "At the café next to the station"),
        EntryCheckChoice(id: 'b', label: "Inside the station"),
        EntryCheckChoice(id: 'c', label: "At the café inside the library"),
        EntryCheckChoice(id: 'd', label: "Outside the library")
      ],
      correctChoiceId: 'a',
      topic: 'meeting_details',
      audioAsset: 'audio/entry_check_v1.mp3',
    ),
  ];

  static EntryCheckForm? byId(String id) {
    if (id == ten.id) return ten;
    if (id == twelve.id) return twelve;
    return null;
  }
}
