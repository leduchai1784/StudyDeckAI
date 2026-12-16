import 'dart:convert';
import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/network/supabase_service.dart';
import '../core/storage/user_scope.dart';
import '../core/storage/user_scoped_storage.dart';
import '../features/placement_test/domain/entry_check.dart';
import 'entry_check_sync.dart';

/// A captured owner lease; create a fresh service after account changes.
/// Each read/modify/write shares the existing atomic private-storage transaction.
class EntryCheckService {
  static const storageKey = 'entry_check_v1';
  static const syncKey = 'entry_check_sync_v1';
  // Roll out only after the separately approved Cloud migration is verified.
  static const cloudSyncEnabled =
      bool.fromEnvironment('ENTRY_CHECK_CLOUD_SYNC', defaultValue: false);
  static final changes = ValueNotifier<int>(0);
  static final _syncing = <String, Future<EntryCheckSyncInfo>>{};
  final UserScopedStorage _storage;
  late final EntryCheckRemote? _remote;
  EntryCheckService(
      {UserScope? scope,
      UserScopedStorage? storage,
      EntryCheckRemote? remote,
      SupabaseClient? client})
      : assert(scope == null || storage == null),
        _storage = storage ?? UserScopedStorage(scope: scope) {
    _remote = remote ??
        (cloudSyncEnabled && identical(_storage.lease.scope, UserScope.instance)
            ? SupabaseEntryCheckRemote(
                client ?? SupabaseService.instance.client, _storage.lease)
            : null);
  }
  bool get canSynchronize => _remote != null;

  Future<EntryCheckState?> _read() async {
    final prefs = await _storage.open();
    if (!prefs.containsKey(storageKey)) return null;
    try {
      final value = jsonDecode(prefs.getString(storageKey)!);
      if (value is! Map<String, dynamic>) throw const FormatException();
      return EntryCheckState.fromJson(value);
    } catch (_) {
      _storage.lease.validate();
      throw const FormatException('Invalid entry-check state');
    }
  }

  Future<EntryCheckState?> load() => _storage.run(_read);

  Future<EntryCheckState> _change(
      EntryCheckState Function(EntryCheckState?) change,
      {bool scheduleSync = true}) async {
    final next = await _storage.run(() async {
      final next = change(await _read());
      // Validate the complete snapshot before touching persistence.
      EntryCheckState.fromJson(next.toJson());
      final prefs = await _storage.open();
      await prefs.setString(storageKey, jsonEncode(next.toJson()));
      final meta = await _readMeta();
      _queue(meta, next);
      await _writeMeta(meta);
      return next;
    });
    _notify();
    if (scheduleSync) _kick();
    return next;
  }

  Future<EntryCheckState> inviteIfAbsent({bool synchronize = true}) => _change(
      (state) => state ?? EntryCheckState(status: EntryCheckStatus.invited),
      scheduleSync: synchronize);

  Future<EntryCheckState> start(String formId) => _change((state) {
        if (EntryCheckForms.byId(formId) == null) {
          throw ArgumentError.value(
              formId, 'formId', 'Unknown entry-check form');
        }
        if (state?.isComplete ?? false) return state!;
        return EntryCheckState(
            formId: state?.formId ?? formId,
            status: EntryCheckStatus.inProgress,
            currentIndex: state?.currentIndex ?? 0,
            answers: state?.answers ?? const {});
      });

  EntryCheckState _active(EntryCheckState? state) {
    if (state == null ||
        state.status != EntryCheckStatus.inProgress ||
        state.form == null) {
      throw StateError('No active entry check');
    }
    return state;
  }

  Future<EntryCheckState> answer(String questionId, String choiceId) =>
      _change((state) {
        final active = _active(state);
        final answers = {...active.answers, questionId: choiceId};
        active.form!.validateAnswers(answers);
        return EntryCheckState(
            formId: active.formId,
            status: active.status,
            currentIndex: active.currentIndex,
            answers: answers);
      });

  Future<EntryCheckState> moveTo(int index) => _change((state) {
        final active = _active(state);
        if (index < 0 || index >= active.form!.questions.length) {
          throw RangeError.index(index, active.form!.questions);
        }
        return EntryCheckState(
            formId: active.formId,
            status: active.status,
            currentIndex: index,
            answers: active.answers);
      });

  Future<EntryCheckState> defer() => _change((state) {
        if (state?.isComplete ?? false) return state!;
        return EntryCheckState(
            formId: state?.formId,
            status: EntryCheckStatus.deferred,
            currentIndex: state?.currentIndex ?? 0,
            answers: state?.answers ?? const {});
      });

  Future<EntryCheckState> complete() => _change((state) {
        if (state?.isComplete ?? false) return state!;
        final active = _active(state);
        active.form!.score(active.answers);
        return EntryCheckState(
            formId: active.formId,
            status: EntryCheckStatus.completed,
            currentIndex: active.currentIndex,
            answers: active.answers);
      });

  Future<_SyncMeta> _readMeta() async {
    final prefs = await _storage.open();
    final value = prefs.getString(syncKey);
    if (value == null) return _SyncMeta();
    try {
      return _SyncMeta.fromJson(jsonDecode(value));
    } catch (_) {
      _storage.lease.validate();
      throw const FormatException('Invalid entry-check sync metadata');
    }
  }

  Future<void> _writeMeta(_SyncMeta meta) async {
    await (await _storage.open()).setString(syncKey, jsonEncode(meta.toJson()));
  }

  static bool _same(EntryCheckState? a, EntryCheckState? b) =>
      a == null || b == null
          ? a == b
          : a.formId == b.formId &&
              a.status == b.status &&
              a.currentIndex == b.currentIndex &&
              mapEquals(a.answers, b.answers);

  void _queue(_SyncMeta meta, EntryCheckState local) {
    if (meta.pending == null && !_same(local, meta.ack?.state)) {
      meta.pending = local;
      meta.operationId = _newOperationId();
      meta.baseRevision = meta.ack?.revision ?? 0;
    }
    if (!meta.conflict &&
        meta.pending != null &&
        meta.status != EntryCheckSyncStatus.error &&
        meta.status != EntryCheckSyncStatus.unavailable) {
      meta.status = EntryCheckSyncStatus.pending;
    }
  }

  static String _newOperationId() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  void _notify() => scheduleMicrotask(() => changes.value++);

  void _kick() {
    if (!canSynchronize) return;
    // Network errors become durable pending/error metadata. Only stale leases
    // or malformed local storage can escape; never retag them to another owner.
    unawaited(synchronize()
        .then<void>((_) {}, onError: (Object _, StackTrace __) {}));
  }

  EntryCheckSyncInfo _info(_SyncMeta meta) => EntryCheckSyncInfo(
      canSynchronize ? meta.status : EntryCheckSyncStatus.localOnly,
      revision: meta.ack?.revision ?? 0,
      updatedAt: meta.ack?.updatedAt,
      remote: meta.remote,
      hasConflict: meta.conflict);

  Future<EntryCheckSyncInfo> syncInfo() => _storage.run(() async {
        final meta = await _readMeta();
        if (meta.status == EntryCheckSyncStatus.synced &&
            !_same(await _read(), meta.ack?.state)) {
          meta.status = EntryCheckSyncStatus.pending;
        }
        return _info(meta);
      });

  /// Restore a new device without creating an invitation for legacy accounts.
  Future<EntryCheckState?> restore() async {
    await synchronize();
    return load();
  }

  Future<EntryCheckSyncInfo> synchronize() {
    _storage.lease.validate();
    if (!canSynchronize) return syncInfo();
    final lease = _storage.lease;
    final key =
        '${identityHashCode(lease.scope)}:${lease.owner}:${lease.generation}';
    final previous = _syncing[key];
    if (previous != null) return previous;
    final completer = Completer<EntryCheckSyncInfo>();
    final future = completer.future;
    _syncing[key] = future;
    unawaited(() async {
      try {
        completer.complete(await _synchronize());
      } catch (error, stack) {
        completer.completeError(error, stack);
      } finally {
        if (identical(_syncing[key], future)) _syncing.remove(key);
      }
    }());
    return future;
  }

  Future<EntryCheckSyncInfo> _synchronize() async {
    try {
      for (var round = 0; round < 4; round++) {
        final conflicted =
            await _storage.run(() async => (await _readMeta()).conflict);
        if (conflicted) return await syncInfo();
        await _storage.run(() async {
          final meta = await _readMeta();
          meta.status = EntryCheckSyncStatus.syncing;
          await _writeMeta(meta);
        });
        _notify();
        final remote = await _remote!.fetch();
        _storage.lease.validate(writing: true);
        final request = await _storage.run(() async {
          final local = await _read();
          final meta = await _readMeta();
          if (meta.ack != null &&
              (remote?.revision ?? 0) < meta.ack!.revision) {
            meta.conflict = true;
            meta.remote = remote;
            meta.status = EntryCheckSyncStatus.conflict;
            await _writeMeta(meta);
            return null;
          }
          if (local == null) {
            if (remote != null) {
              await (await _storage.open())
                  .setString(storageKey, jsonEncode(remote.state.toJson()));
              _ack(meta, remote, remote.state);
            } else {
              meta.status = EntryCheckSyncStatus.localOnly;
            }
            await _writeMeta(meta);
            return null;
          }
          if (meta.pending != null &&
              remote != null &&
              remote.operationId == meta.operationId &&
              _same(remote.state, meta.pending)) {
            _ack(meta, remote, local);
          } else if (meta.pending == null &&
              remote != null &&
              _same(local, remote.state)) {
            _ack(meta, remote, local);
          } else if (meta.pending == null &&
              meta.ack != null &&
              _same(local, meta.ack!.state) &&
              remote != null) {
            await (await _storage.open())
                .setString(storageKey, jsonEncode(remote.state.toJson()));
            _ack(meta, remote, remote.state);
          } else {
            _queue(meta, local);
          }
          if (meta.pending != null) {
            if ((remote?.revision ?? 0) != meta.baseRevision) {
              // An old pending operation cannot apply after a newer revision.
              if (remote != null && _same(local, remote.state)) {
                _ack(meta, remote, local);
              } else {
                meta.conflict = true;
                meta.remote = remote;
                meta.status = EntryCheckSyncStatus.conflict;
              }
            }
          }
          await _writeMeta(meta);
          return meta.conflict || meta.pending == null
              ? null
              : (
                  state: meta.pending!,
                  revision: meta.baseRevision,
                  operation: meta.operationId!
                );
        });
        _notify();
        if (request == null) return await syncInfo();
        final acknowledgement = await _remote!.save(request.state,
            expectedRevision: request.revision, operationId: request.operation);
        _storage.lease.validate(writing: true);
        if (acknowledgement.operationId != request.operation ||
            acknowledgement.revision <= request.revision ||
            !_same(acknowledgement.state, request.state)) {
          throw const FormatException('Mismatched entry-check acknowledgement');
        }
        final pending = await _storage.run(() async {
          final local = await _read();
          final meta = await _readMeta();
          if (local == null || meta.operationId != request.operation) {
            throw StateError('Entry-check request changed');
          }
          _ack(meta, acknowledgement, local);
          await _writeMeta(meta);
          return meta.pending != null;
        });
        _notify();
        if (!pending) return await syncInfo();
      }
    } catch (error) {
      _storage.lease.validate(writing: true);
      if (error is EntryCheckRemoteConflict) {
        try {
          final remote = await _remote!.fetch();
          _storage.lease.validate(writing: true);
          await _storage.run(() async {
            final meta = await _readMeta();
            meta.conflict = true;
            meta.remote = remote;
            meta.status = EntryCheckSyncStatus.conflict;
            await _writeMeta(meta);
          });
        } catch (_) {
          _storage.lease.validate(writing: true);
          await _setSyncFailure(EntryCheckSyncStatus.error);
        }
      } else {
        await _setSyncFailure(error is EntryCheckRemoteUnavailable
            ? EntryCheckSyncStatus.unavailable
            : EntryCheckSyncStatus.error);
      }
      _notify();
    }
    return syncInfo();
  }

  void _ack(
      _SyncMeta meta, EntryCheckRemoteRecord remote, EntryCheckState local) {
    meta.ack = remote;
    meta.pending = null;
    meta.operationId = null;
    meta.conflict = false;
    meta.remote = null;
    meta.status = EntryCheckSyncStatus.synced;
    _queue(meta, local);
  }

  Future<void> _setSyncFailure(EntryCheckSyncStatus status) =>
      _storage.run(() async {
        final meta = await _readMeta();
        meta.status = status;
        await _writeMeta(meta);
      });

  /// A conflict never overwrites either snapshot without this explicit choice.
  Future<EntryCheckState?> resolveSyncConflict(
      {required bool useRemote}) async {
    final value = await _storage.run(() async {
      final local = await _read();
      final meta = await _readMeta();
      if (!meta.conflict || local == null) throw StateError('No sync conflict');
      final remote = meta.remote;
      if (!useRemote &&
          remote != null &&
          (remote.state.isComplete ||
              (remote.state.formId != null &&
                  remote.state.formId != local.formId))) {
        throw StateError('Account result or pinned form must be preserved');
      }
      meta.backup = {'local': local.toJson(), 'remote': remote?.toJson()};
      meta.conflict = false;
      meta.remote = null;
      meta.pending = null;
      meta.operationId = null;
      meta.ack = remote;
      final next = useRemote ? remote?.state : local;
      final prefs = await _storage.open();
      if (next == null) {
        await prefs.remove(storageKey);
        meta.status = EntryCheckSyncStatus.localOnly;
      } else {
        await prefs.setString(storageKey, jsonEncode(next.toJson()));
        meta.status = EntryCheckSyncStatus.synced;
        _queue(meta, next);
      }
      await _writeMeta(meta);
      return next;
    });
    _notify();
    if (!useRemote) _kick();
    return value;
  }
}

class _SyncMeta {
  EntryCheckRemoteRecord? ack, remote;
  EntryCheckState? pending;
  String? operationId;
  int baseRevision = 0;
  bool conflict = false;
  Map<String, dynamic>? backup;
  EntryCheckSyncStatus status = EntryCheckSyncStatus.pending;

  Map<String, Object?> toJson() => {
        'schemaVersion': 1,
        'ack': ack?.toJson(),
        'pending': pending?.toJson(),
        'operationId': operationId,
        'baseRevision': baseRevision,
        'conflict': conflict,
        'remote': remote?.toJson(),
        'backup': backup,
        'status': status.name,
      };

  _SyncMeta();
  factory _SyncMeta.fromJson(Object? value) {
    if (value is! Map ||
        value['schemaVersion'] != 1 ||
        value['baseRevision'] is! int ||
        (value['baseRevision'] as int) < 0 ||
        value['conflict'] is! bool) {
      throw const FormatException();
    }
    final meta = _SyncMeta()
      ..baseRevision = value['baseRevision'] as int
      ..conflict = value['conflict'] as bool
      ..status = EntryCheckSyncStatus.values.byName(value['status'] as String);
    if (value['ack'] != null) {
      meta.ack = EntryCheckRemoteRecord.fromJson(value['ack']);
    }
    if (value['remote'] != null) {
      meta.remote = EntryCheckRemoteRecord.fromJson(value['remote']);
    }
    if (value['pending'] != null) {
      meta.pending = EntryCheckState.fromJson(
          Map<String, dynamic>.from(value['pending'] as Map));
      meta.operationId = value['operationId'] as String;
      if (!RegExp(r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$')
          .hasMatch(meta.operationId!)) {
        throw const FormatException();
      }
    } else if (value['operationId'] != null) {
      throw const FormatException();
    }
    if (value['backup'] != null) {
      meta.backup = Map<String, dynamic>.from(value['backup'] as Map);
    }
    if ((meta.status == EntryCheckSyncStatus.synced &&
            (meta.ack == null || meta.pending != null || meta.conflict)) ||
        (meta.conflict != (meta.status == EntryCheckSyncStatus.conflict)) ||
        (meta.pending != null &&
            meta.baseRevision != (meta.ack?.revision ?? 0))) {
      throw const FormatException();
    }
    return meta;
  }
}
