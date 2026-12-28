import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/storage/user_scope.dart';
import '../../services/study_time_service.dart';

/// Explicit marker only for screens where a lesson or assessment is open.
/// Catalogs, navigation hubs, settings, and account screens are not study.
const activeStudyRouteName = '/studydeck/active-study';
const activeStudyRouteSettings = RouteSettings(name: activeStudyRouteName);
// A chat opened without an input event is not yet an active learning session.
const activeStudyInteractionRouteName = '/studydeck/active-study-input';
const activeStudyInteractionRouteSettings =
    RouteSettings(name: activeStudyInteractionRouteName);

class StudyTimeNavigatorObserver extends NavigatorObserver {
  final ValueNotifier<bool> active = ValueNotifier(false);
  final ValueNotifier<int> revision = ValueNotifier(0);
  final _phases = <Route<dynamic>, bool>{};
  Route<dynamic>? _topRoute;
  final _playbackListeners = <void Function(UserLease)>{};

  bool _reportPlayback(Route<dynamic> route, UserLease lease) {
    if (!identical(route, _topRoute) || !active.value ||
        !lease.isCurrent || lease.owner == null) {
      return false;
    }
    for (final listener in List.of(_playbackListeners)) {
      listener(lease);
    }
    return true;
  }

  bool get needsInputOnEnter =>
      _topRoute?.settings.name == activeStudyInteractionRouteName;

  void _publish({bool changedRoute = false}) {
    final top = _topRoute;
    final nowActive = top != null && (_phases[top] ??
        (top.settings.name == activeStudyRouteName || needsInputOnEnter));
    final changed = active.value != nowActive;
    active.value = nowActive;
    if (changed || changedRoute) revision.value++;
  }

  void _setPhase(Route<dynamic> route, bool value) {
    _phases[route] = value;
    if (identical(route, _topRoute)) _publish();
  }

  void _clearPhase(Route<dynamic> route) {
    _phases.remove(route);
    if (identical(route, _topRoute)) _publish();
  }

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    super.didChangeTop(topRoute, previousTopRoute);
    _topRoute = topRoute;
    _publish(changedRoute: true);
  }
}

/// A catalog that changes into real learning content inside its same route
/// (e.g. IPA, reading preview) must explicitly announce that phase, rather
/// than count the entire catalog. Covered or inactive routes remain excluded.
class StudyTimeRoutePhase extends StatefulWidget {
  const StudyTimeRoutePhase({
    super.key,
    required this.active,
    required this.child,
  });
  final bool active;
  final Widget child;

  /// Media activity is a heartbeat only, never a duration credit. The caller
  /// must verify accepted current playback with actual advancing positions.
  /// Covered, background and stale-owner routes cannot renew the idle meter.
  static bool reportPlaybackActivity(BuildContext context, UserLease lease) {
    if (!context.mounted || !lease.isCurrent || lease.owner == null ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return false;
    }
    final observer = context
        .getInheritedWidgetOfExactType<_StudyObserverScope>()?.observer;
    final route = ModalRoute.of(context);
    return observer != null && route != null &&
        observer._reportPlayback(route, lease);
  }

  @override
  State<StudyTimeRoutePhase> createState() => _StudyTimeRoutePhaseState();
}

class _StudyTimeRoutePhaseState extends State<StudyTimeRoutePhase> {
  StudyTimeNavigatorObserver? _observer;
  ModalRoute<dynamic>? _route;

  void _detach() {
    final route = _route;
    if (route != null) _observer?._clearPhase(route);
    _observer = null;
    _route = null;
  }

  void _publish() {
    final route = _route;
    if (route != null) _observer?._setPhase(route, widget.active);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final observer = context.dependOnInheritedWidgetOfExactType<_StudyObserverScope>()?.observer;
    final route = ModalRoute.of(context);
    if (!identical(_observer, observer) || !identical(_route, route)) {
      _detach();
      _observer = observer;
      _route = route;
      _publish();
    }
  }

  @override
  void didUpdateWidget(covariant StudyTimeRoutePhase oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _publish();
  }

  @override
  Widget build(BuildContext context) => widget.child;

  @override
  void dispose() {
    _detach();
    super.dispose();
  }
}

class _StudyObserverScope extends InheritedWidget {
  const _StudyObserverScope({required this.observer, required super.child});
  final StudyTimeNavigatorObserver? observer;
  @override
  bool updateShouldNotify(_StudyObserverScope oldWidget) =>
      !identical(observer, oldWidget.observer);
}

/// Exactly one tracker per account's app root. A normal push, modal or tab
/// selection cannot leave a covered learning screen counting in the background.
class StudyTimeTracking extends StatefulWidget {
  const StudyTimeTracking({
    super.key,
    required this.active,
    required this.child,
    this.ledger,
    this.meter,
    this.observer,
  });

  final ValueListenable<bool> active;
  final Widget child;
  final StudyTimeLedger? ledger;
  final StudyTimeMeter? meter;
  final StudyTimeNavigatorObserver? observer;

  @override
  State<StudyTimeTracking> createState() => _StudyTimeTrackingState();
}

class _StudyTimeTrackingState extends State<StudyTimeTracking>
    with WidgetsBindingObserver {
  final _clock = Stopwatch()..start();
  late final StudyTimeLedger _ledger;
  late final StudyTimeMeter _meter;
  final _pending = <String, int>{};
  Timer? _timer;
  Timer? _dateTimer;
  bool _saving = false;
  String? _displayDay;
  int _lastMotionMs = -1000;
  int _lastTextPulseMs = -1000;
  TextEditingController? _focusedController;
  Listenable get _signal => widget.observer?.revision ?? widget.active;

  @override
  void initState() {
    super.initState();
    _ledger = widget.ledger ?? StudyTimeLedger();
    _displayDay = _ledger.currentDateKey;
    _meter = widget.meter ??
        StudyTimeMeter(
            elapsedMilliseconds: () => _clock.elapsedMilliseconds,
            wallNow: DateTime.now);
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_onKey);
    FocusManager.instance.addListener(_refreshEditorBinding);
    _signal.addListener(_routeChanged);
    widget.observer?._playbackListeners.add(_playbackInteraction);
    _collect(_meter.foreground(
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed));
    _routeChanged();
  }

  @override
  void didUpdateWidget(covariant StudyTimeTracking oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.observer, widget.observer)) {
      oldWidget.observer?._playbackListeners.remove(_playbackInteraction);
      widget.observer?._playbackListeners.add(_playbackInteraction);
    }
    final oldSignal = oldWidget.observer?.revision ?? oldWidget.active;
    if (!identical(oldSignal, _signal)) {
      oldSignal.removeListener(_routeChanged);
      _signal.addListener(_routeChanged);
      _collect(_meter.learning(false));
      _routeChanged();
    }
  }

  void _collect(Map<String, int> credit) {
    if (credit.isEmpty) return;
    if (!_ledger.lease.isCurrent || _ledger.lease.owner == null) {
      _pending.clear();
      return;
    }
    for (final item in credit.entries) {
      _pending[item.key] = (_pending[item.key] ?? 0) + item.value;
    }
  }

  Future<void> _flush() async {
    if (_saving || _pending.isEmpty || !_ledger.lease.isCurrent ||
        _ledger.lease.owner == null) {
      return;
    }
    _saving = true;
    final batch = Map<String, int>.from(_pending);
    _pending.clear();
    var committed = false;
    try {
      await _ledger.add(batch);
      committed = true;
    } catch (_) {
      // A failed write is not charged to the learner and does not change
      // the displayed total. Retain the deltas for the next valid attempt.
      _collect(batch);
    } finally {
      _saving = false;
      if (committed && _pending.isNotEmpty && _ledger.lease.isCurrent) {
        unawaited(_flush());
      }
    }
  }

  void _checkDate() {
    final day = _ledger.currentDateKey;
    if (day == _displayDay) return;
    _displayDay = day;
    scheduleMicrotask(() {
      if (mounted) _ledger.refreshDisplay();
    });
  }

  void _routeChanged() {
    _checkDate();
    _collect(_meter.learning(widget.active.value,
        restart: widget.observer != null,
        startOnEnter: widget.observer?.needsInputOnEnter != true));
    _refreshEditorBinding();
    _refreshTimer();
    unawaited(_flush());
  }

  // Home and Profile are not study routes and have no sampling timer. A
  // visible, untouched screen must still stop displaying yesterday's total.
  // Recheck periodically in case the civil clock/timezone changes, and wake
  // at local midnight when it is sooner. Retry already observed pending
  // deltas after a transient local write failure, never sample new activity.
  void _refreshDateTimer() {
    final lease = _ledger.lease;
    if (!_meter.isForeground || !lease.isCurrent || lease.owner == null) {
      _dateTimer?.cancel();
      _dateTimer = null;
      return;
    }
    if (_dateTimer != null) return;
    const maxWait = Duration(minutes: 1);
    final untilDate = _ledger.untilNextLocalDate;
    final delay = untilDate <= Duration.zero
        ? const Duration(seconds: 1)
        : untilDate < maxWait
            ? untilDate
            : maxWait;
    _dateTimer = Timer(delay, () {
      _dateTimer = null;
      if (!mounted || !_meter.isForeground || !lease.isCurrent ||
          lease.owner == null) {
        return;
      }
      _checkDate();
      if (_pending.isNotEmpty) unawaited(_flush());
      _refreshDateTimer();
    });
  }

  void _refreshTimer() {
    _refreshDateTimer();
    if (_meter.isTracking && _ledger.lease.isCurrent &&
        _ledger.lease.owner != null) {
      _timer ??= Timer.periodic(const Duration(seconds: 10), (_) {
        _checkDate();
        _collect(_meter.sample());
        unawaited(_flush());
      });
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _playbackInteraction(UserLease source) {
    final lease = _ledger.lease;
    if (!identical(source.scope, lease.scope) ||
        source.owner != lease.owner || source.generation != lease.generation ||
        source.owner == null || !source.isCurrent || !lease.isCurrent ||
        !_meter.isTracking) {
      return;
    }
    _interaction();
  }

  void _interaction() {
    _checkDate();
    if (_meter.isTracking) _collect(_meter.interaction());
  }

  // Pointer hover, touch motion and wheel events can arrive many times
  // per frame. A bounded heartbeat is sufficient to extend the idle timer.
  void _motion() {
    final now = _clock.elapsedMilliseconds;
    if (now - _lastMotionMs < 250) return;
    _lastMotionMs = now;
    _interaction();
  }

  // Soft keyboards send editing changes through EditableText rather than
  // hardware KeyEvents. Observe only the focused controller's notifications,
  // not its contents, selection or values. Focus alone never extends time.
  void _refreshEditorBinding() {
    TextEditingController? next;
    if (_meter.isTracking && _ledger.lease.isCurrent &&
        _ledger.lease.owner != null) {
      final context = FocusManager.instance.primaryFocus?.context;
      if (context != null && context.mounted) {
        try {
          final focusWidget = context.widget;
          final editor = focusWidget is EditableText
              ? focusWidget
              : context.findAncestorWidgetOfExactType<EditableText>();
          next = editor?.controller;
        } catch (_) {
          // The focused element may be deactivating during a route change.
        }
      }
    }
    if (identical(_focusedController, next)) return;
    _focusedController?.removeListener(_editorChanged);
    _focusedController = next;
    _lastTextPulseMs = -1000;
    try {
      _focusedController?.addListener(_editorChanged);
    } catch (_) {
      // A controller disposed in the same route transition is not usable.
      _focusedController = null;
    }
  }

  void _editorChanged() {
    final now = _meter.elapsedMilliseconds();
    if (now - _lastTextPulseMs < 250) return;
    _lastTextPulseMs = now;
    _interaction();
  }

  bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent || event is KeyRepeatEvent) _interaction();
    return false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _checkDate();
    _collect(_meter.foreground(state == AppLifecycleState.resumed));
    _refreshEditorBinding();
    _refreshTimer();
    unawaited(_flush());
  }

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _interaction(),
        onPointerMove: (_) => _motion(),
        onPointerSignal: (_) => _motion(),
        onPointerHover: (_) => _motion(),
        child: _StudyObserverScope(observer: widget.observer, child: widget.child),
      );

  @override
  void dispose() {
    _signal.removeListener(_routeChanged);
    widget.observer?._playbackListeners.remove(_playbackInteraction);
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_onKey);
    FocusManager.instance.removeListener(_refreshEditorBinding);
    _focusedController?.removeListener(_editorChanged);
    _focusedController = null;
    _timer?.cancel();
    _dateTimer?.cancel();
    _collect(_meter.learning(false));
    unawaited(_flush());
    _clock.stop();
    super.dispose();
  }
}
