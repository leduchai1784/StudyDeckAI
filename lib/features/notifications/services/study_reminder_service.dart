import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../../core/storage/user_scope.dart';

class StudyReminderStatus {
  const StudyReminderStatus({
    required this.enabled,
    required this.permissionGranted,
    this.minuteOfDay,
  });

  final bool enabled;
  final bool permissionGranted;
  final int? minuteOfDay;

  factory StudyReminderStatus.fromPlatform(Object? raw) {
    if (raw is! Map ||
        raw['enabled'] is! bool ||
        raw['permissionGranted'] is! bool) {
      throw const FormatException('Invalid reminder status');
    }
    final enabled = raw['enabled'] as bool;
    final permission = raw['permissionGranted'] as bool;
    final minute = raw['minuteOfDay'];
    if (enabled &&
            (!permission || minute is! int || minute < 0 || minute >= 1440) ||
        !enabled && minute != null) {
      throw const FormatException('Invalid reminder status');
    }
    return StudyReminderStatus(
      enabled: enabled,
      permissionGranted: permission,
      minuteOfDay: minute as int?,
    );
  }
}

/// Android-only, opt-in local reminder. Native no-backup storage owns the one
/// alarm; it is cleared on every observed account generation change.
class StudyReminderService {
  StudyReminderService({
    UserScope? scope,
    MethodChannel channel = const MethodChannel('studydeck/learning_reminder'),
    bool? android,
  })  : scope = scope ?? UserScope.instance,
        _channel = channel,
        _android = android;

  static final instance = StudyReminderService();

  final UserScope scope;
  final MethodChannel _channel;
  final bool? _android;
  bool _started = false;
  int? _generation;
  bool _resetRequired = false;
  Future<void>? _synchronization;

  bool get supported => _android ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  void start() {
    if (!supported || _started) return;
    _started = true;
    scope.addListener(_ownerChanged);
    _ownerChanged();
  }

  void dispose() {
    if (!_started) return;
    _started = false;
    scope.removeListener(_ownerChanged);
  }

  void _ownerChanged() {
    // The settings screen can retry a platform failure. An auth transition
    // must not break app startup or request a notification permission.
    unawaited(_reconcile(scope.capture()).catchError((Object _) {}));
  }

  String? _ownerToken(UserLease lease) => lease.owner == null
      ? null
      : sha256
          .convert(utf8.encode('StudyDeck/local-reminder/v1:${lease.owner}'))
          .toString();

  void _validate(UserLease lease, {bool requireOwner = false}) {
    if (!supported) {
      throw UnsupportedError('Local reminders are Android-only');
    }
    if (!identical(lease.scope, scope)) throw const UserScopeException();
    lease.validate(writing: requireOwner);
  }

  Future<void> _reconcile(UserLease lease) async {
    _validate(lease);
    if (_generation != lease.generation) {
      // Initial app launch preserves an opted-in reminder for the same owner.
      // Every later generation (including A→logout→A) requires a fresh opt-in.
      _resetRequired = _generation != null;
      _generation = lease.generation;
      _synchronization = null;
    }
    final pending = _synchronization ??= _sendOwner(lease, _resetRequired);
    try {
      await pending;
      _validate(lease);
      if (identical(_synchronization, pending)) _resetRequired = false;
    } catch (_) {
      if (identical(_synchronization, pending)) _synchronization = null;
      rethrow;
    }
  }

  Future<void> _sendOwner(UserLease lease, bool reset) async {
    _validate(lease);
    final synced = await _channel.invokeMethod<bool>('reconcileOwner', {
      'owner': _ownerToken(lease),
      'reset': reset,
    });
    if (synced != true) throw StateError('Reminder owner sync failed');
  }

  Future<StudyReminderStatus> _statusCall(UserLease lease, String method,
      [Map<String, Object?> extra = const {}]) async {
    _validate(lease, requireOwner: true);
    try {
      final raw = await _channel.invokeMethod<Object?>(method, {
        'owner': _ownerToken(lease),
        ...extra,
      });
      _validate(lease, requireOwner: true);
      return StudyReminderStatus.fromPlatform(raw);
    } on PlatformException {
      // A lost native state can be reconciled on an explicit retry without
      // resetting a valid opt-in belonging to the same owner.
      if (_generation == lease.generation) _synchronization = null;
      rethrow;
    }
  }

  Future<StudyReminderStatus> status(UserLease lease) async {
    _validate(lease, requireOwner: true);
    await _reconcile(lease);
    return _statusCall(lease, 'status');
  }

  /// Call only in response to the learner explicitly enabling/saving a time.
  /// Loading and account reconciliation NEVER request an OS permission.
  Future<StudyReminderStatus> enableAt(UserLease lease, int minuteOfDay) async {
    _validate(lease, requireOwner: true);
    if (minuteOfDay < 0 || minuteOfDay >= 1440) {
      throw ArgumentError.value(minuteOfDay, 'minuteOfDay');
    }
    final before = await status(lease);
    if (!before.permissionGranted) {
      _validate(lease, requireOwner: true);
      final granted = await _channel.invokeMethod<bool>('requestPermission', {
        'owner': _ownerToken(lease),
      });
      _validate(lease, requireOwner: true);
      if (granted != true) return status(lease);
    }
    return _statusCall(lease, 'enable', {
      'hour': minuteOfDay ~/ 60,
      'minute': minuteOfDay % 60,
    });
  }

  Future<StudyReminderStatus> disable(UserLease lease) async {
    _validate(lease, requireOwner: true);
    await _reconcile(lease);
    return _statusCall(lease, 'disable');
  }
}
