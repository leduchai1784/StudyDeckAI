import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'user_scope.dart';

/// One atomic preferences value per owner. Existing unowned keys are never
/// imported, overwritten or deleted. This is isolation, not encryption.
class UserScopedStorage {
  final UserLease lease;
  UserScopedStorage({UserScope? scope})
      : lease = (scope ?? UserScope.instance).capture();
  static final _transactionKey = Object();
  static final Map<String, Future<void>> _tails = {};
  // Legacy preferences cache writes before the platform acknowledges them.
  // Keep only the last committed value per failed key on this cache instance.
  static final _failed =
      Expando<Map<String, ({String rejected, String? prior})>>();

  static String? _committed(SharedPreferences prefs, String key) {
    final cached = prefs.get(key);
    if (cached != null && cached is! String) {
      throw const FormatException('Invalid private storage envelope');
    }
    final failure = _failed[prefs]?[key];
    if (failure != null) {
      if (cached == failure.rejected) return failure.prior;
      // A reload or replacement has already displaced the speculative value.
      _failed[prefs]!.remove(key);
    }
    return cached as String?;
  }

  String? get namespace => lease.owner == null
      ? null
      : 'user:${Uri.encodeComponent(lease.owner!)}:private:v1';

  Future<T> run<T>(Future<T> Function() action) async {
    lease.validate();
    final parent = Zone.current[_transactionKey];
    if (parent is ScopedPreferences &&
        identical(parent.lease.scope, lease.scope) &&
        parent.lease.owner == lease.owner &&
        parent.lease.generation == lease.generation) {
      return action();
    }
    final key = namespace;
    final previous = key == null ? null : _tails[key];
    final done = Completer<void>();
    if (key != null) _tails[key] = done.future;
    try {
      await previous;
      lease.validate();
      final prefs = await SharedPreferences.getInstance();
      lease.validate();
      var values = <String, Object>{};
      final committed = key == null ? null : _committed(prefs, key);
      if (committed != null) {
        dynamic decoded;
        try {
          decoded = jsonDecode(committed);
        } catch (_) {
          // The original decoder error may include the private source.
          throw const FormatException('Invalid private storage envelope');
        }
        if (decoded is! Map ||
            decoded['schemaVersion'] != 1 ||
            decoded['ownerId'] != lease.owner ||
            decoded['values'] is! Map) {
          throw const FormatException('Invalid private storage envelope');
        }
        values = Map<String, Object>.from(decoded['values'] as Map);
      }
      final transaction = ScopedPreferences._(lease, values);
      final result =
          await runZoned(action, zoneValues: {_transactionKey: transaction});
      lease.validate();
      if (transaction._dirty) {
        lease.validate(writing: true);
        final encoded = jsonEncode({
          'schemaVersion': 1,
          'ownerId': lease.owner,
          'values': values,
        });
        final ownerKey = key!;
        try {
          if (!await prefs.setString(ownerKey, encoded)) {
            throw StateError('Private storage write failed');
          }
        } catch (_) {
          // Before releasing the queue, mask even a failed first write.
          // Reloading all preferences could erase another owner's pending write.
          (_failed[prefs] ??= {})[ownerKey] =
              (rejected: encoded, prior: committed);
          rethrow;
        }
        _failed[prefs]?.remove(ownerKey);
        lease.validate();
      }
      return result;
    } finally {
      done.complete();
      if (key != null && identical(_tails[key], done.future)) {
        _tails.remove(key);
      }
    }
  }

  Future<ScopedPreferences> open() async {
    lease.validate();
    final current = Zone.current[_transactionKey];
    if (current is! ScopedPreferences ||
        current.lease.owner != lease.owner ||
        current.lease.generation != lease.generation) {
      throw StateError('Private storage requires a scoped transaction');
    }
    return current;
  }
}

class ScopedPreferences {
  final UserLease lease;
  final Map<String, Object> _values;
  bool _dirty = false;
  ScopedPreferences._(this.lease, this._values);
  T? _get<T>(String key) {
    lease.validate();
    return _values[key] as T?;
  }

  String? getString(String key) => _get<String>(key);
  int? getInt(String key) => _get<int>(key);
  double? getDouble(String key) => (_get<num>(key))?.toDouble();
  bool? getBool(String key) => _get<bool>(key);
  List<String>? getStringList(String key) =>
      (_get<List>(key))?.cast<String>().toList();
  Set<String> getKeys() {
    lease.validate();
    return _values.keys.toSet();
  }

  bool containsKey(String key) {
    lease.validate();
    return _values.containsKey(key);
  }

  Future<bool> _set(String key, Object value) async {
    lease.validate(writing: true);
    _values[key] = value;
    _dirty = true;
    return true;
  }

  Future<bool> setString(String key, String value) => _set(key, value);
  Future<bool> setInt(String key, int value) => _set(key, value);
  Future<bool> setDouble(String key, double value) => _set(key, value);
  Future<bool> setBool(String key, bool value) => _set(key, value);
  Future<bool> setStringList(String key, List<String> value) =>
      _set(key, List<String>.of(value));
  Future<bool> remove(String key) async {
    lease.validate(writing: true);
    _dirty = true;
    _values.remove(key);
    return true;
  }
}
