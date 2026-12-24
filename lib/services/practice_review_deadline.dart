import 'dart:async';

/// One monotonic end-to-end budget for the optional review, not per-request
/// timeouts. In-flight public catalog reads may finish, but a timeout never
/// starts a later page, another source, or publishes a late suggestion.
class PracticeReviewDeadline {
  PracticeReviewDeadline(this.limit, {Duration Function()? monotonicNow})
      : _monotonicNow = monotonicNow ?? _systemClock() {
    _started = _monotonicNow();
  }

  final Duration limit;
  final Duration Function() _monotonicNow;
  late final Duration _started;
  bool _timedOut = false;

  static Duration Function() _systemClock() {
    final clock = Stopwatch()..start();
    return () => clock.elapsed;
  }

  Duration get remaining => limit - (_monotonicNow() - _started);
  bool get expired => _timedOut || remaining <= Duration.zero;

  Future<T> run<T>(Future<T> Function() start) {
    final budget = remaining;
    if (_timedOut || budget <= Duration.zero) {
      _timedOut = true;
      throw TimeoutException('Vocabulary review deadline');
    }
    // A timer can fire just before the monotonic stopwatch reaches the exact
    // deadline (timer precision differs). Its expiry is terminal regardless
    // of the next clock sample; no later source or page may begin.
    return start().timeout(budget, onTimeout: () {
      _timedOut = true;
      throw TimeoutException('Vocabulary review deadline');
    });
  }
}
