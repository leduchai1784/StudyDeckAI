import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/storage/user_scope.dart';
import '../features/placement_test/domain/entry_check.dart';

enum EntryCheckSyncStatus {
  localOnly,
  pending,
  syncing,
  synced,
  unavailable,
  error,
  conflict
}

class EntryCheckRemoteRecord {
  const EntryCheckRemoteRecord({
    required this.state,
    required this.revision,
    required this.operationId,
    required this.updatedAt,
  });
  final EntryCheckState state;
  final int revision;
  final String operationId;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => {
        'state': state.toJson(),
        'revision': revision,
        'operation_id': operationId,
        'updated_at': updatedAt.toIso8601String(),
      };

  factory EntryCheckRemoteRecord.fromJson(Object? value) {
    if (value is! Map ||
        value['state'] is! Map ||
        value['revision'] is! int ||
        (value['revision'] as int) < 1 ||
        value['operation_id'] is! String ||
        !RegExp(r'^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$')
            .hasMatch(value['operation_id'] as String)) {
      throw const FormatException('Invalid entry-check acknowledgement');
    }
    final timestamp = DateTime.tryParse(value['updated_at']?.toString() ?? '');
    if (timestamp == null) {
      throw const FormatException('Invalid entry-check acknowledgement');
    }
    return EntryCheckRemoteRecord(
        state: EntryCheckState.fromJson(
            Map<String, dynamic>.from(value['state'] as Map)),
        revision: value['revision'] as int,
        operationId: value['operation_id'] as String,
        updatedAt: timestamp.toUtc());
  }
}

class EntryCheckSyncInfo {
  const EntryCheckSyncInfo(this.status,
      {this.revision = 0,
      this.updatedAt,
      this.remote,
      this.hasConflict = false});
  final EntryCheckSyncStatus status;
  final int revision;
  final DateTime? updatedAt;
  final EntryCheckRemoteRecord? remote;
  final bool hasConflict;

  String get message => switch (status) {
        EntryCheckSyncStatus.localOnly =>
          'Đã lưu trên thiết bị · Đồng bộ tài khoản chưa được bật.',
        EntryCheckSyncStatus.pending => 'Đã lưu trên thiết bị · Chờ đồng bộ.',
        EntryCheckSyncStatus.syncing => 'Đang đồng bộ với tài khoản…',
        EntryCheckSyncStatus.synced => 'Đã đồng bộ với tài khoản.',
        EntryCheckSyncStatus.unavailable =>
          'Đã lưu trên thiết bị · Dịch vụ đồng bộ chưa sẵn sàng.',
        EntryCheckSyncStatus.error =>
          'Đã lưu trên thiết bị · Chưa đồng bộ, bạn có thể thử lại.',
        EntryCheckSyncStatus.conflict =>
          'Có bản khác trên tài khoản. Chọn bản bạn muốn tiếp tục.',
      };
}

abstract interface class EntryCheckRemote {
  Future<EntryCheckRemoteRecord?> fetch();
  Future<EntryCheckRemoteRecord> save(EntryCheckState state,
      {required int expectedRevision, required String operationId});
}

class EntryCheckRemoteConflict implements Exception {
  const EntryCheckRemoteConflict();
}

class EntryCheckRemoteUnavailable implements Exception {
  const EntryCheckRemoteUnavailable();
}

/// Only authenticated RPCs; identity is never supplied in request data.
class SupabaseEntryCheckRemote implements EntryCheckRemote {
  SupabaseEntryCheckRemote(this._client, this._lease);
  final SupabaseClient _client;
  final UserLease _lease;

  void _validate() {
    _lease.validate(writing: true);
    if (_client.auth.currentUser?.id != _lease.owner ||
        _client.auth.currentSession?.isExpired != false) {
      throw const UserScopeException();
    }
  }

  Future<Object?> _rpc(String name, [Map<String, dynamic>? params]) async {
    _validate();
    try {
      final result = await _client
          .rpc(name, params: params ?? const {})
          .timeout(const Duration(seconds: 12));
      _validate();
      return result;
    } on PostgrestException catch (error) {
      _validate();
      if (error.code == 'PT409') throw const EntryCheckRemoteConflict();
      if (const {'PGRST202', '42883', '42P01'}.contains(error.code)) {
        throw const EntryCheckRemoteUnavailable();
      }
      rethrow;
    }
  }

  @override
  Future<EntryCheckRemoteRecord?> fetch() async {
    final value = await _rpc('get_entry_check_state');
    return value == null ? null : EntryCheckRemoteRecord.fromJson(value);
  }

  @override
  Future<EntryCheckRemoteRecord> save(EntryCheckState state,
          {required int expectedRevision, required String operationId}) async =>
      EntryCheckRemoteRecord.fromJson(await _rpc('save_entry_check_state', {
        'p_state': state.toJson(),
        'p_expected_revision': expectedRevision,
        'p_operation_id': operationId,
      }));
}
