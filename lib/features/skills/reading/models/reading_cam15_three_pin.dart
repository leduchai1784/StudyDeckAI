import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'cloud_reading_models.dart';

/// Only the reviewed candidate identity, never keys. A pinned candidate is
/// not release approval: the distinct server RPC must still authorize access.
abstract final class ReadingCam15ThreePin {
  static const testId = 'cam-15-3';
  static const releaseSha =
      '23aac363225eab66015b11fa0470843c1a9c8eec7b29472a276650090832d90a';
  // Hashes of canonicalized, answer-free public projection and option banks,
  // derived from the exact source in the pending #149 offline preparation.
  static const _publicCatalogSha =
      '1360ef85647a3d11a9bc792fcb5f225452f4a0744218e8685bda2b5d8f261e05';
  static const _publicOptionsSha =
      '3acb560e532409eae331048748a775749cf49c26a17897d83a1bd4c49b9e9aea';

  static bool exactFields(Map row, Set<String> fields) =>
      row.length == fields.length && fields.every(row.containsKey);

  static void validateDto(Map<String, dynamic> dto) {
    if (!exactFields(dto,
            {'resource_id', 'kind', 'release_sha', 'sections', 'questions'}) ||
        dto['resource_id'] != testId ||
        dto['kind'] != 'reading' ||
        dto['release_sha'] != releaseSha ||
        dto['sections'] is! List ||
        (dto['sections'] as List).length != 3 ||
        dto['questions'] is! List ||
        (dto['questions'] as List).length != 40) {
      throw const FormatException('Reading candidate unavailable');
    }
    for (final part in dto['sections'] as List) {
      if (part is! Map ||
          !exactFields(part, {'id', 'title', 'body'}) ||
          part.values.any((value) => value is! String)) {
        throw const FormatException('Reading candidate section mismatch');
      }
    }
    final options = <Object?>[];
    for (var i = 0; i < 40; i++) {
      final row = (dto['questions'] as List)[i];
      final n = i + 1;
      final expectedType = n <= 7
          ? 'tfng'
          : n >= 14 && n <= 20
              ? 'matching-info'
              : n >= 37
                  ? 'multiple-choice'
                  : 'fill-blank';
      if (row is! Map ||
          !exactFields(row, {'id', 'number', 'type', 'prompt', 'options'}) ||
          row['id'] != '${testId}_q$n' ||
          row['number'] != n ||
          row['type'] != expectedType ||
          (row['prompt'] != null && row['prompt'] is! String)) {
        throw const FormatException('Reading candidate question mismatch');
      }
      final bank = row['options'];
      if (bank != null &&
          (bank is! List ||
              bank.any((option) =>
                  option is! Map ||
                  !exactFields(option, {'value', 'label'}) ||
                  option['value'] is! String ||
                  option['label'] is! String))) {
        throw const FormatException('Reading candidate option mismatch');
      }
      options.add([row['id'], bank]);
    }
    if (_hash(options) != _publicOptionsSha) {
      throw const FormatException('Reading candidate option bank changed');
    }
  }

  static void validateCatalog(
      ReadingCatalogItem item, List<ReadingCatalogPassage> catalog) {
    if (item.id != testId ||
        item.book != 15 ||
        item.number != 3 ||
        item.questionCount != 40) {
      throw const FormatException('Reading candidate identity mismatch');
    }
    final projection = {
      'sections': [
        for (final part in catalog)
          {
            'id': part.id,
            'part': part.part,
            'title': part.title,
            'body': part.html,
          }
      ],
      'questions': [
        for (final part in catalog)
          for (final row in part.questions)
            {
              'id': row['id'],
              'passage_id': row['passage_id'],
              'number': row['question_number'],
              'type': row['question_type'],
              'prompt': row['question_text'],
              'group_id': row['group_id'],
              'group_html': row['group_html'],
              'question_html': row['question_html'],
              'block_config': row['block_config'],
            }
      ],
    };
    if (_hash(projection) != _publicCatalogSha) {
      throw const FormatException('Reading candidate catalog changed');
    }
  }

  static String _hash(Object? value) =>
      sha256.convert(utf8.encode(jsonEncode(_sorted(value)))).toString();

  static Object? _sorted(Object? value) {
    if (value is Map) {
      final keys = value.keys.cast<String>().toList()..sort();
      return {for (final key in keys) key: _sorted(value[key])};
    }
    if (value is List) return value.map(_sorted).toList();
    return value;
  }
}
