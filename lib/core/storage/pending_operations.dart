import 'dart:convert';

import 'user_scoped_storage.dart';

class PendingOperation {
  final String id;
  final String ownerId;
  final String entityType;
  final String entityId;
  final String operationType;
  final DateTime createdAt;
  final Map<String, dynamic> payload;
  final int attempts;
  String get idempotencyKey => '$ownerId:$id';

  PendingOperation._(this.id, this.ownerId, this.entityType, this.entityId,
      this.operationType, this.createdAt, this.payload, this.attempts);

  Map<String, dynamic> toJson() => {
        'id': id,
        'ownerId': ownerId,
        'entityType': entityType,
        'entityId': entityId,
        'operationType': operationType,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'payload': payload,
        'attempts': attempts,
      };

  factory PendingOperation._fromJson(Map<String, dynamic> json) =>
      PendingOperation._(
          json['id'] as String,
          json['ownerId'] as String,
          json['entityType'] as String,
          json['entityId'] as String,
          json['operationType'] as String,
          DateTime.parse(json['createdAt'] as String),
          Map<String, dynamic>.from(json['payload'] as Map),
          json['attempts'] as int);
}

/// Transport returns an exact server-confirmed idempotency receipt. There is
/// deliberately no production dispatcher until the backend supports this
/// contract. Local learning progress is durable local data, not claimed synced.
typedef OperationSender = Future<String> Function(PendingOperation operation);

class PendingOperations {
  final UserScopedStorage _storage = UserScopedStorage();
  static const _key = 'pending_operations:v1';
  static const maxAttempts = 3;
  bool _flushing = false;

  Future<List<PendingOperation>> pending() => _storage.run(() async {
        final raw = (await _storage.open()).getString(_key);
        if (raw == null) return [];
        late List<PendingOperation> list;
        try {
          list = (jsonDecode(raw) as List)
              .map((e) => PendingOperation._fromJson(
                  Map<String, dynamic>.from(e as Map)))
              .toList();
        } catch (_) {
          throw const FormatException('Invalid pending operations');
        }
        if (list.any(
            (op) => op.ownerId != _storage.lease.owner || op.attempts < 0)) {
          throw const FormatException('Invalid pending operation ownership');
        }
        return list;
      });

  Future<void> _save(List<PendingOperation> list) async {
    await (await _storage.open())
        .setString(_key, jsonEncode(list.map((e) => e.toJson()).toList()));
  }

  Future<void> enqueue(
          {required String id,
          required String entityType,
          required String entityId,
          required String operationType,
          required Map<String, dynamic> payload}) =>
      _storage.run(() async {
        _storage.lease.validate(writing: true);
        if ([id, entityType, entityId, operationType]
            .any((v) => v.trim().isEmpty)) {
          throw ArgumentError('Operation identifiers must not be empty');
        }
        final list = await pending();
        final existing = list.where((op) => op.id == id);
        if (existing.isNotEmpty) {
          final op = existing.single;
          if (op.entityId != entityId ||
              op.entityType != entityType ||
              op.operationType != operationType ||
              jsonEncode(op.payload) != jsonEncode(payload)) {
            throw StateError('Operation ID already belongs to another event');
          }
          return;
        }
        if (list.length >= 1000) {
          throw StateError('Pending operation storage is full');
        }
        list.add(PendingOperation._(
            id,
            _storage.lease.owner!,
            entityType,
            entityId,
            operationType,
            DateTime.now().toUtc(),
            jsonDecode(jsonEncode(payload)) as Map<String, dynamic>,
            0));
        await _save(list);
      });

  Future<void> flush(OperationSender sender) async {
    _storage.lease.validate(writing: true);
    if (_flushing) return;
    _flushing = true;
    try {
      // One bounded pass; no timer, recursion or infinite retry loop.
      for (final queued in await pending()) {
        if (queued.attempts >= maxAttempts) continue;
        final operation = await _storage.run(() async {
          final list = await pending();
          final index = list.indexWhere((op) => op.id == queued.id);
          if (index < 0) return null;
          final op = list[index];
          if (op.attempts >= maxAttempts) return null;
          final next = PendingOperation._(
              op.id,
              op.ownerId,
              op.entityType,
              op.entityId,
              op.operationType,
              op.createdAt,
              op.payload,
              op.attempts + 1);
          list[index] = next;
          await _save(list);
          return next;
        });
        if (operation == null) continue;
        _storage.lease.validate(writing: true);
        final receipt =
            await sender(operation).timeout(const Duration(seconds: 20));
        _storage.lease.validate(writing: true);
        if (receipt != operation.idempotencyKey) {
          throw StateError('Server did not confirm the operation');
        }
        await _storage.run(() async {
          final list = await pending();
          list.removeWhere((op) => op.id == operation.id);
          await _save(list);
        });
      }
    } finally {
      _flushing = false;
    }
  }
}
