/// Required learning fields for the owner-requested CEFR cleanup.
/// Optional audio, translated examples and collocations do not decide inclusion.
const cefrRequiredFields = <String>[
  'title',
  'viword',
  'description',
  'part_of_speech',
  'transcription',
  'example',
];

bool _hasContent(Object? value, String field) {
  if (value is! String) return false;
  final text = value
      .replaceAll(RegExp('[\u200B-\u200D\uFEFF]'), '')
      .trim()
      .toLowerCase();
  if (const {'', '-', '—', '...', '…', 'n/a', '//', '/.../'}.contains(text)) {
    return false;
  }
  return field == 'title' ||
      !const {'null', 'none', 'unknown', 'undefined', 'tbd'}.contains(text);
}

List<String> missingCefrFields(Map<String, dynamic> word) => [
      for (final field in cefrRequiredFields)
        if (!_hasContent(word[field], field)) field,
    ];

bool isCompleteCefrWord(Map<String, dynamic> word) =>
    missingCefrFields(word).isEmpty;

/// Creates an active catalog payload without mutating source records or IDs.
Map<String, dynamic> completeCefrTopic(Map<String, dynamic> source) {
  final raw = source['words'];
  if (raw is! List) throw const FormatException('Invalid CEFR word inventory');
  final words = <Map<String, dynamic>>[];
  for (final word in raw) {
    if (word is! Map<String, dynamic>) {
      throw const FormatException('Invalid CEFR word');
    }
    if (isCompleteCefrWord(word)) words.add(word);
  }
  final enriched = words
      .where((word) => word['join_status'] == 'enriched_word_atlas')
      .length;
  return {
    ...source,
    'words': words,
    if (source.containsKey('word_count')) 'word_count': words.length,
    if (source.containsKey('enriched_count')) 'enriched_count': enriched,
    if (source.containsKey('metadata_only_count'))
      'metadata_only_count': words.length - enriched,
  };
}

const cefrLevels = ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'];

String? _canonicalCefrLevel(Object? value) {
  if (value is! String) return null;
  final level = value.startsWith('CEFR_') ? value.substring(5) : value;
  return cefrLevels.contains(level) ? level : null;
}

/// Old-deck entries come first, retaining their IDs and saved index order.
/// Only equal content in all six required fields is visually deduplicated.
Map<String, dynamic> mergeCompleteCefrTopics(
    String level, List<Map<String, dynamic>> sources) {
  if (!cefrLevels.contains(level) || sources.isEmpty || sources.length > 2) {
    throw const FormatException('Invalid combined CEFR level');
  }
  final words = <Map<String, dynamic>>[];
  final signatures = <List<String>>[];
  final seenIds = <int, List<String>>{};
  for (final source in sources) {
    if (_canonicalCefrLevel(source['id']) != level ||
        (source.containsKey('level') &&
            _canonicalCefrLevel(source['level']) != level)) {
      throw const FormatException('CEFR source belongs to another level');
    }
    for (final word in completeCefrTopic(source)['words'] as List) {
      final id = word['id'];
      if (id is! int) throw const FormatException('Invalid CEFR word identity');
      final signature = [
        for (final field in cefrRequiredFields)
          (word[field] as String)
              .trim()
              .toLowerCase()
              .replaceAll(RegExp(r'\s+'), ' '),
      ];
      bool equal(List<String> other) {
        for (var i = 0; i < signature.length; i++) {
          if (signature[i] != other[i]) return false;
        }
        return true;
      }

      if (seenIds.containsKey(id) && !equal(seenIds[id]!)) {
        throw const FormatException('Conflicting CEFR word identity');
      }
      seenIds[id] = signature;
      if (signatures.any(equal)) continue;
      signatures.add(signature);
      words.add(word as Map<String, dynamic>);
    }
  }
  return {
    'id': level,
    'level': level,
    'title': 'CEFR $level',
    'words': words,
    'word_count': words.length,
    'catalog_preview': sources.any((s) => s['catalog_preview'] == true),
    'catalog_show_review_status': false,
    'catalog_source_topics': [
      for (final source in sources)
        {
          'id': source['id'],
          'catalog_lesson_id': source['catalog_lesson_id'],
          'catalog_course_id': source['catalog_course_id'],
          if (source['catalog_collection'] != null)
            'catalog_collection': source['catalog_collection'],
          if (source['catalog_release_fingerprint'] != null)
            'catalog_release_fingerprint': source['catalog_release_fingerprint'],
        }
    ],
  };
}
