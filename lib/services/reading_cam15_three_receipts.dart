import 'dart:convert';

import '../core/storage/user_scope.dart';
import '../core/storage/user_scoped_storage.dart';
import '../features/skills/reading/models/reading_cam15_three_pin.dart';

/// Device-local acknowledgement only. The server supplies no completion time.
class Cam15ThreeReceipt {
  const Cam15ThreeReceipt._(
    this.attemptId,
    this.correct,
    this.answered,
    this.receivedAt,
  );
  final String attemptId;
  final int correct;
  final int answered;
  final DateTime receivedAt;
  static const origin = 'server_exact_cam15_3_pending_v1';
  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  );

  factory Cam15ThreeReceipt.fromSubmit(
    String attemptId,
    int answered,
    Map outcome,
    DateTime receivedAt,
  ) {
    final score = outcome['score'];
    if (!ReadingCam15ThreePin.exactFields(outcome, {
          'result_id',
          'release_sha',
          'score_origin',
          'total_questions',
          'band_score',
          'score',
        }) ||
        !_uuid.hasMatch(attemptId) ||
        outcome['result_id'] != attemptId ||
        outcome['release_sha'] != ReadingCam15ThreePin.releaseSha ||
        outcome['score_origin'] != origin ||
        outcome['total_questions'] is! int ||
        outcome['total_questions'] != 40 ||
        outcome['band_score'] != null ||
        score is! int ||
        score < 0 ||
        score > answered ||
        answered > 40) {
      throw const FormatException('Invalid candidate receipt');
    }
    return Cam15ThreeReceipt._(attemptId, score, answered, receivedAt.toUtc());
  }

  Map<String, Object?> toJson() => {
        'testId': ReadingCam15ThreePin.testId,
        'answered': answered,
        'receivedAt': receivedAt.toIso8601String(),
        'result': {
          'result_id': attemptId,
          'release_sha': ReadingCam15ThreePin.releaseSha,
          'score_origin': origin,
          'total_questions': 40,
          'score': correct,
          'band_score': null,
        },
      };

  factory Cam15ThreeReceipt.fromJson(Object? row) {
    const invalid = FormatException('Invalid candidate history');
    if (row is! Map ||
        row.length != 4 ||
        row['testId'] != ReadingCam15ThreePin.testId ||
        row['answered'] is! int ||
        row['receivedAt'] is! String ||
        row['result'] is! Map) {
      throw invalid;
    }
    final timestamp = DateTime.tryParse(row['receivedAt'] as String);
    final result = row['result'] as Map;
    final id = result['result_id'];
    if (timestamp == null ||
        !timestamp.isUtc ||
        timestamp.toIso8601String() != row['receivedAt'] ||
        id is! String) {
      throw invalid;
    }
    return Cam15ThreeReceipt.fromSubmit(
      id,
      row['answered'] as int,
      result,
      timestamp,
    );
  }
}

class Cam15ThreeReceipts {
  Cam15ThreeReceipts({UserScope? scope})
      : _storage = UserScopedStorage(scope: scope);
  final UserScopedStorage _storage;
  static const key = 'reading-cam-15-3-pending-receipts:v1';

  static List<Cam15ThreeReceipt> _decode(String? raw) {
    if (raw == null) return [];
    final data = jsonDecode(raw);
    if (data is! List) throw const FormatException('Invalid candidate history');
    final rows = data.map(Cam15ThreeReceipt.fromJson).toList();
    if (rows.map((row) => row.attemptId).toSet().length != rows.length) {
      throw const FormatException('Duplicate candidate attempt');
    }
    return rows;
  }

  Future<List<Cam15ThreeReceipt>> read() async {
    if (_storage.lease.owner == null) return const [];
    return _storage.run(() async {
      final rows = _decode((await _storage.open()).getString(key));
      rows.sort((a, b) {
        final time = b.receivedAt.compareTo(a.receivedAt);
        return time == 0 ? a.attemptId.compareTo(b.attemptId) : time;
      });
      return rows;
    });
  }

  // Keep every attempt ID so even old replays preserve the first acknowledgement.
  Future<void> record(Cam15ThreeReceipt receipt) async {
    _storage.lease.validate(writing: true);
    await _storage.run(() async {
      final prefs = await _storage.open();
      final rows = _decode(prefs.getString(key));
      for (final row in rows) {
        if (row.attemptId != receipt.attemptId) continue;
        if (row.correct != receipt.correct ||
            row.answered != receipt.answered) {
          throw const FormatException('Conflicting candidate receipt');
        }
        return;
      }
      rows.add(receipt);
      await prefs.setString(key, jsonEncode(rows));
    });
  }
}
