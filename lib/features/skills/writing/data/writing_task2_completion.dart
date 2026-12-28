import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../../../core/storage/user_scope.dart';
import '../../../../core/storage/user_scoped_storage.dart';
import '../models/writing_model.dart';
import 'writing_catalog_repository.dart';

/// Separate local, explicitly confirmed practice evidence. No essay, word
/// count, feedback, assessment grade, or official IELTS result is persisted.
const _receiptKey = 'writing.cloud_task2_completion.v1';
const _origin = 'cloud_task2_local_completion_v1';
final _digest = RegExp(r'^[a-f0-9]{64}$');
final _letter = RegExp(r'[A-Za-zÀ-ÖØ-öø-ÿĀ-žẠ-ỹ]');

/// Approximate practice count: a whitespace-delimited token must contain a
/// letter. A list of punctuation or digits cannot satisfy a word target.
/// This is not an IELTS assessment or the provider's rubric word count.
int countCloudTask2PracticeWords(String text) =>
    text.split(RegExp(r'\s+')).where(_letter.hasMatch).length;

/// Exact stable model of a text Task 2 prompt. A digest alone does not prove
/// publication; the repository must also match the ready Cloud catalogue.
String? writingTask2PromptFingerprint(WritingPrompt prompt) {
  if (prompt.taskType != WritingTaskType.task2 ||
      prompt.originalChart != null ||
      prompt.imageUrl?.trim().isNotEmpty == true ||
      prompt.id.isEmpty ||
      prompt.id.trim() != prompt.id ||
      prompt.id.length > 160 ||
      prompt.promptText.trim().isEmpty ||
      prompt.minWords < 250) {
    return null;
  }
  return sha256.convert(utf8.encode(jsonEncode({
    'schema': 'studydeck.cloud-writing-task2-prompt.v1',
    'prompt': prompt.toJson(),
  }))).toString();
}

/// No fresh verifiable publication; a local review can continue but a
/// current source completion cannot be claimed or persisted.
class WritingTask2SourceUnavailable implements Exception {
  const WritingTask2SourceUnavailable();
}

class WritingTask2CompletionReceipt {
  final String promptId;
  final String contentFingerprint;
  final DateTime confirmedAt;

  const WritingTask2CompletionReceipt._(
      this.promptId, this.contentFingerprint, this.confirmedAt);

  Map<String, Object> _toJson() => {
        'origin': _origin,
        'promptId': promptId,
        'contentFingerprint': contentFingerprint,
        'confirmedAt': confirmedAt.toIso8601String(),
      };
}

/// The published Cloud resolver is the authority for current prompt identity.
/// Storage is strictly local to the exact active owner/generation; guests
/// may read the catalogue but do not write a completion receipt.
class WritingTask2CompletionRepository {
  final UserLease lease;
  final WritingCatalogRepository _catalogue;
  final DateTime Function() _clock;

  WritingTask2CompletionRepository({
    required this.lease,
    WritingCatalogRepository? catalogue,
    DateTime Function()? clock,
  }) : _catalogue = catalogue ?? WritingCatalogRepository.instance,
       _clock = clock ?? DateTime.now;

  UserScopedStorage _storage({bool writing = false}) {
    lease.validate(writing: writing);
    final storage = UserScopedStorage(scope: lease.scope);
    if (storage.lease.owner != lease.owner ||
        storage.lease.generation != lease.generation) {
      throw const UserScopeException();
    }
    return storage;
  }

  /// Returns only the currently loaded, ready reference-study text prompts.
  /// Offline/invalid catalogue failures propagate rather than inventing zero.
  Future<Map<String, String>> currentCatalogueFingerprints(
      {bool refresh = false}) async {
    lease.validate();
    final prompts = await (refresh ? _catalogue.getFreshPrompts() : _catalogue.getPrompts());
    lease.validate();
    final result = <String, String>{};
    for (final prompt in prompts) {
      final fingerprint = writingTask2PromptFingerprint(prompt);
      if (fingerprint != null) result[prompt.id] = fingerprint;
    }
    return Map.unmodifiable(result);
  }

  Future<String?> verifiedFingerprint(WritingPrompt prompt,
      {bool refresh = false}) async {
    lease.validate();
    final fingerprint = writingTask2PromptFingerprint(prompt);
    if (fingerprint == null) return null;
    final available = await currentCatalogueFingerprints(refresh: refresh);
    lease.validate();
    return available[prompt.id] == fingerprint ? fingerprint : null;
  }

  static List<WritingTask2CompletionReceipt> _decode(String? raw) {
    if (raw == null) return [];
    try {
      final data = jsonDecode(raw);
      if (data is! List || data.length > 512) {
        throw const FormatException();
      }
      final ids = <String>{};
      final receipts = <WritingTask2CompletionReceipt>[];
      for (final item in data) {
        if (item is! Map<String, dynamic> ||
            item.length != 4 || item['origin'] != _origin) {
          throw const FormatException();
        }
        final id = item['promptId'];
        final fingerprint = item['contentFingerprint'];
        final rawTime = item['confirmedAt'];
        if (id is! String ||
            id.isEmpty ||
            id.trim() != id ||
            id.length > 160 ||
            fingerprint is! String ||
            !_digest.hasMatch(fingerprint) ||
            rawTime is! String ||
            !ids.add(jsonEncode([id, fingerprint]))) {
          throw const FormatException();
        }
        final time = DateTime.tryParse(rawTime);
        if (time == null || !time.isUtc || time.toIso8601String() != rawTime) {
          throw const FormatException();
        }
        receipts.add(WritingTask2CompletionReceipt._(id, fingerprint, time));
      }
      return receipts;
    } catch (_) {
      throw const FormatException('Invalid Writing Task 2 completion receipts.');
    }
  }

  Future<List<WritingTask2CompletionReceipt>> read() async {
    lease.validate();
    if (lease.owner == null) return const [];
    final storage = _storage();
    return storage.run(() async {
      final prefs = await storage.open();
      return List<WritingTask2CompletionReceipt>.unmodifiable(
          _decode(prefs.getString(_receiptKey)));
    });
  }

  /// The UI must obtain explicit learner confirmation for this exact draft.
  /// The draft is inspected only for the word target and never stored here.
  Future<WritingTask2CompletionReceipt> confirm(
      WritingPrompt prompt, {required String essay}) async {
    lease.validate(writing: true);
    if (countCloudTask2PracticeWords(essay) < prompt.minWords) {
      throw ArgumentError('Task 2 practice word target not reached.');
    }
    final String? fingerprint;
    try {
      fingerprint = await verifiedFingerprint(prompt, refresh: true);
    } on UserScopeException {
      rethrow;
    } catch (_) {
      lease.validate(writing: true);
      throw const WritingTask2SourceUnavailable();
    }
    lease.validate(writing: true);
    final String verified = fingerprint ??
        (throw const WritingTask2SourceUnavailable());
    final storage = _storage(writing: true);
    return storage.run(() async {
      lease.validate(writing: true);
      final prefs = await storage.open();
      final receipts = _decode(prefs.getString(_receiptKey));
      for (final receipt in receipts) {
        if (receipt.promptId == prompt.id &&
            receipt.contentFingerprint == verified) {
          return receipt;
        }
      }
      if (receipts.length >= 512) {
        throw StateError('Writing Task 2 completion storage is full.');
      }
      final receipt = WritingTask2CompletionReceipt._(
          prompt.id, verified, _clock().toUtc());
      await prefs.setString(_receiptKey, jsonEncode([
        for (final existing in receipts) existing._toJson(),
        receipt._toJson(),
      ]));
      lease.validate(writing: true);
      return receipt;
    });
  }
}
