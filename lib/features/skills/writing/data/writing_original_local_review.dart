import '../models/writing_model.dart';

/// Literal overlap only. A matched number, unit or label is never evidence
/// that a statement is true, well-associated, complete or well-written.
class WritingLiteralReview {
  final List<String> values;
  final List<String> periods;
  final List<String> units;
  final List<String> labels;

  const WritingLiteralReview({
    required this.values,
    required this.periods,
    required this.units,
    required this.labels,
  });

  static WritingLiteralReview fromVisual(
    WritingOriginalVisual visual,
    String essay,
  ) {
    final values = <int>{};
    final periods = <String>{};
    final units = <String>{};
    final labels = <String>{};

    void label(String value) {
      if (RegExp(r'^\d{4}$').hasMatch(value)) {
        periods.add(value);
      } else {
        labels.add(value);
      }
    }

    void read(WritingOriginalVisual source) {
      switch (source) {
        case WritingOriginalBarChart():
          units.add(source.unit);
          for (final point in source.points) {
            label(point.label);
            values.add(point.value);
          }
        case WritingOriginalTable():
          units.add(source.unit);
          for (final column in source.columns) {
            label(column);
          }
          for (final row in source.rows) {
            label(row.label);
            values.addAll(row.values);
          }
        case WritingOriginalLineChart():
          units.add(source.unit);
          periods.addAll(source.labels);
          for (final series in source.series) {
            label(series.label);
            values.addAll(series.values);
          }
        case WritingOriginalPieChart():
          units.add(source.unit);
          periods.addAll(source.periods);
          for (final row in source.rows) {
            label(row.label);
            values.addAll(row.values);
          }
        case WritingOriginalMap():
          for (final layout in source.layouts) {
            periods.add(layout.label);
            for (final row in layout.rows) {
              labels.addAll(row);
            }
          }
        case WritingOriginalProcess():
          for (final step in source.steps) {
            labels.add(step.label);
          }
        case WritingOriginalMixedChart():
          read(source.bar);
          read(source.table);
      }
    }

    read(visual);
    final numberTokens = _integerTokens(essay);
    final normalizedEssay = essay.replaceAll(RegExp(r'\s+'), ' ').trim();
    const monthNames = {
      'Jan': 'January',
      'Feb': 'February',
      'Mar': 'March',
      'Apr': 'April',
      'May': 'May',
      'Jun': 'June',
    };
    bool hasLabel(String word) {
      final full = monthNames[word];
      // Lower-case "may" is often a modal verb, not the month.
      if (word == 'May') {
        return _literal(normalizedEssay, word, caseSensitive: true);
      }
      return _literal(normalizedEssay, word) ||
          (full != null && full != word && _literal(normalizedEssay, full));
    }
    return WritingLiteralReview(
      values: List<String>.unmodifiable(
          values.where(numberTokens.contains).map((value) => '$value')),
      periods: List<String>.unmodifiable(periods.where((period) {
        final number = int.tryParse(period);
        return number == null
            ? _literal(normalizedEssay, period)
            : numberTokens.contains(number);
      })),
      units: List<String>.unmodifiable({
        for (final unit in units) ..._unitMatches(normalizedEssay, unit),
      }),
      labels: List<String>.unmodifiable(labels.where(hasLabel)),
    );
  }

  static Set<int> _integerTokens(String essay) {
    final result = <int>{};
    final pattern = RegExp(r'\d+(?:[.,]\d+)*');
    final wordChar = RegExp(r'[\p{L}\p{M}\p{N}\p{Pc}]', unicode: true);
    for (final token in pattern.allMatches(essay)) {
      // Inspect full Unicode scalar values, not UTF-16 code units. A chart
      // value embedded in a non-Latin word or identifier is not standalone.
      final before = token.start == 0
          ? ''
          : String.fromCharCode(essay.substring(0, token.start).runes.last);
      final after = token.end == essay.length
          ? ''
          : String.fromCharCode(essay.substring(token.end).runes.first);
      // Do not match digits inside identifiers, signed negatives, decimals,
      // or an unrelated grouped quantity. A leading currency symbol is OK.
      if (wordChar.hasMatch(before) ||
          wordChar.hasMatch(after) ||
          before == '+' ||
          before == '-' ||
          before == '−') {
        continue;
      }
      final raw = token.group(0)!;
      if (raw.contains('.') ||
          (raw.contains(',') &&
              !RegExp(r'^\d{1,3}(,\d{3})+$').hasMatch(raw))) {
        continue;
      }
      final value = int.tryParse(raw.replaceAll(',', ''));
      if (value != null) result.add(value);
    }
    return result;
  }

  static bool _literal(
    String essay,
    String phrase, {
    bool caseSensitive = false,
  }) =>
      RegExp(
        r'(^|[^\p{L}\p{M}\p{N}\p{Pc}])' '${RegExp.escape(phrase)}'
        r'(?=$|[^\p{L}\p{M}\p{N}\p{Pc}])',
        caseSensitive: caseSensitive,
        unicode: true,
      ).hasMatch(essay);

  static Iterable<String> _unitMatches(String essay, String unit) sync* {
    if (unit.startsWith('%')) {
      if (essay.contains('%')) yield '%';
      if (_literal(essay, 'percent')) yield 'percent';
      if (_literal(essay, 'per cent')) yield 'per cent';
    } else if (unit.startsWith('£')) {
      if (essay.contains('£')) yield '£';
      if (_literal(essay, 'pound')) yield 'pound';
      if (_literal(essay, 'pounds')) yield 'pounds';
    } else if (_literal(essay, unit)) {
      yield unit;
    }
  }
}
