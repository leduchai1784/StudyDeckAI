import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../../../core/network/supabase_service.dart';
import '../../../core/storage/user_scope.dart';

typedef SharedCatalogLookupTransport = Future<Object?> Function(
    Map<String, Object?> body);

class SharedCatalogLookupException implements Exception {
  const SharedCatalogLookupException();
}

const _namespaces = {
  'studydeck.catalog.v1.cefr',
  'studydeck.catalog.v1.ielts_open',
  'studydeck.catalog.v1.ielts_legacy',
  'studydeck.catalog.v1.expanded_cefr',
  'studydeck.catalog.v1.expanded_topic',
};
const _locators = {'meaning', 'example', 'pronunciation', 'partOfSpeech'};
final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');
final _sha = RegExp(r'^[0-9a-f]{64}$');
final _id = RegExp(r'^[A-Za-z0-9._:-]{1,80}$');

Map<String, Object?>? _object(Object? raw) {
  if (raw is! Map || raw.keys.any((key) => key is! String)) return null;
  return Map<String, Object?>.from(raw);
}

bool _exact(Map<String, Object?>? map, Set<String> keys) =>
    map != null &&
    map.length == keys.length &&
    keys.every(map.containsKey);

bool _matches(Object? value, RegExp pattern) =>
    value is String && pattern.hasMatch(value);
bool _text(Object? value, int max) =>
    value is String && value.trim().isNotEmpty && value.length <= max;

Uri? _safeUrl(Object? value, {bool source = false}) {
  if (!_text(value, 512)) return null;
  final uri = Uri.tryParse(value! as String);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return null;
  }
  final host = uri.host.toLowerCase().replaceFirst(RegExp(r'\.$'), '');
  if (source &&
      (host == 'theieltsdictionary.com' ||
          host.endsWith('.theieltsdictionary.com'))) {
    return null;
  }
  return uri;
}

/// Deliberately independent of the archived sd-* local-note citation format.
class SharedCatalogCitationRef {
  const SharedCatalogCitationRef._({
    required this.chunkId,
    required this.sourceId,
    required this.sourceRevision,
    required this.payloadSha256,
    required this.excerptSha256,
  });

  final String chunkId;
  final String sourceId;
  final String sourceRevision;
  final String payloadSha256;
  final String excerptSha256;

  static const keys = {
    'chunkId',
    'sourceId',
    'sourceRevision',
    'payloadSha256',
    'excerptSha256',
  };

  static SharedCatalogCitationRef? _read(Map<String, Object?> map) {
    if (!_matches(map['chunkId'], _uuid) ||
        !_matches(map['sourceId'], _id) ||
        !_matches(map['sourceRevision'], _id) ||
        !_matches(map['payloadSha256'], _sha) ||
        !_matches(map['excerptSha256'], _sha)) {
      return null;
    }
    return SharedCatalogCitationRef._(
      chunkId: map['chunkId']! as String,
      sourceId: map['sourceId']! as String,
      sourceRevision: map['sourceRevision']! as String,
      payloadSha256: map['payloadSha256']! as String,
      excerptSha256: map['excerptSha256']! as String,
    );
  }

  Map<String, Object?> toJson() => {
        'chunkId': chunkId,
        'sourceId': sourceId,
        'sourceRevision': sourceRevision,
        'payloadSha256': payloadSha256,
        'excerptSha256': excerptSha256,
      };

  bool sameAs(SharedCatalogCitationRef other) =>
      chunkId == other.chunkId &&
      sourceId == other.sourceId &&
      sourceRevision == other.sourceRevision &&
      payloadSha256 == other.payloadSha256 &&
      excerptSha256 == other.excerptSha256;
}

class SharedCatalogCitation {
  const SharedCatalogCitation._({
    required this.reference,
    required this.namespace,
    required this.courseId,
    required this.lessonId,
    required this.vocabularyId,
    required this.locator,
    required this.title,
    required this.excerpt,
    required this.sourceUrl,
    required this.licenseId,
    required this.licenseUrl,
    required this.attribution,
  });

  final SharedCatalogCitationRef reference;
  final String namespace, courseId, lessonId, vocabularyId, locator;
  final String title, excerpt, licenseId, attribution;
  final Uri sourceUrl, licenseUrl;

  static SharedCatalogCitation? read(Object? raw) {
    final map = _object(raw);
    if (!_exact(map, {
      ...SharedCatalogCitationRef.keys,
      'namespace',
      'courseId',
      'lessonId',
      'vocabularyId',
      'locator',
      'title',
      'excerpt',
      'sourceUrl',
      'licenseId',
      'licenseUrl',
      'attribution',
    })) {
      return null;
    }
    final fields = map!;
    final ref = SharedCatalogCitationRef._read(fields);
    final source = _safeUrl(fields['sourceUrl'], source: true);
    final license = _safeUrl(fields['licenseUrl']);
    if (ref == null ||
        source == null ||
        license == null ||
        !_namespaces.contains(fields['namespace']) ||
        !_matches(fields['courseId'], _uuid) ||
        !_matches(fields['lessonId'], _uuid) ||
        !_matches(fields['vocabularyId'], _uuid) ||
        !_locators.contains(fields['locator']) ||
        !_text(fields['title'], 120) ||
        !_text(fields['excerpt'], 1000) ||
        !_text(fields['licenseId'], 80) ||
        !_text(fields['attribution'], 300) ||
        sha256.convert(utf8.encode(fields['excerpt']! as String)).toString() !=
            ref.excerptSha256) {
      return null;
    }
    return SharedCatalogCitation._(
      reference: ref,
      namespace: fields['namespace']! as String,
      courseId: fields['courseId']! as String,
      lessonId: fields['lessonId']! as String,
      vocabularyId: fields['vocabularyId']! as String,
      locator: fields['locator']! as String,
      title: fields['title']! as String,
      excerpt: fields['excerpt']! as String,
      sourceUrl: source,
      licenseId: fields['licenseId']! as String,
      licenseUrl: license,
      attribution: fields['attribution']! as String,
    );
  }
}

class SharedCatalogLookupReply {
  const SharedCatalogLookupReply._(this.citations);
  final List<SharedCatalogCitation> citations;
  bool get hasEvidence => citations.isNotEmpty;

  static SharedCatalogLookupReply? read(Object? raw) {
    final map = _object(raw);
    if (!_exact(map, {'grounding', 'text', 'citations'})) return null;
    final fields = map!;
    final list = fields['citations'];
    if (!_text(fields['text'], 300) || list is! List) return null;
    if (fields['grounding'] == 'insufficient_evidence' && list.isEmpty) {
      return const SharedCatalogLookupReply._([]);
    }
    if (fields['grounding'] != 'reference_used' ||
        list.isEmpty ||
        list.length > 3) {
      return null;
    }
    final citations = <SharedCatalogCitation>[];
    for (final item in list) {
      final citation = SharedCatalogCitation.read(item);
      if (citation == null ||
          citations.any((other) =>
              other.reference.chunkId == citation.reference.chunkId ||
              other.locator == citation.locator ||
              other.vocabularyId != citation.vocabularyId ||
              other.courseId != citation.courseId ||
              other.lessonId != citation.lessonId)) {
        return null;
      }
      citations.add(citation);
    }
    return SharedCatalogLookupReply._(List.unmodifiable(citations));
  }
}

@visibleForTesting
bool sharedCatalogRouteEnabled({
  required bool optedIn,
  required bool web,
  required TargetPlatform platform,
  required Uri origin,
}) {
  if (!optedIn) return false;
  if (web) {
    return origin.scheme == 'https' &&
        origin.host == 'studydeck-ai-omega.vercel.app' &&
        origin.port == 443;
  }
  return platform == TargetPlatform.android;
}

/// Public source-only and temporary QA retrieval never share a runtime route.
@visibleForTesting
String? sharedCatalogEndpoint({
  required bool qaOptedIn,
  required bool publicExamplesOptedIn,
  required bool web,
  required TargetPlatform platform,
  required Uri origin,
}) {
  if (!sharedCatalogRouteEnabled(
    optedIn: qaOptedIn || publicExamplesOptedIn,
    web: web,
    platform: platform,
    origin: origin,
  )) {
    return null;
  }
  // Preserve the existing QA lane when its explicit build opt-in is present.
  return qaOptedIn ? 'shared-catalog-lookup' : 'shared-catalog-public-examples';
}

/// Only the separate retrieval endpoint; no Gemini/pilot routing, local notes,
/// persistent history, or provider calls.
class SharedCatalogLookupService {
  SharedCatalogLookupService._(this._transport, this._scope,
      {this.publicExamples = false});
  final bool publicExamples;
  final SharedCatalogLookupTransport _transport;
  final UserScope _scope;

  @visibleForTesting
  SharedCatalogLookupService.forTesting(
      SharedCatalogLookupTransport transport, UserScope scope,
      {bool publicExamples = false})
      : this._(transport, scope, publicExamples: publicExamples);

  static SharedCatalogLookupService? maybeProduction() {
    final endpoint = sharedCatalogEndpoint(
      qaOptedIn: const bool.fromEnvironment('ENABLE_SHARED_RAG_RETRIEVAL'),
      publicExamplesOptedIn:
          const bool.fromEnvironment('ENABLE_SHARED_RAG_PUBLIC_EXAMPLES'),
      web: kIsWeb,
      platform: defaultTargetPlatform,
      origin: Uri.base,
    );
    if (endpoint == null) return null;
    final scope = UserScope.instance;
    return SharedCatalogLookupService._((body) async {
      final lease = scope.capture();
      final client = SupabaseService.instance.client;
      final session = client.auth.currentSession;
      if (lease.owner == null ||
          session == null ||
          session.isExpired ||
          session.user.id != lease.owner) {
        throw const SharedCatalogLookupException();
      }
      lease.validate(writing: true);
      final response = await client.functions.invoke(
          endpoint,
          headers: {'Authorization': 'Bearer ${session.accessToken}'},
          body: body);
      if (!lease.isCurrent || response.status != 200) {
        throw const SharedCatalogLookupException();
      }
      return response.data;
    }, scope, publicExamples: endpoint == 'shared-catalog-public-examples');
  }

  Future<Object?> _invoke(Map<String, Object?> body) async {
    final lease = _scope.capture();
    if (lease.owner == null || !lease.isCurrent) {
      throw const SharedCatalogLookupException();
    }
    try {
      final raw = await _transport(body).timeout(const Duration(seconds: 15));
      if (!lease.isCurrent) throw const SharedCatalogLookupException();
      final map = _object(raw);
      if (!_exact(map, {'output'})) throw const SharedCatalogLookupException();
      return map!['output'];
    } catch (_) {
      throw const SharedCatalogLookupException();
    }
  }

  Future<bool> isAvailable() async {
    try {
      final map = _object(await _invoke({'operation': 'availability'}));
      return _exact(map, {'available'}) && map!['available'] == true;
    } catch (_) {
      return false;
    }
  }

  bool _publicCitationValid(SharedCatalogCitation citation) {
    if (!publicExamples) return true;
    const sourceRevision =
        'c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5';
    const release =
        '4800220c8f0d293bab804ebc02eca3f77ac40c5c288226298c813950690dc7fb';
    return citation.namespace == 'studydeck.catalog.v1.ielts_open' &&
        citation.locator == 'example' &&
        citation.reference.sourceId == 'word_atlas_cc_by_4' &&
        citation.reference.sourceRevision == sourceRevision &&
        citation.sourceUrl.toString() ==
            'https://github.com/designfuchen/word-atlas' &&
        citation.licenseId == 'CC-BY-4.0' &&
        citation.licenseUrl.toString() ==
            'https://creativecommons.org/licenses/by/4.0/' &&
        citation.attribution ==
            'Word Atlas contributors — CC BY 4.0; English example unchanged.' &&
        sha256.convert(utf8.encode(jsonEncode([
          'studydeck.shared.vocabulary.extract.v1',
          citation.namespace,
          citation.courseId,
          citation.lessonId,
          citation.vocabularyId,
          citation.reference.sourceId,
          sourceRevision,
          release,
          citation.title,
          citation.locator,
          citation.excerpt,
        ]))).toString() == citation.reference.payloadSha256;
  }

  Future<SharedCatalogLookupReply> lookup(String query) async {
    final text = query.trim();
    if (text.isEmpty || text.length > 300) {
      throw const SharedCatalogLookupException();
    }
    final result = SharedCatalogLookupReply.read(
        await _invoke({'operation': 'lookup', 'query': text}));
    if (result == null || !result.citations.every(_publicCitationValid)) {
      throw const SharedCatalogLookupException();
    }
    return result;
  }

  Future<SharedCatalogCitation?> openCitation(
      SharedCatalogCitationRef reference) async {
    final map = _object(await _invoke({
      'operation': 'open_citation',
      'reference': reference.toJson(),
    }));
    if (!_exact(map, {'citation'})) throw const SharedCatalogLookupException();
    final raw = map!['citation'];
    if (raw == null) return null;
    final citation = SharedCatalogCitation.read(raw);
    if (citation == null || !citation.reference.sameAs(reference) ||
        !_publicCitationValid(citation)) {
      throw const SharedCatalogLookupException();
    }
    return citation;
  }
}
