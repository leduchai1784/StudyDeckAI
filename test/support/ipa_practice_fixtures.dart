import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:studydeck_ai/features/skills/listening/models/dictation_model.dart';
import 'package:studydeck_ai/features/skills/listening/models/ipa_practice_attempt.dart';
import 'package:studydeck_ai/services/ipa_progress_service.dart';

const pair = IpaMinimalPairCategory(
    id: 'pair',
    soundPairTitle: '/æ/ – /e/',
    wordPairLabel: 'bad / bed',
    description: 'Test-only synthetic pair',
    questions: [
      IpaQuestion(
          id: 'q1',
          wordA: 'bad',
          ipaA: '/bæd/',
          wordB: 'bed',
          ipaB: '/bed/',
          targetWord: 'bad'),
      IpaQuestion(
          id: 'q2',
          wordA: 'bad',
          ipaA: '/bæd/',
          wordB: 'bed',
          ipaB: '/bed/',
          targetWord: 'bed'),
    ]);

class FakeIpaRemote implements IpaProgressRemote {
  final rows = <String, IpaRemoteRecord>{};
  bool offline = false;
  Completer<void>? gate;
  @override
  Future<List<IpaRemoteRecord>> fetch(
      {String? attemptId, String? categoryId, int offset = 0}) async {
    if (offline) throw StateError('Offline fixture');
    final matches = rows.values
        .where((r) =>
            (attemptId == null || r.attempt.id == attemptId) &&
            (categoryId == null || r.attempt.categoryId == categoryId))
        .toList();
    return categoryId == null
        ? matches
        : matches.skip(offset).take(20).toList();
  }

  @override
  Future<IpaRemoteRecord> save(IpaPracticeAttempt attempt,
      {required int expectedRevision, required String operationId}) async {
    await gate?.future;
    if (offline) throw StateError('Offline fixture');
    final old = rows[attempt.id];
    if (old?.operationId == operationId) return old!;
    if ((old?.revision ?? 0) != expectedRevision) {
      throw const PostgrestException(message: 'Conflict', code: '40001');
    }
    final json = attempt.toJson();
    // PostgreSQL JSONB can reorder object keys without changing state.
    json['answers'] =
        Map.fromEntries(attempt.answers.entries.toList().reversed);
    final ack = IpaRemoteRecord(
        IpaPracticeAttempt.fromJson(Map<String, dynamic>.from(json)),
        expectedRevision + 1,
        operationId);
    rows[attempt.id] = ack;
    return ack;
  }
}
