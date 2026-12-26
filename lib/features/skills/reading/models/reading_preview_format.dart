import 'cloud_reading_models.dart';
import 'reading_full_exam.dart';

typedef ReadingPreviewOption = ({String value, String label});
typedef ReadingPreviewBlank = ({String before, String after});

/// Public, answer-free controls for a preview. Unsupported/missing source
/// structure remains view-only; no keys or default editor options are read.
class ReadingPreviewFormat {
  const ReadingPreviewFormat({
    this.options = const [],
    this.acceptsText = false,
    this.inlineBlank,
    this.optionSource,
    this.promptWithoutOptions,
  });

  final List<ReadingPreviewOption> options;
  final bool acceptsText;
  final ReadingPreviewBlank? inlineBlank;
  // If the public question_html consists exactly of the rendered choices,
  // omit the duplicate text. Otherwise leave every public source line intact.
  final String? optionSource;
  final String? promptWithoutOptions;

  bool get interactive => acceptsText || options.isNotEmpty;

  static String plain(Object? raw) => ReadingFullExam.plain(raw);

  static String groupInstructions(ReadingCatalogPassage passage, int index) {
    final rows = passage.questions;
    final question = rows[index];
    final group = question['group_id'];
    var start = index;
    while (start > 0 &&
        group is String &&
        group.trim().isNotEmpty &&
        plain(rows[start]['group_html']).isEmpty &&
        rows[start - 1]['group_id'] == group &&
        rows[start - 1]['question_type'] == question['question_type']) {
      start--;
    }
    return plain(rows[start]['group_html']);
  }

  static ReadingPreviewFormat resolve(
      ReadingCatalogPassage passage, int index) {
    final row = passage.questions[index];
    final type = row['question_type'];
    final prompt = plain(row['question_text']);
    final more = plain(row['question_html']);
    final group = groupInstructions(passage, index);
    final config = row['block_config'];
    final metadata = config is Map ? config['studydeck_question'] : null;
    final display = metadata is Map ? metadata['displayType'] : null;
    if (display == 'multi-choice-2' || display == 'multiple-choice-2') {
      // The paired imported rows may represent a shared selection. Do not
      // invent separate single-answer controls for that group.
      return const ReadingPreviewFormat();
    }
    final expected = switch (type) {
      'tfng' => 'TRUE|FALSE|NOT GIVEN',
      'ynng' => 'YES|NO|NOT GIVEN',
      _ => '',
    };
    if (expected.isNotEmpty && prompt.isNotEmpty) {
      final labels = RegExp(
              r'^(TRUE|FALSE|YES|NO|NOT GIVEN)(?=\s|$)',
              multiLine: true)
          .allMatches(group)
          .map((m) => m[1]!)
          .toList();
      if (labels.join('|') == expected) {
        return ReadingPreviewFormat(options: [
          for (final label in labels) (value: label, label: label),
        ]);
      }
    }
    if (type == 'multiple-choice' &&
        (display == null || display == '' || display == 'multiple-choice') &&
        prompt.isNotEmpty) {
      for (final source in [prompt, more]) {
        final options = _letterOptions(source);
        if (options.map((o) => o.value).join() == 'ABCD' &&
            options.every((option) => option.label.isNotEmpty)) {
          final trimmedPrompt = source == prompt
              ? prompt.replaceAll(RegExp(r'^[A-Z][.)][ \t]+[^\n]+',
                    multiLine: true), '').trim()
              : null;
          if (trimmedPrompt != null && trimmedPrompt.isEmpty) continue;
          return ReadingPreviewFormat(
            options: options,
            promptWithoutOptions: trimmedPrompt,
            optionSource: source == more &&
                    _isOnlyOptions(more, options)
                ? more
                : null,
          );
        }
      }
    }
    if (type == 'matching-heading' && prompt.isNotEmpty &&
        RegExp(r'(list of headings|choose the correct heading)',
                caseSensitive: false)
            .hasMatch(group)) {
      final options = _romanOptions(group);
      if (options.isNotEmpty) return ReadingPreviewFormat(options: options);
    }
    if (type == 'matching-info' && prompt.isNotEmpty) {
      // Only a printed, contiguous letter list, never editor featureOptions
      // or an inferred range from general exam conventions.
      final options = _letterOptions(group);
      if (options.length >= 2 &&
          options.every((option) => option.label.isNotEmpty) &&
          options.indexed.every((o) =>
              o.$2.value == String.fromCharCode(65 + o.$1))) {
        return ReadingPreviewFormat(options: options);
      }
    }
    if (type == 'fill-blank') {
      // A source word bank / letter response is not free-text completion.
      if (RegExp(
              r'(correct letter|choose[^\n]*(?:list|box)|word bank)',
              caseSensitive: false)
          .hasMatch(group)) {
        return const ReadingPreviewFormat();
      }
      final number = row['question_number'];
      final numbered = number is int &&
          RegExp(r'(^|[\n|])\s*' '$number' r'\s*[.):]\s*\S')
              .hasMatch(group);
      if (prompt.isEmpty && more.isEmpty && !numbered) {
        return const ReadingPreviewFormat();
      }
      final displayPrompt = prompt.isNotEmpty ? prompt : more;
      final blanks = RegExp(r'_{2,}').allMatches(displayPrompt).toList();
      final blank = blanks.length == 1 ? blanks.single : null;
      return ReadingPreviewFormat(
        acceptsText: true,
        inlineBlank: blank == null
            ? null
            : (before: displayPrompt.substring(0, blank.start),
               after: displayPrompt.substring(blank.end)),
      );
    }
    return const ReadingPreviewFormat();
  }

  static List<ReadingPreviewOption> _letterOptions(String raw) => [
        for (final match in RegExp(
                r'^([A-Z])[.)][ \t]+([^\n]+)', multiLine: true)
            .allMatches(raw))
          (value: match[1]!, label: match[2]!.trim()),
      ];

  static List<ReadingPreviewOption> _romanOptions(String raw) {
    const sequence = [
      'i', 'ii', 'iii', 'iv', 'v', 'vi', 'vii', 'viii', 'ix', 'x',
      'xi', 'xii', 'xiii', 'xiv', 'xv', 'xvi', 'xvii', 'xviii',
    ];
    final options = [
      for (final match in RegExp(
              r'^([ivx]+)[.)]?[ \t]+([^\n]+)', multiLine: true)
          .allMatches(raw))
        (value: match[1]!, label: match[2]!.trim()),
    ];
    if (options.length < 2 ||
        options.length > sequence.length ||
        options.any((option) => option.label.isEmpty) ||
        options.indexed.any((o) => o.$2.value != sequence[o.$1])) {
      return const [];
    }
    return options;
  }

  static bool _isOnlyOptions(
      String raw, List<ReadingPreviewOption> options) =>
      raw.split('\n').where((line) => line.trim().isNotEmpty).length ==
          options.length;
}

typedef ReadingPreviewTableRow = ({int number, String label});

/// Preserve a real source table only when it is a simple two-column table
/// with one explicitly numbered underscore blank per question. Any complex
/// markup, span, mismatched IDs or extra question text stays plain source text.
class ReadingPreviewTable {
  const ReadingPreviewTable(this.rows, this.instructions, this.header);

  final List<ReadingPreviewTableRow> rows;
  final String instructions;
  final (String, String)? header;

  static ReadingPreviewTable? tryParse(
      String html, List<Map<String, dynamic>> questions) {
    final tables = RegExp(r'<table\b[^>]*>([\s\S]*?)</table>',
            caseSensitive: false)
        .allMatches(html)
        .toList();
    if (tables.length != 1 || questions.isEmpty) return null;
    final table = tables.single;
    final body = table[1]!;
    if (RegExp(r'\b(?:rowspan|colspan)\s*=|<table\b',
            caseSensitive: false)
        .hasMatch(body)) {
      return null;
    }
    final matches = RegExp(r'<tr\b[^>]*>([\s\S]*?)</tr>',
            caseSensitive: false)
        .allMatches(body)
        .toList();
    // Reject other content in the table instead of silently dropping it.
    final leftover = body.replaceAll(
            RegExp(r'<tr\b[^>]*>[\s\S]*?</tr>', caseSensitive: false), '')
        .replaceAll(RegExp(r'</?(?:thead|tbody|tfoot)\b[^>]*>',
            caseSensitive: false), '').trim();
    if (leftover.isNotEmpty) return null;
    final byNumber = <int, Map<String, dynamic>>{
      for (final q in questions)
        if (q['question_number'] is int)
          q['question_number'] as int: q,
    };
    if (byNumber.length != questions.length) return null;
    final rows = <ReadingPreviewTableRow>[];
    (String, String)? header;
    for (final tr in matches) {
      final cells = RegExp(r'<(td|th)\b[^>]*>([\s\S]*?)</\1>',
              caseSensitive: false)
          .allMatches(tr[1]!)
          .toList();
      if (cells.length != 2) return null;
      if (tr[1]!.replaceAll(RegExp(
              r'<(td|th)\b[^>]*>[\s\S]*?</\1>', caseSensitive: false), '')
          .trim().isNotEmpty) {
        return null;
      }
      final label = ReadingPreviewFormat.plain(cells[0][2]);
      final answer = ReadingPreviewFormat.plain(cells[1][2]);
      if (label.isEmpty || answer.isEmpty) return null;
      if (cells.every((cell) => cell[1]!.toLowerCase() == 'th')) {
        if (header != null || rows.isNotEmpty) return null;
        header = (label, answer);
        continue;
      }
      final blank = RegExp(r'^(\d+)\s*[.):]\s*_{2,}$').firstMatch(answer);
      if (blank == null) return null;
      final number = int.tryParse(blank[1]!);
      final q = byNumber.remove(number);
      if (number == null || q == null || q['question_type'] != 'fill-blank' ||
          ReadingPreviewFormat.plain(q['question_text']).isNotEmpty ||
          ReadingPreviewFormat.plain(q['question_html']).isNotEmpty) {
        return null;
      }
      rows.add((number: number, label: label));
    }
    if (rows.isEmpty || byNumber.isNotEmpty) return null;
    return ReadingPreviewTable(
        List.unmodifiable(rows),
        ReadingPreviewFormat.plain(
            html.substring(0, table.start) + html.substring(table.end)),
        header);
  }
}
