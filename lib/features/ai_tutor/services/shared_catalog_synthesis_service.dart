import 'package:flutter/foundation.dart';

import '../../../core/network/supabase_service.dart';
import '../../../core/storage/user_scope.dart';
import 'shared_catalog_lookup_service.dart';

const sharedSynthesisPolicy = 'shared-deepseek-v2';
const sharedSynthesisModel = 'deepseek-flash';
const sharedSynthesisDocumentedVersion = 'DeepSeek-V4.1-Flash-1214';
const sharedSynthesisQuery = 'example of multiply';
const sharedSynthesisRevision = 'c892cccac179b3812693282b84f9f0c4653b224f302a111cd2f980e091c91ca5';
const sharedSynthesisExcerptSha = '0f7ce1f1633fcc16410814a78ea13e9e00455e0f3fe89b7404a59818ece2c1ad';
const _answerPrefix = 'Trích nguyên văn học liệu được chọn:\n\nVí dụ: ';
final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');

Map<String, Object?>? _exact(Object? raw, Set<String> keys) {
  if (raw is! Map ||
      raw.length != keys.length ||
      !keys.every(raw.containsKey)) {
    return null;
  }
  return Map<String, Object?>.from(raw);
}

class SharedSynthesisReply {
  const SharedSynthesisReply._(this.citation);

  final SharedCatalogCitation? citation;

  static SharedSynthesisReply? read(Object? raw) {
    final absent = _exact(raw, {'grounding', 'text', 'citations'});
    if (absent != null &&
        absent['grounding'] == 'insufficient_evidence' &&
        absent['text'] is String &&
        (absent['citations'] is List) &&
        (absent['citations']! as List).isEmpty) {
      return const SharedSynthesisReply._(null);
    }
    final result = _exact(raw,
        {'grounding', 'answerKind', 'requestedModel', 'reportedModel', 'documentedServedVersion', 'text', 'citations'});
    if (result == null ||
        result['grounding'] != 'reference_used' ||
        result['answerKind'] != 'model_selected_extract_v2' ||
        result['requestedModel'] != sharedSynthesisModel ||
        result['reportedModel'] != sharedSynthesisModel ||
        result['documentedServedVersion'] != sharedSynthesisDocumentedVersion ||
        result['citations'] is! List ||
        (result['citations']! as List).length != 1) {
      return null;
    }
    final citation =
        SharedCatalogCitation.read((result['citations']! as List).single);
    if (citation == null ||
        citation.reference.sourceId != 'word_atlas_cc_by_4' ||
        citation.reference.sourceRevision != sharedSynthesisRevision ||
        citation.reference.excerptSha256 != sharedSynthesisExcerptSha ||
        citation.locator != 'example' ||
        result['text'] != '$_answerPrefix${citation.excerpt}') {
      return null;
    }
    return SharedSynthesisReply._(citation);
  }
}

class SharedSynthesisTicket {
  const SharedSynthesisTicket._(this.id, this.expiresAtMs, this._lease);
  final UserLease _lease;
  final String id;
  final int expiresAtMs;
}

bool sharedSynthesisRouteEnabled({
  required bool synthesisOptIn,
  required bool retrievalOptIn,
  required bool web,
  required Uri origin,
}) => synthesisOptIn && retrievalOptIn && web &&
    origin.scheme == 'https' &&
    origin.host == 'studydeck-ai-omega.vercel.app' && origin.port == 443;

/// Separate ephemeral pilot. No history or ordinary Tutor gateway routing.
class SharedCatalogSynthesisService {
  SharedCatalogSynthesisService.forTesting(this._transport, this._scope);
  final SharedCatalogLookupTransport _transport;
  final UserScope _scope;

  static SharedCatalogSynthesisService? maybeProduction() {
    if (!sharedSynthesisRouteEnabled(
      synthesisOptIn: const bool.fromEnvironment('ENABLE_SHARED_RAG_SYNTHESIS'),
      retrievalOptIn: const bool.fromEnvironment('ENABLE_SHARED_RAG_RETRIEVAL'),
      web: kIsWeb,
      origin: Uri.base,
    )) {
      return null;
    }
    final scope = UserScope.instance;
    return SharedCatalogSynthesisService.forTesting((body) async {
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
          'shared-catalog-synthesis',
          headers: {'Authorization': 'Bearer ${session.accessToken}'},
          body: body);
      if (!lease.isCurrent || response.status != 200) {
        throw const SharedCatalogLookupException();
      }
      return response.data;
    }, scope);
  }

  Future<Object?> _invoke(Map<String, Object?> body) async {
    final lease = _scope.capture();
    lease.validate(writing: true);
    final raw = await _transport(body).timeout(const Duration(seconds: 20));
    if (!lease.isCurrent) throw const SharedCatalogLookupException();
    final envelope = _exact(raw, {'output'});
    if (envelope == null) throw const SharedCatalogLookupException();
    return envelope['output'];
  }

  Future<bool> isAvailable() async {
    try {
      final output =
          _exact(await _invoke({'operation': 'availability'}), {'available'});
      return output?['available'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> consentStatus() => _consent('consent_status');
  Future<bool> acceptConsent() => _consent('accept_consent');
  Future<bool> revokeConsent() => _consent('revoke_consent');

  Future<bool> _consent(String operation) async {
    final output = _exact(
        await _invoke({
          'operation': operation,
          if (operation != 'consent_status') 'policyVersion': sharedSynthesisPolicy,
        }),
        {'consented', 'policyVersion'});
    if (output == null ||
        output['policyVersion'] != sharedSynthesisPolicy ||
        output['consented'] is! bool) {
      throw const SharedCatalogLookupException();
    }
    return output['consented']! as bool;
  }

  Future<SharedSynthesisTicket> prepare() async {
    final lease = _scope.capture();
    final result = _exact(
        await _invoke({'operation': 'prepare'}), {'invocationId', 'expiresAtMs'});
    final expires = result?['expiresAtMs'];
    final id = result?['invocationId'];
    if (id is! String ||
        !_uuid.hasMatch(id) ||
        expires is! int ||
        expires <= DateTime.now().millisecondsSinceEpoch) {
      throw const SharedCatalogLookupException();
    }
    lease.validate(writing: true);
    return SharedSynthesisTicket._(id, expires, lease);
  }

  Future<SharedSynthesisReply> synthesize(SharedSynthesisTicket ticket) async {
    if (ticket._lease.scope != _scope || !ticket._lease.isCurrent ||
        ticket.expiresAtMs <= DateTime.now().millisecondsSinceEpoch) {
      throw const SharedCatalogLookupException();
    }
    final reply = SharedSynthesisReply.read(await _invoke({
      'operation': 'synthesize',
      'query': sharedSynthesisQuery,
      'invocationId': ticket.id,
    }));
    if (reply == null) throw const SharedCatalogLookupException();
    return reply;
  }
}


// The API callable ID is separate from the served version listed in provider
// documentation. A metadata listing is not proof of executed inference.
const sharedPreflightModel = 'deepseek-flash';
const sharedPreflightDocumentedVersion = 'DeepSeek-V4.1-Flash-1214';

enum SharedModelPreflightStatus { listed, notListed, unavailable }

bool sharedModelPreflightRouteEnabled({
  required bool modelPreflightOptIn,
  required bool retrievalOptIn,
  required bool web,
  required Uri origin,
}) => sharedSynthesisRouteEnabled(
      synthesisOptIn: modelPreflightOptIn,
      retrievalOptIn: retrievalOptIn,
      web: web,
      origin: origin,
    );

/// Read-only exact-model metadata check, with no question/source/consent payload.
/// Separate from synthesis and never invoked automatically on page load.
class SharedCatalogModelPreflightService {
  SharedCatalogModelPreflightService.forTesting(this._transport, this._scope);
  final SharedCatalogLookupTransport _transport;
  final UserScope _scope;

  static SharedCatalogModelPreflightService? maybeProduction() {
    if (!sharedModelPreflightRouteEnabled(
      modelPreflightOptIn: const bool.fromEnvironment('ENABLE_SHARED_RAG_MODEL_PREFLIGHT'),
      retrievalOptIn: const bool.fromEnvironment('ENABLE_SHARED_RAG_RETRIEVAL'),
      web: kIsWeb,
      origin: Uri.base,
    )) {
      return null;
    }
    final scope = UserScope.instance;
    return SharedCatalogModelPreflightService.forTesting((body) async {
      final lease = scope.capture();
      final client = SupabaseService.instance.client;
      final session = client.auth.currentSession;
      if (lease.owner == null || session == null || session.isExpired ||
          session.user.id != lease.owner) {
        throw const SharedCatalogLookupException();
      }
      lease.validate(writing: true);
      final response = await client.functions.invoke(
          'shared-catalog-synthesis',
          headers: {'Authorization': 'Bearer ${session.accessToken}'},
          body: body);
      if (!lease.isCurrent || response.status != 200) {
        throw const SharedCatalogLookupException();
      }
      return response.data;
    }, scope);
  }

  Future<SharedModelPreflightStatus> check() async {
    final lease = _scope.capture();
    if (lease.owner == null || !lease.isCurrent) {
      throw const SharedCatalogLookupException();
    }
    lease.validate(writing: true);
    final raw = await _transport({'operation': 'metadata_preflight'})
        .timeout(const Duration(seconds: 15));
    if (!lease.isCurrent) throw const SharedCatalogLookupException();
    final envelope = _exact(raw, {'output'});
    final output = _exact(envelope?['output'], {'model', 'documentedServedVersion', 'status'});
    if (output == null || output['model'] != sharedPreflightModel ||
        output['documentedServedVersion'] != sharedPreflightDocumentedVersion) {
      throw const SharedCatalogLookupException();
    }
    switch (output['status']) {
      case 'listed':
        return SharedModelPreflightStatus.listed;
      case 'not_listed':
        return SharedModelPreflightStatus.notListed;
      case 'unavailable':
        return SharedModelPreflightStatus.unavailable;
      default:
        throw const SharedCatalogLookupException();
    }
  }
}
