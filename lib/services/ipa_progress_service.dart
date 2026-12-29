import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/storage/user_scope.dart';
import '../core/storage/user_scoped_storage.dart';
import '../features/skills/listening/models/dictation_model.dart';
import '../features/skills/listening/models/ipa_practice_attempt.dart';
import 'ipa_scoring_fingerprint.dart';
import 'listening_service.dart';
import 'skill_evidence_service.dart';

/// Local original attempts are coverage evidence, not a proficiency estimate.
/// Keep unresolved completed identities separately; a stale finished attempt
/// cannot settle whether a disputed current version has been completed.
class IpaOriginalCoverageEvidence {
  IpaOriginalCoverageEvidence._(
      List<IpaPracticeAttempt> attempts, Set<String> uncertainPairIds)
      : attempts = List.unmodifiable(attempts),
        uncertainPairIds = Set.unmodifiable(uncertainPairIds);

  final List<IpaPracticeAttempt> attempts;
  final Set<String> uncertainPairIds;

  int get historicalCount {
    final completed = attempts.map((attempt) => attempt.categoryId).toSet();
    if (uncertainPairIds.any((id) => !completed.contains(id))) {
      throw const FormatException('Uncertain IPA completion');
    }
    return completed.length;
  }
}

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

/// Optional device-local evidence only. Server state and account-scoped
/// historical scores remain unchanged; no media bytes or extra answers stored.
class IpaExactPracticeReceipt {
  IpaExactPracticeReceipt._(this._snapshot, this._fingerprint, this._lease);

  final IpaPracticeAttempt _snapshot;
  final String _fingerprint;
  final UserLease _lease;

  IpaPracticeAttempt get _attempt {
    _lease.validate(writing: true);
    return _snapshot;
  }

  String get contentFingerprint {
    _lease.validate(writing: true);
    return _fingerprint;
  }

  String get attemptId => _attempt.id;
  String get categoryId => _attempt.categoryId;
  DateTime get completedAt => _attempt.completedAt!;
  int get total => _attempt.questionIds.length;
  int get correct => _attempt.answers.entries
      .where((entry) => entry.value == _attempt.targetWords[entry.key])
      .length;

  bool belongsTo(UserLease lease) => _lease.owner != null &&
      _lease.isCurrent && lease.isCurrent &&
      identical(_lease.scope, lease.scope) && _lease.owner == lease.owner;

  bool sameReceipt(IpaExactPracticeReceipt other) {
    _lease.validate(writing: true);
    other._lease.validate(writing: true);
    return identical(_lease.scope, other._lease.scope) &&
        _lease.owner == other._lease.owner &&
        _fingerprint == other._fingerprint &&
        jsonEncode(_snapshot.toJson()) == jsonEncode(other._snapshot.toJson());
  }

  /// This is content parity, not current publication/access authorization.
  bool matchesPair(IpaMinimalPairCategory pair,
          {required String locale,
          required double rate,
          required bool browserTts}) =>
      _lease.owner != null &&
      _lease.isCurrent &&
      ipaScoringContentFingerprint(
        pair, _snapshot, locale: locale, rate: rate, browserTts: browserTts,
      ) == _fingerprint;
}

class _Entry {
  _Entry(this.attempt, this.revision, this.operationId, this.pending,
      {this.conflict = false, this.contentFingerprint});
  IpaPracticeAttempt attempt;
  int revision;
  String operationId;
  bool pending, conflict;
  // Local candidate metadata only; never emitted in the RPC state payload.
  String? contentFingerprint;
  Map<String, Object?> toJson() => {
        'state': attempt.toJson(),
        'revision': revision,
        'operation_id': operationId,
        'pending': pending,
        'conflict': conflict,
        if (contentFingerprint != null)
          'content_fingerprint': contentFingerprint,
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
    final scores = _originalScores();
    if (scores.isEmpty) return const PracticeEvidence();
    final latest = _score(scores.first);
    return PracticeEvidence(
        correct: latest.correct, total: latest.total, count: scores.length);
  }

  /// Only derived results, newest completion first. Load locally before reading.
  List<({DateTime completedAt, int correct, int total})> get localPracticeHistory {
    if (!canSave) return const [];
    if (localError != null) throw StateError('IPA cache is unavailable');
    return List.unmodifiable(_originalScores().map(_score));
  }

  /// New, locally bound originals only. Legacy/remote-only progress keeps its
  /// ordinary score but must never become an exact-input review receipt.
  /// Conflicts, child reviews, and incomplete sessions are excluded.
  List<IpaExactPracticeReceipt> get localExactPracticeHistory {
    if (!canSave) return const [];
    if (localError != null) throw StateError('IPA cache is unavailable');
    final result = <IpaExactPracticeReceipt>[];
    for (final attempt in _originalScores()) {
      final hash = _entries[attempt.id]?.contentFingerprint;
      if (hash != null && isIpaScoringFingerprint(hash)) {
        result.add(IpaExactPracticeReceipt._(attempt, hash, lease));
      }
    }
    return List.unmodifiable(result);
  }

  /// Select the newest exact, completed original missed attempt, at most one
  /// per pair. Newer clean/unbound originals suppress older exact scores.
  /// Uncertain completed identities and equal-time competing originals cannot
  /// supply a recommendation. Strict local storage read; no sync or writes.
  Future<IpaExactPracticeReceipt?> readLatestExactMissedReview(DateTime now) async {
    lease.validate(writing: true);
    final entries = await _storage.run(() async =>
        _readEntries(await _storage.open(), strictIdentity: true));
    lease.validate(writing: true);
    final completed = _originalScores(entries.values);
    final acceptedIds = completed.map((attempt) => attempt.id).toSet();
    final uncertain = <String>{
      for (final entry in entries.values)
        if (entry.attempt.parentId == null && entry.attempt.completed &&
            !acceptedIds.contains(entry.attempt.id))
          entry.attempt.categoryId,
    };
    final newest = <String, IpaPracticeAttempt>{};
    for (final attempt in completed) {
      final existing = newest[attempt.categoryId];
      if (existing == null) {
        newest[attempt.categoryId] = attempt;
      } else if (existing.completedAt == attempt.completedAt) {
        uncertain.add(attempt.categoryId);
      }
    }
    final oldest = now.subtract(const Duration(days: 14));
    for (final attempt in newest.values) {
      final hash = entries[attempt.id]?.contentFingerprint;
      if (uncertain.contains(attempt.categoryId) ||
          attempt.completedAt!.isAfter(now) ||
          attempt.completedAt!.isBefore(oldest) ||
          _score(attempt).correct == attempt.questionIds.length ||
          hash == null || !isIpaScoringFingerprint(hash)) {
        continue;
      }
      return IpaExactPracticeReceipt._(attempt, hash, lease);
    }
    return null;
  }

  /// Distinct pair IDs in retained, completed original attempts on this
  /// device. This is historical activity, not current catalogue coverage.
  /// A conflicting or malformed original cannot silently become a zero.
  Future<int> readCompletedOriginalPairCount() async =>
      (await readCompletedOriginalCoverageEvidence()).historicalCount;

  /// Strict local history only: no refresh, merge, sync, or writes.
  Future<IpaOriginalCoverageEvidence>
      readCompletedOriginalCoverageEvidence() async {
    lease.validate(writing: true);
    final entries = await _storage.run(() async =>
        _readEntries(await _storage.open(), strictIdentity: true));
    lease.validate(writing: true);
    final completed = _originalScores(entries.values);
    final acceptedIds = completed.map((attempt) => attempt.id).toSet();
    final uncertain = <String>{};
    for (final entry in entries.values) {
      final attempt = entry.attempt;
      if (attempt.categoryId.trim().isEmpty ||
          attempt.categoryId != attempt.categoryId.trim()) {
        throw const FormatException('Invalid IPA pair identity');
      }
      if (attempt.parentId == null &&
          attempt.completed &&
          !acceptedIds.contains(attempt.id)) {
        uncertain.add(attempt.categoryId);
      }
    }
    return IpaOriginalCoverageEvidence._(completed, uncertain);
  }

  static ({DateTime completedAt, int correct, int total}) _score(
          IpaPracticeAttempt attempt) =>
      (
        completedAt: attempt.completedAt!,
        correct: attempt.answers.entries
            .where((entry) => entry.value == attempt.targetWords[entry.key])
            .length,
        total: attempt.questionIds.length,
      );

  List<IpaPracticeAttempt> _originalScores([Iterable<_Entry>? entries]) {
    final groups = <(String, DateTime), List<_Entry>>{};
    for (final entry in entries ?? _entries.values) {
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
    return scores;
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

  Map<String, _Entry> _readEntries(ScopedPreferences prefs,
      {bool strictIdentity = false}) {
    final raw = prefs.getString('ipa_practice_v1');
    if (raw == null) return {};
    final data = jsonDecode(raw) as Map;
    if (data['version'] != 1) {
      throw const FormatException('Invalid IPA cache');
    }
    final entries = <String, _Entry>{};
    for (final item in data['attempts'] as List) {
      final e = item as Map;
      final state = IpaPracticeAttempt.fromJson(
          Map<String, dynamic>.from(e['state'] as Map));
      final hash = e['content_fingerprint'];
      final duplicate = entries.containsKey(state.id);
      if (strictIdentity && duplicate) {
        throw const FormatException('Duplicate IPA attempt identity');
      }
      entries[state.id] = _Entry(state, e['revision'] as int,
          e['operation_id'] as String, e['pending'] as bool,
          conflict: e['conflict'] == true,
          contentFingerprint: !duplicate &&
                  state.parentId == null &&
                  isIpaScoringFingerprint(hash)
              ? hash as String
              : null);
    }
    return entries;
  }

  void _replaceEntries(Map<String, _Entry> entries) => _entries
    ..clear()
    ..addAll(entries);

  // An older screen/service can finish a request after another instance has
  // written progress for the same owner. Apply only the intended mutation to
  // the latest committed cache inside the scoped transaction, never persist
  // a stale in-memory snapshot over the owner's newer attempts.
  Future<void> _change(void Function(Map<String, _Entry>) update) async {
    final entries = await _storage.run(() async {
      final prefs = await _storage.open();
      final current = _readEntries(prefs);
      update(current);
      await prefs.setString(
          'ipa_practice_v1',
          jsonEncode({
            'version': 1,
            'attempts': current.values.map((e) => e.toJson()).toList(),
          }));
      return current;
    });
    _replaceEntries(entries);
  }

  Future<void> load({bool synchronize = true}) async {
    if (!canSave) return;
    try {
      final entries =
          await _storage.run(() async => _readEntries(await _storage.open()));
      _replaceEntries(entries);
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
      if (_disposed) return;
      await _change((entries) => _merge(entries, remote));
      _status = _entries.values.any((e) => e.conflict)
          ? IpaSyncStatus.conflict
          : IpaSyncStatus.saved;
      _notify();
      await sync();
    } catch (error) {
      _setRemoteError(error);
    }
  }

  void _merge(Map<String, _Entry> entries, List<IpaRemoteRecord> remote) {
    for (final row in remote) {
      final local = entries[row.attempt.id];
      if (local != null && row.revision < local.revision) continue;
      if (local == null ||
          (!local.pending && row.revision > local.revision) ||
          (local.operationId == row.operationId &&
              _same(local.attempt, row.attempt))) {
        // Only the exact acknowledgement of our own operation may keep
        // local metadata. Remote progress can never grant exact identity.
        final retained = local != null &&
                !local.conflict &&
                row.operationId == local.operationId &&
                _same(local.attempt, row.attempt) &&
                (row.revision == local.revision ||
                    (local.pending && row.revision == local.revision + 1))
            ? local.contentFingerprint
            : null;
        entries[row.attempt.id] = _Entry(
          row.attempt, row.revision, row.operationId, false,
          contentFingerprint: retained,
        );
      } else if (local.revision != row.revision) {
        local.conflict = true;
        local.contentFingerprint = null;
      } else if (!local.pending &&
          (local.operationId != row.operationId ||
              !_same(local.attempt, row.attempt))) {
        // Ambiguous same-revision remote state cannot certify exact inputs.
        // Preserve the existing progress/conflict behavior.
        local.contentFingerprint = null;
      }
    }
  }

  /// Null means the requested page could not be loaded, not the last page.
  Future<bool?> loadHistory(String categoryId, {int offset = 0}) async {
    if (!canSave || localError != null) return null;
    try {
      final rows = await _remote.fetch(categoryId: categoryId, offset: offset);
      lease.validate(writing: true);
      if (_disposed) return null;
      await _change((entries) => _merge(entries, rows));
      _notify();
      return rows.length == 20;
    } catch (error) {
      _setRemoteError(error);
      return null;
    }
  }

  /// [contentFingerprint] is optional UI evidence from a pristine original
  /// start and each exact continuation. Missing/drifting evidence is terminal
  /// for that attempt, never backfilled. Ordinary progress/sync is unchanged.
  Future<void> save(IpaPracticeAttempt attempt,
      {String? contentFingerprint}) async {
    lease.validate(writing: true);
    if (localError != null) throw StateError('IPA cache is unavailable');
    if (_disposed) throw StateError('IPA practice is closed');
    await _change((entries) {
      final old = entries[attempt.id];
      if (old != null) {
        if (_same(old.attempt, attempt)) return;
        if (!_continues(old.attempt, attempt)) {
          throw StateError('IPA practice has newer or conflicting progress');
        }
      }
      final pristine = old == null &&
          attempt.cursor == 0 &&
          attempt.answers.isEmpty &&
          !attempt.completed;
      final retainFingerprint = attempt.parentId == null &&
          isIpaScoringFingerprint(contentFingerprint) &&
          (pristine ||
              (old != null &&
                  !old.conflict &&
                  old.contentFingerprint == contentFingerprint &&
                  _exactStep(old.attempt, attempt)));
      entries[attempt.id] = _Entry(
          attempt, old?.revision ?? 0, newIpaPracticeId(), true,
          conflict: old?.conflict ?? false,
          contentFingerprint: retainFingerprint ? contentFingerprint : null);
    });
    _status = _entries[attempt.id]?.conflict == true
        ? IpaSyncStatus.conflict
        : IpaSyncStatus.pending;
    _notify();
    unawaited(sync());
  }

  // The UI acknowledges a single explicit answer or a separate cursor/finish
  // transition. The existing progress contract also accepts multi-answer
  // extensions (e.g. device history); those cannot claim local exact input.
  static bool _exactStep(IpaPracticeAttempt prior, IpaPracticeAttempt next) {
    final delta = next.answers.length - prior.answers.length;
    if (delta == 1) {
      return prior.selectedWord == null &&
          next.selectedWord != null &&
          prior.cursor == next.cursor &&
          !next.completed;
    }
    if (delta != 0 || prior.selectedWord == null) return false;
    return next.completed
        ? prior.cursor == prior.questionIds.length - 1 &&
            next.cursor == prior.cursor
        : next.cursor == prior.cursor + 1;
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
            await _change((entries) {
              final latest = entries[state.id];
              if (latest == null || latest.revision != expectedRevision) return;
              if (latest.operationId == operationId &&
                  _same(latest.attempt, state)) {
                latest.revision = ack.revision;
                latest.pending = false;
                latest.conflict = false;
              } else if (latest.pending &&
                  !latest.conflict &&
                  _continues(state, latest.attempt)) {
                // The acknowledged payload is an earlier prefix of the exact
                // same attempt; retain all newer answers and its operation ID.
                latest.revision = ack.revision;
              } else if (latest.pending) {
                latest.conflict = true;
                latest.contentFingerprint = null;
              }
            });
          } catch (error) {
            if (canSave &&
                error is PostgrestException &&
                error.code == '40001') {
              var staleFailure = false;
              await _change((entries) {
                final latest = entries[state.id];
                if (latest != null &&
                    latest.pending &&
                    latest.revision == expectedRevision &&
                    latest.operationId == operationId) {
                  latest.conflict = true;
                  latest.contentFingerprint = null;
                } else {
                  // A different operation may already have succeeded or be
                  // in flight. Do not mark its receipt conflicted based on an
                  // obsolete request; let that operation get its own result.
                  staleFailure = true;
                }
              });
              if (staleFailure) continue;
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

  bool _continues(IpaPracticeAttempt prior, IpaPracticeAttempt next) =>
      !prior.completed &&
      prior.id == next.id &&
      prior.categoryId == next.categoryId &&
      prior.parentId == next.parentId &&
      prior.startedAt == next.startedAt &&
      listEquals(prior.questionIds, next.questionIds) &&
      mapEquals(prior.targetWords, next.targetWords) &&
      prior.cursor <= next.cursor &&
      prior.answers.entries.every((e) => next.answers[e.key] == e.value);

  /// Keep both versions: a local fork is a new practice attempt, never an overwrite.
  Future<String> resolveConflict(String id, {required bool useRemote}) async {
    final local = _entries[id];
    if (local == null || !local.conflict) return id;
    final rows = await _remote.fetch(attemptId: id);
    lease.validate(writing: true);
    final row = rows.where((r) => r.attempt.id == id).firstOrNull;
    if (row == null) throw StateError('Remote IPA attempt unavailable');
    final fork = useRemote ? null : local.attempt.fork();
    if (_disposed) throw StateError('IPA practice is closed');
    await _change((entries) {
      final current = entries[id];
      if (current == null ||
          !current.conflict ||
          current.operationId != local.operationId ||
          current.revision != local.revision ||
          row.revision < current.revision) {
        throw StateError('IPA conflict changed; reload before resolving');
      }
      entries[id] = _Entry(row.attempt, row.revision, row.operationId, false);
      if (fork != null) {
        entries[fork.id] = _Entry(fork, 0, newIpaPracticeId(), true);
      }
    });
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
