/// Strict answer-free projection for the single reviewed Listening release.
/// A legacy catalogue row is never promoted to a scoreable exam.
class ListeningFullExam {
  const ListeningFullExam._(this.id, this.sections);
  static const candidate = 'cam17_test1';
  static const length = 40;
  final String id;
  final List<ListeningFullSection> sections;

  Iterable<ListeningFullQuestion> get questions =>
      sections.expand((section) => section.questions);

  static Map<String, dynamic> object(Object? value, Set<String> fields) {
    if (value is! Map || value.length != fields.length ||
        !fields.every(value.containsKey)) {
      throw const FormatException('Unexpected Listening payload');
    }
    return Map<String, dynamic>.from(value);
  }

  static String string(Object? value, {int max = 50000, bool empty = false}) {
    if (value is! String || value.length > max ||
        (!empty && value.trim().isEmpty)) {
      throw const FormatException('Unexpected Listening text');
    }
    return value;
  }

  factory ListeningFullExam.fromPayload(Object? payload) {
    final row = object(payload, {'resource_id','kind','sections','questions'});
    if (row['resource_id'] != candidate || row['kind'] != 'listening' ||
        row['sections'] is! List || row['questions'] is! List) {
      throw const FormatException('Unavailable Listening release');
    }
    final sourceSections = row['sections'] as List;
    final sourceQuestions = row['questions'] as List;
    if (sourceSections.length != 4 || sourceQuestions.length != length) {
      throw const FormatException('Incomplete Listening exam');
    }
    final sections = <ListeningFullSection>[];
    final sectionIds = <String>{};
    final questionIds = <String>{};
    for (var i = 0; i < 4; i++) {
      final section = object(sourceSections[i],
          {'id','part','title','instruction','audio_url'});
      final id = string(section['id'], max: 200);
      if (section['part'] != i + 1 || !sectionIds.add(id)) {
        throw const FormatException('Invalid Listening section');
      }
      final url = Uri.tryParse(string(section['audio_url'], max: 2000));
      if (url == null || url.scheme != 'https' || url.host.isEmpty ||
          url.userInfo.isNotEmpty || url.hasFragment) {
        throw const FormatException('Missing original audio');
      }
      final questions = <ListeningFullQuestion>[];
      for (var j = 0; j < 10; j++) {
        final number = i * 10 + j + 1;
        final q = object(sourceQuestions[number - 1],
            {'id','section_id','number','type','prompt','options'});
        final questionId = string(q['id'], max: 200);
        if (q['number'] != number || q['section_id'] != id ||
            !questionIds.add(questionId)) {
          throw const FormatException('Invalid Listening question order');
        }
        final options = <ListeningFullOption>[];
        if (q['type'] == 'choice' && q['options'] is List) {
          final entries = q['options'] as List;
          final values = <String>{};
          if (entries.length < 2 || entries.length > 26) {
            throw const FormatException('Invalid option count');
          }
          for (final entry in entries) {
            final opt = object(entry, {'value','label'});
            final value = string(opt['value'], max: 1);
            if (!RegExp(r'^[A-Z]$').hasMatch(value) || !values.add(value)) {
              throw const FormatException('Invalid option identity');
            }
            options.add(ListeningFullOption(
                value, string(opt['label'], max: 512)));
          }
        } else if (q['type'] != 'text' || q['options'] != null) {
          throw const FormatException('Unsupported Listening question');
        }
        questions.add(ListeningFullQuestion(questionId, number,
            string(q['prompt']), List.unmodifiable(options)));
      }
      sections.add(ListeningFullSection(id, i + 1, string(section['title']),
          string(section['instruction'], empty: true), url.toString(),
          List.unmodifiable(questions)));
    }
    return ListeningFullExam._(candidate, List.unmodifiable(sections));
  }
}

class ListeningFullSection {
  const ListeningFullSection(this.id, this.number, this.title,
      this.instruction, this.audioUrl, this.questions);
  final String id, title, instruction, audioUrl;
  final int number;
  final List<ListeningFullQuestion> questions;
}

class ListeningFullQuestion {
  const ListeningFullQuestion(this.id, this.number, this.prompt, this.options);
  final String id, prompt;
  final int number;
  final List<ListeningFullOption> options;
}

class ListeningFullOption {
  const ListeningFullOption(this.value, this.label);
  final String value, label;
}

class ListeningFullReviewRow {
  const ListeningFullReviewRow(this.answer, this.explanation, this.correct);
  final String answer, explanation;
  final bool correct;
}

class ListeningFullReview {
  const ListeningFullReview._(this.questions, this.transcripts);
  final Map<String, ListeningFullReviewRow> questions;
  final Map<String, String> transcripts;

  /// Only a validated server response can provide per-question correctness.
  /// The client does not derive or replace the submitted total.
  factory ListeningFullReview.fromPayload(Object? raw,
      ListeningFullExam exam, String attempt, Map<String, String> answers,
      int score) {
    final payload = ListeningFullExam.object(raw,
        {'attempt_id','submitted_answers','questions','transcripts'});
    final submitted = payload['submitted_answers'];
    final rows = payload['questions'];
    final passages = payload['transcripts'];
    if (payload['attempt_id'] != attempt || submitted is! Map ||
        submitted.length != answers.length ||
        answers.entries.any((entry) => submitted[entry.key] != entry.value) ||
        rows is! Map || rows.length != ListeningFullExam.length ||
        passages is! Map || passages.length != 4) {
      throw const FormatException('Listening review mismatch');
    }
    final verified = <String, ListeningFullReviewRow>{};
    final transcript = <String, String>{};
    for (final section in exam.sections) {
      transcript[section.id] = ListeningFullExam.string(passages[section.id]);
      for (final question in section.questions) {
        final row = ListeningFullExam.object(rows[question.id],
            {'answer','explanation','correct'});
        final answer = ListeningFullExam.string(row['answer'], max: 120);
        if (row['correct'] is! bool ||
            (row['correct'] == true && !answers.containsKey(question.id))) {
          throw const FormatException('Listening review mismatch');
        }
        verified[question.id] = ListeningFullReviewRow(answer,
            ListeningFullExam.string(row['explanation'], empty: true),
            row['correct'] as bool);
      }
    }
    if (score < 0 || score > answers.length ||
        verified.values.where((row) => row.correct).length != score) {
      throw const FormatException('Listening review total mismatch');
    }
    return ListeningFullReview._(
        Map.unmodifiable(verified), Map.unmodifiable(transcript));
  }
}
