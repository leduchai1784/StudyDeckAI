import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../models/edu_word.dart';
import '../models/vocabulary_catalog.dart';
import '../models/vocabulary_completeness.dart';

/// Immutable source and membership identity from a canonical validated topic.
/// This is not publication/access permission; callers still verify current
/// catalog eligibility before opening a route or ranking a receipt.
class VocabularyPracticeSourceBinding {
  VocabularyPracticeSourceBinding._({
    required this.deckId,
    required this.sourceFingerprint,
    required this.membershipFingerprint,
    required this.isCefr,
    required List<int> wordIds,
  }) : wordIds = List.unmodifiable(wordIds);

  final String deckId, sourceFingerprint, membershipFingerprint;
  final bool isCefr;
  final List<int> wordIds;
  static const maxWords = 5000;
  static final _sha = RegExp(r'^[0-9a-f]{64}$');

  static bool _text(Object? value) =>
      value is String && value.trim().isNotEmpty && value == value.trim();
  static bool _hash(Object? value) =>
      value is String && _sha.hasMatch(value);
  static bool _ids(List<int> values) => values.isNotEmpty &&
      values.length <= maxWords && values.every((id) => id > 0) &&
      values.toSet().length == values.length;

  static String _digest(Object value) =>
      sha256.convert(utf8.encode(jsonEncode(value))).toString();

  static String? _canonicalCefr(Object? id) {
    if (id is! String) return null;
    final level = id.startsWith('CEFR_') ? id.substring(5) : id;
    return cefrLevels.contains(level) ? level : null;
  }

  static List<Object>? _source(Map raw) {
    final collection = VocabularyCollection.values.where((value) =>
        value.name == raw['catalog_collection']).firstOrNull;
    if (collection == null ||
        !_text(raw['id']) ||
        !_text(raw['catalog_course_id']) ||
        !_text(raw['catalog_lesson_id']) ||
        !_hash(raw['catalog_release_fingerprint'])) {
      return null;
    }
    return [collection.name, raw['catalog_course_id'] as String,
      raw['catalog_lesson_id'] as String, raw['id'] as String,
      raw['catalog_release_fingerprint'] as String];
  }

  static String _membership(List<EduWord> words) =>
      _digest(['vocabulary-membership-v2', for (final word in words) word.toJson()]);

  /// The exact Cloud topic carries the source release digest verified by
  /// its loader. Missing legacy fixture fields yield no binding, never
  /// a reconstructed identity from a mutable deck ID.
  static VocabularyPracticeSourceBinding? fromTopic(
      Map<String, dynamic> topic) {
    try {
      final id = topic['id'];
      if (!_text(id) || topic['catalog_preview'] == true ||
          topic['words'] is! List) {
        return null;
      }
      final rawWords = (topic['words'] as List).cast<Map<String, dynamic>>();
      if (rawWords.isEmpty || rawWords.length > maxWords ||
          rawWords.any((raw) => const {'pending', 'pending_review', 'rejected'}
              .contains(raw['review_status']))) {
        return null;
      }
      final words = rawWords.map(EduWord.fromJson).toList();
      final ids = words.map((word) => word.id).toList();
      if (!_ids(ids) || words.any((word) =>
          word.title.trim().isEmpty)) {
        return null;
      }

      final sources = <List<Object>>[];
      String deckId;
      bool isCefr;
      final composite = topic['catalog_source_topics'];
      if (composite != null) {
        final level = _canonicalCefr(id);
        if (level == null || composite is! List ||
            composite.isEmpty || composite.length > 2) {
          return null;
        }
        final collections = <String>{};
        final lessons = <String>{};
        for (final item in composite) {
          if (item is! Map) return null;
          final source = _source(item);
          if (source == null ||
              !const {'cefr', 'expandedCefr'}.contains(source[0]) ||
              _canonicalCefr(source[3]) != level ||
              !collections.add(source[0] as String) ||
              !lessons.add(source[2] as String)) {
            return null;
          }
          sources.add(source);
        }
        deckId = level;
        isCefr = true;
      } else {
        final source = _source(topic);
        if (source == null) return null;
        final collection = VocabularyCollection.values
            .singleWhere((value) => value.name == source[0]);
        if (collection.previewOnly && topic['catalog_owner_approved'] != true) {
          return null;
        }
        isCefr = collection.isCefr;
        if (collection.isCefr) {
          final level = _canonicalCefr(id);
          if (level == null) return null;
          deckId = level;
        } else {
          deckId = id as String;
        }
        sources.add(source);
      }
      // Imported cloud words can carry their own external topic ID in this
      // field. Only IDs from the exact verified source tuple(s) are permitted;
      // a personal deck identifier cannot be substituted for catalog identity.
      final sourceTopicIds = sources.map((source) => source[3] as String).toSet();
      if (words.any((word) => word.customDeckId?.isNotEmpty == true &&
          !sourceTopicIds.contains(word.customDeckId))) {
        return null;
      }
      return VocabularyPracticeSourceBinding._(
        deckId: deckId,
        sourceFingerprint: _digest(['vocabulary-source-v2', deckId,
          composite == null ? 'single' : 'combined', sources]),
        membershipFingerprint: _membership(words),
        isCefr: isCefr,
        wordIds: ids,
      );
    } catch (_) {
      return null;
    }
  }

  bool matchesWords(List<EduWord> words) {
    if (words.length != wordIds.length) return false;
    for (var i = 0; i < words.length; i++) {
      if (words[i].id != wordIds[i]) return false;
    }
    return _membership(words) == membershipFingerprint;
  }

  bool sameSource(VocabularyPracticeSourceBinding other) =>
      deckId == other.deckId && isCefr == other.isCefr &&
      sourceFingerprint == other.sourceFingerprint &&
      membershipFingerprint == other.membershipFingerprint &&
      sameMembership(other.wordIds);

  bool sameMembership(List<int> ids) {
    if (ids.length != wordIds.length) return false;
    for (var i = 0; i < ids.length; i++) {
      if (ids[i] != wordIds[i]) return false;
    }
    return true;
  }

  Map<String, Object> toJson() => {
    'deckId': deckId,
    'sourceFingerprint': sourceFingerprint,
    'membershipFingerprint': membershipFingerprint,
    'isCefr': isCefr,
    'wordIds': wordIds,
  };

  factory VocabularyPracticeSourceBinding.fromJson(Object? raw) {
    if (raw is! Map || raw.length != 5 ||
        !_text(raw['deckId']) ||
        !_hash(raw['sourceFingerprint']) ||
        !_hash(raw['membershipFingerprint']) ||
        raw['isCefr'] is! bool ||
        (raw['isCefr'] == true && !cefrLevels.contains(raw['deckId'])) ||
        raw['wordIds'] is! List ||
        (raw['wordIds'] as List).any((id) => id is! int)) {
      throw const FormatException('Invalid vocabulary source binding');
    }
    final ids = (raw['wordIds'] as List).cast<int>();
    if (!_ids(ids)) {
      throw const FormatException('Invalid vocabulary source membership');
    }
    return VocabularyPracticeSourceBinding._(
      deckId: raw['deckId'] as String,
      sourceFingerprint: raw['sourceFingerprint'] as String,
      membershipFingerprint: raw['membershipFingerprint'] as String,
      isCefr: raw['isCefr'] as bool,
      wordIds: ids,
    );
  }
}
