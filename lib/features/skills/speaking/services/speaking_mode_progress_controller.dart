import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/storage/user_scope.dart';

/// UI snapshot of verified static practice progress. The lease invalidates
/// immediately, before an asynchronous account-change listener can run.
class SpeakingModeProgressController<T> extends ChangeNotifier {
  SpeakingModeProgressController(this._loader, {UserScope? scope})
      : _scope = scope ?? UserScope.instance {
    _scope.addListener(_ownerChanged);
  }

  final Future<T?> Function(UserLease) _loader;
  final UserScope _scope;
  UserLease? _lease;
  T? _value;
  bool _error = false;
  bool _disposed = false;
  bool _started = false;
  int _epoch = 0;

  T? get value => _lease?.isCurrent == true ? _value : null;
  bool get error => _lease?.isCurrent == true && _error;

  Future<void> refresh() async {
    if (_disposed) return;
    _started = true;
    final lease = _scope.capture();
    final epoch = ++_epoch;
    _lease = lease;
    _value = null;
    _error = false;
    notifyListeners();
    if (lease.owner == null) return;
    bool current() => !_disposed && epoch == _epoch && lease.isCurrent;
    try {
      final value = await _loader(lease);
      if (!current()) return;
      _value = value;
    } catch (_) {
      if (!current()) return;
      _error = true;
    }
    if (current()) notifyListeners();
  }

  void _ownerChanged() {
    if (_started && !_disposed && _lease?.isCurrent != true) {
      unawaited(refresh());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _epoch++;
    _scope.removeListener(_ownerChanged);
    super.dispose();
  }
}
