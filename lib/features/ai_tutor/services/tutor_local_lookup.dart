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
          !RegExp(r'^sd-(grammar|vocab)-[a-z0-9-]{1,50}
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
    if (text.trim().isEmpty || text.trim().length > 2000) return null;
    final query = _normalize(text);
    bool matches(List<String> phrases) => phrases.any(query.contains);
    final learningIntent = matches(_intent);
    TutorLocalSource? selected;
    for (final rule in _rules) {
      if (matches(rule.aliases) ||
          matches(rule.strong) ||
          (learningIntent &&
              (matches(rule.examples) ||
                  (rule.source.id == _conditionalId &&
                      _conditionalTerms.every(query.contains))))) {
        // No arbitrary score or first-match winner when topics conflict.
        if (selected != null) return null;
        selected = rule.source;
      }
    }
    return selected;
  }
}
).hasMatch(id) ||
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
    if (text.trim().isEmpty || text.trim().length > 2000) return null;
    final query = _normalize(text);
    bool matches(List<String> phrases) => phrases.any(query.contains);
    final learningIntent = matches(_intent);
    TutorLocalSource? selected;
    for (final rule in _rules) {
      if (matches(rule.aliases) ||
          matches(rule.strong) ||
          (learningIntent &&
              (matches(rule.examples) ||
                  (rule.source.id == _conditionalId &&
                      _conditionalTerms.every(query.contains))))) {
        // No arbitrary score or first-match winner when topics conflict.
        if (selected != null) return null;
        selected = rule.source;
      }
    }
    return selected;
  }
}
