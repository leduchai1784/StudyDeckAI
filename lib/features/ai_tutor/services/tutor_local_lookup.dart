import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

/// Read-only copy of authored local notes and separately pinned extension.
/// The seven-note online QA parity bundle remains unchanged. This lookup does not
/// inspect an account, contact a service, reserve quota, or record history.
class TutorLocalSource {
  const TutorLocalSource({
    required this.id,
    required this.title,
    required this.revision,
    required this.sections,
  });

  final String id;
  final String title;
  final int revision;
  final List<String> sections;
}

class _LookupRule {
  const _LookupRule(this.source, this.aliases, this.strong, this.examples);
  final TutorLocalSource source;
  final List<String> aliases, strong, examples;
}

class TutorLocalLookup {
  const TutorLocalLookup._(this.sources, this._rules, this._intent,
      this._conditionalId, this._conditionalTerms, this._fold, this._marks);

  static const assetPath = 'assets/data/tutor_local_lookup_v2.json';
  static const assetSha256 =
      'fa240bbed29228bbc567e50fbbaa96186a1b0ad3e4ad059e44f96bae65d9e08b';
  static const corpusSha256 =
      '814ae97ae7ff9dc30c3c170e780f5b181ac6e08890f3ace7ced928afd585b052';
  static const extensionAssetPath = 'assets/data/tutor_local_extension_v3.json';
  static const extensionAssetSha256 =
      'f21df7cb14523b9e9f52f835b5a9c9e3fcbd10559fb3482dcf9691122832799c';
  final List<TutorLocalSource> sources;
  final List<_LookupRule> _rules;
  final List<String> _intent;
  final String _conditionalId;
  final List<String> _conditionalTerms;
  final Map<int, String> _fold;
  final Set<int> _marks;

  static Future<TutorLocalLookup> load({AssetBundle? bundle}) async {
    final source = bundle ?? rootBundle;
    final base = fromAssetText(await source.loadString(assetPath));
    return base.withLocalExtension(await source.loadString(extensionAssetPath));
  }

  static TutorLocalLookup fromAssetText(String text) {
    // The bundled bytes, including source text, rules and Unicode fold table,
    // are pinned. A stale, corrupt or substituted artifact is never searched.
    if (sha256.convert(utf8.encode(text)).toString() != assetSha256) {
      throw const FormatException('Unverified local source bundle');
    }
    final raw = jsonDecode(text);
    if (raw is! Map<String, dynamic> ||
        raw['schemaVersion'] != 'studydeck-tutor-local-v2' ||
        raw['corpusSha256'] != corpusSha256) {
      throw const FormatException('Invalid local source manifest');
    }
    final notes = raw['notes'];
    final rules = raw['rules'];
    final normalization = raw['normalization'];
    final conditional = raw['conditional'];
    if (notes is! List ||
        notes.length != 7 ||
        rules is! List ||
        rules.length != 7 ||
        normalization is! Map<String, dynamic> ||
        normalization['version'] != 'nfd-ascii-v1' ||
        conditional is! Map<String, dynamic>) {
      throw const FormatException('Invalid local source bundle');
    }
    List<String> strings(Object? value) {
      if (value is! List ||
          value.isEmpty ||
          value.any((item) => item is! String || item.trim().isEmpty)) {
        throw const FormatException('Invalid lookup phrase list');
      }
      return List.unmodifiable(value.cast<String>());
    }

    final byId = <String, TutorLocalSource>{};
    for (final note in notes) {
      if (note is! Map<String, dynamic> ||
          note['id'] is! String ||
          note['title'] is! String ||
          note['revision'] != 1) {
        throw const FormatException('Invalid local source');
      }
      final id = note['id'] as String;
      final sections = strings(note['sections']);
      if (byId.containsKey(id) ||
          !RegExp(r'^sd-(grammar|vocab)-[a-z0-9-]{1,50}$').hasMatch(id) ||
          sections.length != 2 ||
          sections.join(' ').length > 1000 ||
          (note['title'] as String).trim().isEmpty) {
        throw const FormatException('Invalid local source boundary');
      }
      byId[id] = TutorLocalSource(
          id: id, title: note['title'] as String, revision: 1, sections: sections);
    }

    final lookupRules = <_LookupRule>[];
    final ruleIds = <String>{};
    for (final rule in rules) {
      if (rule is! Map<String, dynamic> ||
          rule['id'] is! String ||
          byId[rule['id']] == null ||
          !ruleIds.add(rule['id'] as String)) {
        throw const FormatException('Invalid source lookup rule');
      }
      lookupRules.add(_LookupRule(byId[rule['id']]!, strings(rule['aliases']),
          strings(rule['strong']), strings(rule['examples'])));
    }
    final conditionalId = conditional['id'];
    if (conditionalId is! String || !byId.containsKey(conditionalId)) {
      throw const FormatException('Invalid conditional lookup rule');
    }
    final foldRaw = normalization['fold'];
    final marksRaw = normalization['marks'];
    if (foldRaw is! Map<String, dynamic> || marksRaw is! List) {
      throw const FormatException('Invalid normalization table');
    }
    final fold = <int, String>{};
    for (final entry in foldRaw.entries) {
      final code = int.tryParse(entry.key);
      final value = entry.value;
      if (code == null ||
          code < 128 ||
          code > 0x10ffff ||
          value is! String ||
          !RegExp(r'^[a-z0-9 ]+$').hasMatch(value) ||
          value.trim().isEmpty) {
        throw const FormatException('Invalid Unicode fold');
      }
      fold[code] = value;
    }
    final marks = <int>{};
    for (final range in marksRaw) {
      if (range is! List ||
          range.length != 2 ||
          range[0] is! int ||
          range[1] is! int) {
        throw const FormatException('Invalid combining-mark range');
      }
      final start = range[0] as int, end = range[1] as int;
      if (start < 128 || end < start || end > 0x10ffff || end - start > 1024) {
        throw const FormatException('Invalid combining-mark boundary');
      }
      for (var code = start; code <= end; code++) {
        marks.add(code);
      }
    }
    return TutorLocalLookup._(
        List.unmodifiable(byId.values),
        List.unmodifiable(lookupRules),
        strings(raw['learningIntent']),
        conditionalId,
        strings(conditional['required']),
        Map.unmodifiable(fold),
        Set.unmodifiable(marks));
  }

  /// A local-only authored supplement. It does not change the agreed online
  /// pilot corpus, endpoint, authorization, or quota.
  TutorLocalLookup withLocalExtension(String text) {
    if (sources.length != 7 ||
        sha256.convert(utf8.encode(text)).toString() != extensionAssetSha256) {
      throw const FormatException('Unverified local extension');
    }
    final raw = jsonDecode(text);
    if (raw is! Map<String, dynamic> ||
        raw['schemaVersion'] != 'studydeck-tutor-local-extension-v3' ||
        raw['baseCorpusSha256'] != corpusSha256 ||
        raw['notes'] is! List ||
        raw['rules'] is! List) {
      throw const FormatException('Invalid local extension manifest');
    }
    final notes = raw['notes'] as List;
    final rules = raw['rules'] as List;
    if (notes.length != 12 || rules.length != 12) {
      throw const FormatException('Invalid local extension size');
    }
    List<String> strings(Object? value) {
      if (value is! List || value.isEmpty ||
          value.any((x) => x is! String || x.trim().isEmpty)) {
        throw const FormatException('Invalid extension phrase list');
      }
      return List.unmodifiable(value.cast<String>());
    }
    final byId = <String, TutorLocalSource>{};
    final baseIds = sources.map((source) => source.id).toSet();
    for (final note in notes) {
      if (note is! Map<String, dynamic> || note['id'] is! String ||
          note['title'] is! String || note['revision'] != 1) {
        throw const FormatException('Invalid local extension source');
      }
      final id = note['id'] as String;
      final sections = strings(note['sections']);
      if (baseIds.contains(id) || byId.containsKey(id) ||
          !RegExp(r'^sd-(grammar|vocab)-[a-z0-9-]{1,50}$').hasMatch(id) ||
          sections.length != 2 || sections.join(' ').length > 1000 ||
          (note['title'] as String).trim().isEmpty) {
        throw const FormatException('Invalid extension source boundary');
      }
      byId[id] = TutorLocalSource(
          id: id, title: note['title'] as String, revision: 1, sections: sections);
    }
    final extraRules = <_LookupRule>[];
    final ruleIds = <String>{};
    for (final rule in rules) {
      if (rule is! Map<String, dynamic> || rule['id'] is! String ||
          byId[rule['id']] == null || !ruleIds.add(rule['id'] as String)) {
        throw const FormatException('Invalid local extension rule');
      }
      extraRules.add(_LookupRule(byId[rule['id']]!,
          strings(rule['aliases']), strings(rule['strong']), strings(rule['examples'])));
    }
    return TutorLocalLookup._(
        List.unmodifiable([...sources, ...byId.values]),
        List.unmodifiable([..._rules, ...extraRules]),
        _intent, _conditionalId, _conditionalTerms, _fold, _marks);
  }

  String _normalize(String value) {
    final out = StringBuffer();
    for (final code in value.runes) {
      if ((code >= 97 && code <= 122) || (code >= 48 && code <= 57)) {
        out.writeCharCode(code);
      } else if (code >= 65 && code <= 90) {
        out.writeCharCode(code + 32);
      } else if (_marks.contains(code)) {
        continue;
      } else {
        out.write(_fold[code] ?? ' ');
      }
    }
    return ' ${out.toString().trim().replaceAll(RegExp(r" +"), " ")} ';
  }

  TutorLocalSource? lookup(String text) {
    final matched = candidates(text);
    // No arbitrary score or first-match winner when topics conflict.
    return matched.length == 1 ? matched.single : null;
  }

  /// Exact matching notes in manifest order, not a relevance ranking.
  /// Local browsing may offer these choices without answering the query.
  List<TutorLocalSource> candidates(String text) {
    if (text.trim().isEmpty || text.trim().length > 2000) return const [];
    final query = _normalize(text);
    bool matches(List<String> phrases) => phrases.any(query.contains);
    final learningIntent = matches(_intent);
    final selected = <TutorLocalSource>[];
    for (final rule in _rules) {
      if (matches(rule.aliases) ||
          matches(rule.strong) ||
          (learningIntent &&
              (matches(rule.examples) ||
                  (rule.source.id == _conditionalId &&
                      _conditionalTerms.every(query.contains))))) {
        selected.add(rule.source);
      }
    }
    return List.unmodifiable(selected);
  }
  // Local-only alternate phrasing reviewed against the existing authored notes.
  // These are bounded whole-token phrases, not generated text or new sources.
  // The online seven-note exact lookup and parity rules above stay unchanged.
  static const _relatedAnchors = <String, List<String>>{
    // Experience with present perfect (second section).
    'sd-grammar-tense-01': ['have you ever'],
    // Choose a/an using sound (first section).
    'sd-grammar-articles-01': ['a an theo am'],
    // The contrasting temporary transfer directions (both sections).
    'sd-vocab-contrast-01': ['borrowed vs lent'],
    // Quantifiers (second section).
    'sd-grammar-countable-01': ['many vs much', 'a few vs a little'],
    // Third-person singular verb form (first section).
    'sd-grammar-agreement-01': ['dong tu them s voi he she it'],
    // Common make/do collocations (both sections).
    'sd-vocab-make-do-01': ['made a decision vs did a decision'],
    // Unreal past condition/result (first section).
    'sd-grammar-third-conditional-01': ['if had done would have done'],
    // Activity around the present and present-continuous form (first section).
    'sd-grammar-present-continuous-01': [
      'am is are v ing', 'hanh dong dang dien ra o hien tai',
    ],
    // Past activity in progress and past-continuous form (first section).
    'sd-grammar-past-continuous-01': [
      'was were v ing', 'hanh dong dang dien ra trong qua khu',
    ],
    // Contrasting two future forms (both sections).
    'sd-grammar-future-choice-01': ['will hay going to', 'will versus going to'],
    // Be + past participle (first section).
    'sd-grammar-passive-01': ['be v3', 'be plus v3'],
    // Backshift and statement order in reported questions (second section).
    'sd-grammar-reported-01': ['reported questions', 'lui thi khi tuong thuat'],
    // Relative pronouns and defining clauses (first/second sections).
    'sd-grammar-relative-01': ['dai tu quan he', 'who which that'],
    // Real possible future conditional (first section).
    'sd-grammar-first-conditional-01': ['if v1 will v1'],
    // Unreal present/future conditional (first section).
    'sd-grammar-second-conditional-01': ['if v2 would v1'],
    // Longer adjective forms (first section).
    'sd-grammar-comparison-01': ['more vs most'],
    // Prohibition vs lack of obligation (second section).
    'sd-grammar-modals-01': ['must not vs do not have to'],
    // Common verb/noun contrast (both sections).
    'sd-vocab-affect-effect-01': ['affects vs effects'],
    // Starting point and duration (both sections).
    'sd-vocab-since-for-01': [
      'since moc thoi gian', 'for khoang thoi gian',
    ],
  };

  // Questions already documented as safe misses in the original corpus
  // evaluation can still point at the same reviewed local notes. Unlike the
  // ordinary topic anchors, these everyday phrases never trigger on their
  // own: require an explicit correction/counting/grammar-form question.
  static bool _contextualRelated(String sourceId, String query) {
    bool hasAny(List<String> phrases) => phrases.any(query.contains);
    final correctionQuestion = hasAny(const [
          ' can i say ', ' should i say ', ' which is correct ',
        ]) ||
        (query.startsWith(' is ') && query.contains(' correct ')) ||
        ((query.startsWith(' noi ') || query.startsWith(' dung ')) &&
            query.contains(' dung khong '));
    switch (sourceId) {
      case 'sd-grammar-countable-01':
        // Only known plural countable examples, not an inferred POS tag.
        final quantifier = correctionQuestion &&
            hasAny(const [
              ' much chairs ', ' much books ', ' much apples ',
              ' much questions ',
            ]);
        final measure = hasAny(const [
              ' how to count ', ' how do i count ', ' how can i count ',
            ]) &&
            hasAny(const [' piece of advice ', ' pieces of advice ']);
        return quantifier || measure;
      case 'sd-vocab-make-do-01':
        return correctionQuestion && query.contains(' do exercises ');
      case 'sd-grammar-third-conditional-01':
        return hasAny(const [
              ' giai thich ', ' cong thuc ', ' viet the nao ', ' cach dung ',
            ]) &&
            hasAny(const [
              ' dieu kien khong co that trong qua khu ',
              ' dieu kien khong that trong qua khu ',
            ]);
      default:
        return false;
    }
  }

  /// Only when the exact lookup finds nothing, suggest pinned notes sharing an
  /// alternate grammar/vocabulary phrase. The caller must offer a source
  /// choice, not answer automatically even when there is one suggestion.
  /// Manifest order is stable, not a relevance score.
  List<TutorLocalSource> relatedCandidates(String text) {
    if (text.trim().isEmpty ||
        text.trim().length > 2000 ||
        candidates(text).isNotEmpty) {
      return const [];
    }
    final query = _normalize(text);
    final learningIntent = _intent.any((phrase) =>
            phrase != ' which ' && query.contains(phrase)) ||
        const [
          ' explain ', ' difference between ', ' what is ',
          ' when should ', ' how to use ', ' which is correct ', ' khi nao ',
          ' phan biet ', ' cong thuc ', ' cach dung ',
        ].any(query.contains);
    return List.unmodifiable(sources.where((source) {
      final anchors = _relatedAnchors[source.id];
      if (_contextualRelated(source.id, query)) return true;
      if (anchors == null) return false;
      return anchors.any((phrase) {
        final anchor = ' $phrase ';
        // A bare multiword topic is allowed. Otherwise require learning intent
        // and the complete token-bound phrase; no fuzzy/partial word matching.
        return query == anchor || (learningIntent && query.contains(anchor));
      });
    }));
  }
}
