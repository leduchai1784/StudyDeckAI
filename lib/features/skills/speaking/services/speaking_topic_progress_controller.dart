import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/storage/user_scope.dart';
import 'speaking_completion_store.dart';

enum SpeakingTopicProgressState { unknown, loading, ready, error }

typedef SpeakingTopicCoverageLoader =
    Future<Map<String, SpeakingTopicCompletion>?> Function(UserLease lease);

/// The public catalogue may remain visible during an account switch. Private
/// progress is never reused across owner/generation changes, even in the
/// frame before UserScope's listener is delivered.
class SpeakingTopicProgressController extends ChangeNotifier {
  SpeakingTopicProgressController({UserScope? scope})
      : _scope = scope ?? UserScope.instance,
        _loader = _load {
    _scope.addListener(_ownerChanged);
  }

  @visibleForTesting
  SpeakingTopicProgressController.forTesting({
    required UserScope scope,
    required SpeakingTopicCoverageLoader loader,
  })  : _scope = scope,
        _loader = loader {
    _scope.addListener(_ownerChanged);
  }

  static Future<Map<String, SpeakingTopicCompletion>?> _load(UserLease lease) =>
      SpeakingCompletionStore(expectedLease: lease).readVerifiedForecastTopicCoverage();

  final UserScope _scope;
  final SpeakingTopicCoverageLoader _loader;
  UserLease? _lease;
  Map<String, SpeakingTopicCompletion>? _topics;
  SpeakingTopicProgressState _state = SpeakingTopicProgressState.unknown;
  bool _disposed = false;
  bool _started = false;
  int _epoch = 0;

  SpeakingTopicProgressState get state => _lease?.isCurrent == true
      ? _state
      : SpeakingTopicProgressState.unknown;

  SpeakingTopicCompletion? topic(String id) =>
      state == SpeakingTopicProgressState.ready ? (_topics?[id]) : null;

  Future<void> refresh() async {
    if (_disposed) return;
    _started = true;
    final lease = _scope.capture();
    final request = ++_epoch;
    _lease = lease;
    _topics = null;
    _state = lease.owner == null
        ? SpeakingTopicProgressState.unknown
        : SpeakingTopicProgressState.loading;
    notifyListeners();
    if (lease.owner == null) return;
    bool current() => !_disposed && request == _epoch && lease.isCurrent;
    try {
      final data = await _loader(lease);
      if (!current()) return;
      _topics = data == null ? null : Map.unmodifiable(data);
      _state = data == null
          ? SpeakingTopicProgressState.unknown
          : SpeakingTopicProgressState.ready;
    } catch (_) {
      if (!current()) return;
      _topics = null;
      _state = SpeakingTopicProgressState.error;
    }
    if (current()) notifyListeners();
  }

  void _ownerChanged() {
    if (_disposed || !_started || _lease?.isCurrent == true) return;
    // refresh synchronously clears any old result before awaiting storage.
    unawaited(refresh());
  }

  @override
  void dispose() {
    _disposed = true;
    _epoch++;
    _scope.removeListener(_ownerChanged);
    super.dispose();
  }
}
