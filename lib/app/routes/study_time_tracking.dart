import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/study_time_service.dart';

/// Explicit marker only for screens where a lesson or assessment is open.
/// Catalogs, navigation hubs, settings, and account screens are not study.
const activeStudyRouteName = '/studydeck/active-study';
const activeStudyRouteSettings = RouteSettings(name: activeStudyRouteName);

class StudyTimeNavigatorObserver extends NavigatorObserver {
  final ValueNotifier<bool> active = ValueNotifier(false);

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    super.didChangeTop(topRoute, previousTopRoute);
    active.value = topRoute.settings.name == activeStudyRouteName;
  }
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
  });

  final ValueListenable<bool> active;
  final Widget child;
  final StudyTimeLedger? ledger;
  final StudyTimeMeter? meter;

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
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _ledger = widget.ledger ?? StudyTimeLedger();
    _meter = widget.meter ??
        StudyTimeMeter(
            elapsedMilliseconds: () => _clock.elapsedMilliseconds,
            wallNow: DateTime.now);
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_onKey);
    widget.active.addListener(_routeChanged);
    _collect(_meter.foreground(
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed));
    _routeChanged();
  }

  @override
  void didUpdateWidget(covariant StudyTimeTracking oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.active, widget.active)) {
      oldWidget.active.removeListener(_routeChanged);
      widget.active.addListener(_routeChanged);
      _collect(_meter.learning(false));
      _routeChanged();
    }
  }

  void _collect(Map<String, int> credit) {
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

  void _routeChanged() {
    _collect(_meter.learning(widget.active.value));
    _refreshTimer();
    unawaited(_flush());
  }

  void _refreshTimer() {
    if (_meter.isTracking && _ledger.lease.isCurrent &&
        _ledger.lease.owner != null) {
      _timer ??= Timer.periodic(const Duration(seconds: 10), (_) {
        _collect(_meter.sample());
        unawaited(_flush());
      });
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _interaction() => _collect(_meter.interaction());

  bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent || event is KeyRepeatEvent) _interaction();
    return false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _collect(_meter.foreground(state == AppLifecycleState.resumed));
    _refreshTimer();
    unawaited(_flush());
  }

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _interaction(),
        onPointerMove: (_) => _interaction(),
        onPointerSignal: (_) => _interaction(),
        child: widget.child,
      );

  @override
  void dispose() {
    widget.active.removeListener(_routeChanged);
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_onKey);
    _timer?.cancel();
    _collect(_meter.learning(false));
    unawaited(_flush());
    _clock.stop();
    super.dispose();
  }
}
