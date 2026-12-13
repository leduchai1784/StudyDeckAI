import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Identity comes only from Supabase Auth in production. A lease also expires on
/// logout/relogin to the same account, so old asynchronous work cannot resume.
class UserScope extends ChangeNotifier {
  static final instance = UserScope._();
  UserScope._();

  @visibleForTesting
  UserScope.forTesting();

  SupabaseClient? _client;
  StreamSubscription<AuthState>? _subscription;
  Timer? _expiry;
  String? _owner;
  int _generation = 0;
  bool _blocked = false;
  bool _disposed = false;
  int get generation => _generation;
  String? get owner {
    if (_disposed) return null;
    if (_client != null) _readSession();
    return _owner;
  }

  void attach(SupabaseClient client) {
    if (identical(_client, client)) return;
    _subscription?.cancel();
    _select(null);
    _client = client;
    _blocked = false;
    _readSession();
    _subscription = client.auth.onAuthStateChange.listen((state) {
      if (state.event == AuthChangeEvent.signedOut ||
          state.event == AuthChangeEvent.signedIn) {
        _blocked = false;
      }
      _readSession();
    }, onError: (Object _) => _readSession());
  }

  /// Stop new private operations before the SDK logout starts.
  void blockForSignOut(SupabaseClient client) {
    if (!identical(_client, client)) return;
    _blocked = true;
    _select(null);
  }

  void _readSession() {
    if (_disposed) return;
    final session = _client?.auth.currentSession;
    _select(!_blocked && session != null && !session.isExpired
        ? session.user.id
        : null);
    _expiry?.cancel();
    final expires = session?.expiresAt;
    if (_owner != null && expires != null) {
      final delay = DateTime.fromMillisecondsSinceEpoch(expires * 1000)
          .difference(DateTime.now());
      _expiry = Timer(delay.isNegative ? Duration.zero : delay, _readSession);
    }
  }

  void _select(String? next) {
    if (next == _owner) return;
    _owner = next;
    ++_generation;
    // Auth may emit during a widget build; invalidate leases immediately and
    // rebuild the private subtree at the next microtask.
    scheduleMicrotask(() {
      if (!_disposed) notifyListeners();
    });
  }

  @visibleForTesting
  void selectForTesting(String? owner) {
    assert(_client == null);
    _select(owner);
  }

  UserLease capture() => UserLease._(this, owner, _generation);

  @override
  void dispose() {
    _disposed = true;
    _owner = null;
    ++_generation;
    _expiry?.cancel();
    _subscription?.cancel();
    super.dispose();
  }
}

class UserLease {
  final UserScope scope;
  final String? owner;
  final int generation;
  UserLease._(this.scope, this.owner, this.generation);

  bool get isCurrent => scope.owner == owner && scope.generation == generation;
  void validate({bool writing = false}) {
    if (!isCurrent || (writing && owner == null)) {
      throw const UserScopeException();
    }
  }
}

class UserScopeException implements Exception {
  const UserScopeException();
  @override
  String toString() => 'The authenticated data scope is no longer available.';
}
