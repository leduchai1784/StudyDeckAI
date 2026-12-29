import 'dart:convert';

import 'package:crypto/crypto.dart';
import '../models/vocabulary_catalog.dart';

/// Ephemeral identity of an already validated current starter, never a
/// completion receipt, new permission, or a persisted learner fingerprint.
String vocabularyStarterSourceFingerprint(
    VocabularyTopicSummary summary, Map<String, dynamic> topic) {
  Object summaryKey(VocabularyTopicSummary row) => [
    row.collection.name, row.courseId, row.lessonId, row.title, row.orderIndex,
    row.releaseDescription, row.cefrLevel,
    for (final child in row.sources) summaryKey(child),
  ];
  Object? canonical(Object? value) {
    if (value is Map) {
      final keys = value.keys.cast<String>().toList()..sort();
      return {for (final key in keys) key: canonical(value[key])};
    }
    if (value is List) return value.map(canonical).toList();
    return value;
  }
  return sha256.convert(utf8.encode(jsonEncode([
    summaryKey(summary), canonical(topic),
  ]))).toString();
}
