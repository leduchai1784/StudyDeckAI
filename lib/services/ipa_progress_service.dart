import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/storage/user_scope.dart';
import '../core/storage/user_scoped_storage.dart';
import '../features/skills/listening/models/ipa_practice_attempt.dart';
import 'listening_service.dart';
import 'skill_evidence_service.dart';

enum IpaSyncStatus { saved, pending, syncing, unavailable, error, conflict }

class IpaRemoteRecord {
  const IpaRemoteRecord(this.attempt, this.revision, this.operationId);
  final IpaPracticeAttempt attempt;
  final int revision;
  final String operationId;

  factory IpaRemoteRecord.fromJson(Map<String, dynamic> json) {
    final revision = json['revision'] as int;
    if (revision < 1) {
      throw const FormatException('Invalid IPA acknowledgement');
    }
    return IpaRemoteRecord(
        IpaPracticeAttempt.fromJson(
            Map<String, dynamic>.from(json['state'] as Map)),
        revision,
        json['operation_id'] as String);
  }
}

abstract interface class IpaProgressRemote {
  Future<List<IpaRemoteRecord>> fetch(
      {String? attemptId, String? categoryId, int offset = 0});
  Future<IpaRemoteRecord> save(IpaPracticeAttempt attempt,
      {required int expectedRevision, required String operationId});
}

class SupabaseIpaProgressRemote implements IpaProgressRemote {
  SupabaseIpaProgressRemote(this.client, this.lease);
  final SupabaseClient client;
  final UserLease lease;

  void _validate() {
    lease.validate(writing: true);
    if (client.auth.currentUser?.id != lease.owner ||
        client.auth.currentSession?.isExpired != false) {
      throw const UserScopeException();
    }
  }

  @override
  Future<List<IpaRemoteRecord>> fetch(
      {String? attemptId, String? categoryId, int offset = 0}) async {
    _validate();
    if (attemptId == null && categoryId == null) {
      final result = await client
          .rpc('get_ipa_practice_overview')
          .timeout(const Duration(seconds: 12));
      _validate();
      return (result as List)
          .map((r) =>
              IpaRemoteRecord.fromJson(Map<String, dynamic>.from(r as Map)))
          .toList();
    }
    var query = client
        .from('ipa_practice_attempts')
        .select('state,revision,operation_id')
        .eq('user_id', lease.owner!);
    if (attemptId != null) query = query.eq('id', attemptId);
    if (categoryId != null) query = query.eq('category_id', categoryId);
    final rows = await query
        .order('created_at', ascending: false)
        .order('id', ascending: false)
        .range(offset, offset + 19)
        .timeout(const Duration(seconds: 12));
    _validate();
    return rows.map(IpaRemoteRecord.fromJson).toList();
  }

  @override
  Future<IpaRemoteRecord> save(IpaPracticeAttempt attempt,
      {required int expectedRevision, required String operationId}) async {
    _validate();
    final result = await client.rpc('save_ipa_practice_attempt', params: {
      'p_attempt_id': attempt.id,
      'p_state': attempt.toJson(),
      'p_expected_revision': expectedRevision,
      'p_operation_id': operationId,
    }).timeout(const Duration(seconds: 12));
    _validate();
    return IpaRemoteRecord.fromJson(Map<String, dynamic>.from(result as Map));
  }
}

class _Entry {
  _Entry(this.attempt, this.revision, this.operationId, this.pending,
      {this.conflict = false});
  IpaPracticeAttempt attempt;
  int revision;
  String operationId;
  bool pending, conflict;
  Map<String, Object?> toJson() => {
        'state': attempt.toJson(),
        'revision': revision,
        'operation_id': operationId,
        'pending': pending,
        'conflict': conflict,
      };
}

/// Per-session identity, local-first persistence and optimistic Cloud revisions.
/// Pending data is never reported as synced or overwritten by another device.
class IpaProgressService extends ChangeNotifier {
  IpaProgressService({UserScope? scope, IpaProgressRemote? remote})
      : _storage = UserScopedStorage(scope: scope) {
    _remote = remote ??
        SupabaseIpaProgressRemote(
            ListeningService.effective.client, _storage.lease);
  }

  final UserScopedStorage _storage;
  late final IpaProgressRemote _remote;
  final Map<String, _Entry> _entries = {};
  IpaSyncStatus _status = IpaSyncStatus.pending;
  Future<void>? _syncing;
  bool _disposed = false;
  String? localError;
  UserLease get lease => _storage.lease;
  bool get canSave => lease.owner != null && lease.isCurrent;
  IpaSyncStatus get status => _status;
  List<IpaPracticeAttempt> get attempts =>
      !lease.isCurrent ? [] : _entries.values.map((e) => e.attempt).toList()
        ..sort((a, b) => b.startedAt.compareTo(a.startedAt));

  /// Read-only accuracy of the original completed audio-discrimination
  /// attempts already stored on this device. No catalog fetch or sync.
  /// Conflict forks preserve startedAt: an ambiguous group is not counted.
  PracticeEvidence get localPracticeEvidence {
    if (!lease.isCurrent || lease.owner == null) {
      return const PracticeEvidence();
    }
    if (localError != null) return const PracticeEvidence(unavailable: true);
    final groups = <(String, DateTime), List<_Entry>>{};
    for (final entry in _entries.values) {
      final attempt = entry.attempt;
      if (attempt.parentId != null) continue;
      final key = (attempt.categoryId, attempt.startedAt.toUtc());
      groups.putIfAbsent(key, () => []).add(entry);
    }
    final scores = <IpaPracticeAttempt>[];
    for (final group in groups.values) {
      // A local fork and its remote counterpart share original identity. We
      // cannot know which is canonical, so suppress both rather than rank one.
      if (group.length != 1 || group.single.conflict) continue;
      final attempt = group.single.attempt;
      if (!attempt.completed ||
          attempt.completedAt!.isBefore(attempt.startedAt)) {
        continue;
      }
      scores.add(attempt);
    }
    scores.sort((a, b) {
      final date = b.completedAt!.compareTo(a.completedAt!);
      return date != 0 ? date : b.id.compareTo(a.id);
    });
    if (scores.isEmpty) return const PracticeEvidence();
    final latest = scores.first;
    return PracticeEvidence(
        correct: latest.answers.entries
            .where((entry) => entry.value == latest.targetWords[entry.key])
            .length,
        total: latest.questionIds.length,
        count: scores.length);
  }

  IpaPracticeAttempt? attempt(String id) =>
      lease.isCurrent ? _entries[id]?.attempt : null;
  IpaSyncStatus statusFor(String id) {
    final e = _entries[id];
    if (e?.conflict == true) return IpaSyncStatus.conflict;
    if (e?.pending == false) return IpaSyncStatus.saved;
    return _status == IpaSyncStatus.saved ? IpaSyncStatus.pending : _status;
  }

  String message([String? id]) {
    if (!canSave) return 'Đăng nhập để lưu tiến độ IPA.';
    if (localError != null) return localError!;
    if (_entries.isEmpty) {
      return _status == IpaSyncStatus.unavailable
          ? 'Đồng bộ IPA chưa được bật'
          : _status == IpaSyncStatus.error
              ? 'Chưa tải được tiến độ tài khoản · Bạn có thể thử lại'
              : 'Tiến độ từng câu sẽ được lưu khi bạn bắt đầu luyện';
    }
    return switch (id == null ? _status : statusFor(id)) {
      IpaSyncStatus.saved => 'Đã đồng bộ với tài khoản',
      IpaSyncStatus.pending => 'Đã lưu trên máy · Chờ đồng bộ',
      IpaSyncStatus.syncing => 'Đã lưu trên máy · Đang đồng bộ',
      IpaSyncStatus.unavailable =>
        'Đã lưu trên máy · Đồng bộ IPA chưa được bật',
      IpaSyncStatus.error => 'Đã lưu trên máy · Chưa đồng bộ, hãy thử lại',
      IpaSyncStatus.conflict => 'Lượt này có thay đổi trên thiết bị khác',
    };
  }

  void _notify() {
    if (!_disposed && lease.isCurrent) notifyListeners();
  }

  Future<void> _persist() => _storage.run(() async {
        final prefs = await _storage.open();
        await prefs.setString(
            'ipa_practice_v1',
            jsonEncode({
              'version': 1,
              'attempts': _entries.values.map((e) => e.toJson()).toList(),
            }));
      });

  Future<void> load({bool synchronize = true}) async {
    if (!canSave) return;
    try {
      await _storage.run(() async {
        final raw = (await _storage.open()).getString('ipa_practice_v1');
        if (raw == null) return;
        final data = jsonDecode(raw) as Map;
        if (data['version'] != 1) {
          throw const FormatException('Invalid IPA cache');
        }
        for (final item in data['attempts'] as List) {
          final e = item as Map;
          final state = IpaPracticeAttempt.fromJson(
              Map<String, dynamic>.from(e['state'] as Map));
          _entries[state.id] = _Entry(state, e['revision'] as int,
              e['operation_id'] as String, e['pending'] as bool,
              conflict: e['conflict'] == true);
        }
      });
    } catch (_) {
      // Preserve the original cache; do not replace corrupt private history.
      _entries.clear();
      localError =
          'Không đọc được tiến độ trên máy. Dữ liệu cũ được giữ nguyên.';
      _notify();
      return;
    }
    if (synchronize) {
      await refresh();
    }
  }

  Future<void> refresh() async {
    if (!canSave || localError != null) return;
    try {
      final remote = await _remote.fetch();
      lease.validate(writing: true);
      _merge(remote);
      _status = _entries.values.any((e) => e.conflict)
          ? IpaSyncStatus.conflict
          : IpaSyncStatus.saved;
      await _persist();
      _notify();
      await sync();
    } catch (error) {
      _setRemoteError(error);
    }
  }

  void _merge(List<IpaRemoteRecord> remote) {
    for (final row in remote) {
      final local = _entries[row.attempt.id];
      if (local == null ||
          !local.pending ||
          (local.operationId == row.operationId &&
              _same(local.attempt, row.attempt))) {
        _entries[row.attempt.id] =
            _Entry(row.attempt, row.revision, row.operationId, false);
      } else if (local.revision != row.revision) {
        local.conflict = true;
      }
    }
  }

  Future<bool> loadHistory(String categoryId, {int offset = 0}) async {
    if (!canSave || localError != null) return false;
    try {
      final rows = await _remote.fetch(categoryId: categoryId, offset: offset);
      lease.validate(writing: true);
      _merge(rows);
      await _persist();
      _notify();
      return rows.length == 20;
    } catch (error) {
      _setRemoteError(error);
      return false;
    }
  }

  Future<void> save(IpaPracticeAttempt attempt) async {
    lease.validate(writing: true);
    if (localError != null) throw StateError('IPA cache is unavailable');
    final old = _entries[attempt.id];
    final entry = _Entry(attempt, old?.revision ?? 0, newIpaPracticeId(), true,
        conflict: old?.conflict ?? false);
    _entries[attempt.id] = entry;
    try {
      await _persist();
    } catch (_) {
      if (identical(_entries[attempt.id], entry)) {
        if (old == null) {
          _entries.remove(attempt.id);
        } else {
          _entries[attempt.id] = old;
        }
      }
      rethrow;
    }
    _status = entry.conflict ? IpaSyncStatus.conflict : IpaSyncStatus.pending;
    _notify();
    unawaited(sync());
  }

  Future<void> sync() {
    if (!canSave || _disposed || localError != null) return Future.value();
    if (_syncing != null) return _syncing!;
    final completer = Completer<void>();
    final future = completer.future;
    _syncing = future;
    unawaited(() async {
      try {
        while (!_disposed && canSave) {
          final pending =
              _entries.values.where((e) => e.pending && !e.conflict);
          if (pending.isEmpty) break;
          final entry = pending.first;
          final state = entry.attempt;
          final operationId = entry.operationId;
          final expectedRevision = entry.revision;
          _status = IpaSyncStatus.syncing;
          _notify();
          try {
            final ack = await _remote.save(state,
                expectedRevision: expectedRevision, operationId: operationId);
            lease.validate(writing: true);
            if (ack.attempt.id != state.id ||
                ack.operationId != operationId ||
                ack.revision != expectedRevision + 1 ||
                !_same(ack.attempt, state)) {
              throw const FormatException('Invalid IPA acknowledgement');
            }
            final latest = _entries[state.id]!;
            latest.revision = ack.revision;
            if (latest.operationId == operationId) latest.pending = false;
            await _persist();
          } catch (error) {
            if (canSave &&
                error is PostgrestException &&
                error.code == '40001') {
              _entries[state.id]?.conflict = true;
              await _persist();
            }
            _setRemoteError(error);
            break;
          }
        }
        if (_entries.values.every((e) => !e.pending)) {
          _status = IpaSyncStatus.saved;
        }
        _notify();
      } catch (error) {
        _setRemoteError(error);
      } finally {
        _syncing = null;
        completer.complete();
      }
    }());
    return future;
  }

  void _setRemoteError(Object error) {
    if (!canSave) return;
    _status = error is PostgrestException && error.code == '40001'
        ? IpaSyncStatus.conflict
        : error is PostgrestException &&
                const ['42P01', '42883', 'PGRST202', 'PGRST205']
                    .contains(error.code)
            ? IpaSyncStatus.unavailable
            : IpaSyncStatus.error;
    _notify();
  }

  bool _same(IpaPracticeAttempt a, IpaPracticeAttempt b) =>
      a.id == b.id &&
      a.categoryId == b.categoryId &&
      a.parentId == b.parentId &&
      a.cursor == b.cursor &&
      a.startedAt == b.startedAt &&
      a.completedAt == b.completedAt &&
      listEquals(a.questionIds, b.questionIds) &&
      mapEquals(a.answers, b.answers) &&
      mapEquals(a.targetWords, b.targetWords);

  /// Keep both versions: a local fork is a new practice attempt, never an overwrite.
  Future<String> resolveConflict(String id, {required bool useRemote}) async {
    final local = _entries[id];
    if (local == null || !local.conflict) return id;
    final rows = await _remote.fetch(attemptId: id);
    lease.validate(writing: true);
    final row = rows.where((r) => r.attempt.id == id).firstOrNull;
    if (row == null) throw StateError('Remote IPA attempt unavailable');
    final fork = useRemote ? null : local.attempt.fork();
    final previous = Map<String, _Entry>.from(_entries);
    _entries[id] = _Entry(row.attempt, row.revision, row.operationId, false);
    if (fork != null) {
      _entries[fork.id] = _Entry(fork, 0, newIpaPracticeId(), true);
    }
    try {
      await _persist();
    } catch (_) {
      _entries
        ..clear()
        ..addAll(previous);
      rethrow;
    }
    _notify();
    unawaited(sync());
    return fork?.id ?? id;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
