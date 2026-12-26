import 'cloud_reading_models.dart';
import 'reading_cam15_three_pin.dart';

typedef ReadingExamOption = ({String value, String label});

class ReadingFullQuestion {
  const ReadingFullQuestion({
    required this.id,
    required this.number,
    required this.prompt,
    required this.instructions,
    required this.options,
    required this.choose,
    this.type = '',
  });

  // Read-only UI discriminant from the already validated catalog/server pair.
  final String type;
  final String id, prompt, instructions;
  final int number, choose;
  final List<ReadingExamOption> options;
}

class ReadingFullPart {
  const ReadingFullPart(this.number, this.title, this.body, this.questions);
  final int number;
  final String title, body;
  final List<ReadingFullQuestion> questions;
}

/// Combines answer-free server capability with the same public catalog rows.
/// Any missing passage, unsupported question or mismatch leaves the exam
/// available for viewing only. There is no local key or local grader.
class ReadingFullExam {
  const ReadingFullExam._(this.id, this.title, this.parts);
  final String id, title;
  final List<ReadingFullPart> parts;
  static const length = 40;

  Iterable<ReadingFullQuestion> get questions =>
      parts.expand((part) => part.questions);

  static ReadingFullExam parse(ReadingCatalogItem item,
      List<ReadingCatalogPassage> catalog, Map<String, dynamic> server) {
    const malformed = FormatException('Reading assessment unavailable');
    if (item.id == ReadingCam15ThreePin.testId) {
      ReadingCam15ThreePin.validateDto(server);
      ReadingCam15ThreePin.validateCatalog(item, catalog);
    }
    final publicParts = server['sections'];
    final serverQuestions = server['questions'];
    if (item.questionCount != length ||
        catalog.length != 3 ||
        server['resource_id'] != item.id ||
        server['kind'] != 'reading' ||
        publicParts is! List ||
        publicParts.length != 3 ||
        serverQuestions is! List ||
        serverQuestions.length != length) {
      throw malformed;
    }

    final byId = <String, Map>{};
    for (final row in serverQuestions) {
      if (row is! Map ||
          row['id'] is! String ||
          byId.containsKey(row['id'])) {
        throw malformed;
      }
      byId[row['id'] as String] = row;
    }

    var next = 1;
    final parts = <ReadingFullPart>[];
    for (var i = 0; i < catalog.length; i++) {
      final passage = catalog[i];
      final serverPart = publicParts[i];
      final body = plain(passage.html);
      if (passage.part != i + 1 ||
          serverPart is! Map ||
          serverPart['id'] != passage.id ||
          serverPart['title'] != passage.title ||
          serverPart['body'] != passage.html ||
          passage.title.trim().isEmpty ||
          body.isEmpty ||
          passage.questions.isEmpty) {
        throw malformed;
      }
      final questions = <ReadingFullQuestion>[];
      for (final row in passage.questions) {
        final id = '${item.id}_q$next';
        final verified = byId.remove(id);
        final type = row['question_type'];
        if (row['id'] != id ||
            row['question_number'] != next ||
            verified == null ||
            verified['number'] != next ||
            verified['type'] != type ||
            verified['prompt'] != row['question_text'] ||
            !const {
              'tfng', 'ynng', 'fill-blank', 'multiple-choice',
              'matching-info', 'matching-heading'
            }.contains(type)) {
          throw FormatException('Reading question mapping unavailable at $next');
        }
        final config = row['block_config'];
        final meta = config is Map ? config['studydeck_question'] : null;
        final displayType = meta is Map ? meta['displayType'] : null;
        // Imported IELTS multi-choice-2 uses paired rows. Until the backend
        // supports pair-level partial credit, never treat them as two replicas.
        if (displayType == 'multi-choice-2' || displayType == 'multiple-choice-2') {
          throw const FormatException('Paired Reading group unavailable');
        }
        final prompt = plain(row['question_text']);
        final more = plain(row['question_html']);
        final instructions = plain(row['group_html']);
        final numberedContext = RegExp(
                r'(^|[\n|])\s*' '$next' r'\s*[.):]\s*\S')
            .hasMatch(instructions);
        if (prompt.isEmpty && more.isEmpty && !numberedContext) {
          throw malformed;
        }
        final display = [
          if (prompt.isNotEmpty) prompt,
          if (more.isNotEmpty && more != prompt) more,
        ].join('\n');
        final (options, choose) = _questionOptions(type, verified['options'], next);
        questions.add(ReadingFullQuestion(
          id: id,
          number: next++,
          prompt: display,
          instructions: instructions,
          options: options,
          choose: choose,
          type: type as String,
        ));
      }
      parts.add(ReadingFullPart(
        passage.part,
        passage.title,
        body,
        List.unmodifiable(questions),
      ));
    }
    if (next != length + 1 || byId.isNotEmpty) throw malformed;
    return ReadingFullExam._(item.id,
        'Cambridge ${item.book} · Test ${item.number}', List.unmodifiable(parts));
  }

  static (List<ReadingExamOption>, int) _questionOptions(
      Object? type, Object? raw, int number) {
    try {
      return _options(type, raw);
    } on FormatException {
      throw FormatException('Reading response format unavailable at $number');
    }
  }

  static (List<ReadingExamOption>, int) _options(Object? type, Object? raw) {
    const invalid = FormatException('Unsupported Reading response format');
    if (raw == null) {
      if (type == 'fill-blank') return (const [], 1);
      final labels = switch (type) {
        'tfng' => const ['TRUE', 'FALSE', 'NOT GIVEN'],
        'ynng' => const ['YES', 'NO', 'NOT GIVEN'],
        _ => const <String>[],
      };
      if (labels.isEmpty) throw invalid;
      return ([for (final label in labels) (value: label, label: label)], 1);
    }

    final choices = raw is Map ? raw['items'] : raw;
    final choose = raw is Map ? raw['choose'] : 1;
    if (choices is! List ||
        choices.length < 2 ||
        choices.length > 26 ||
        choose is! int ||
        choose < 1 ||
        choose > choices.length ||
        (choose != 1 && type != 'multiple-choice')) {
      throw invalid;
    }
    final values = <String>{};
    final result = <ReadingExamOption>[];
    for (final row in choices) {
      final value = row is Map ? row['value'] : row;
      final label = row is Map ? row['label'] : row;
      if (value is! String ||
          value.isEmpty ||
          value != value.trim() ||
          value.length > 64 ||
          (choose > 1 && !RegExp(r'^[A-Z]$').hasMatch(value)) ||
          label is! String ||
          plain(label).isEmpty ||
          !values.add(value.toLowerCase())) {
        throw invalid;
      }
      result.add((value: value, label: plain(label)));
    }
    if (choose > 1) {
      final ordered = result.map((option) => option.value).toList();
      final canonical = [...ordered]..sort();
      if (ordered.join() != canonical.join()) throw invalid;
    }
    return (List.unmodifiable(result), choose);
  }

  static String plain(Object? raw) => (raw?.toString() ?? '')
      .replaceAll(
          RegExp(r'<(script|style)\b[^>]*>[\s\S]*?</\1>', caseSensitive: false),
          '')
      .replaceAll(
          RegExp(r'<br\s*/?>|</(?:p|div|h[1-6]|li|tr)>', caseSensitive: false),
          '\n')
      .replaceAll(RegExp(r'</t[dh]>', caseSensitive: false), ' | ')
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .trim();
}
