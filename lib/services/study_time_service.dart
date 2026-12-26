import '../core/storage/user_scope.dart';
import '../core/storage/user_scoped_storage.dart';
import 'package:flutter/foundation.dart';

/// Today's time is measured on this device, not inferred from a lesson count
/// or catalog duration. Retain sub-minute values so short activities add up.
class DailyStudyTime {
  const DailyStudyTime({this.milliseconds = 0, this.goalMinutes});
  final int milliseconds;
  final int? goalMinutes;
  int get wholeMinutes => milliseconds ~/ Duration.millisecondsPerMinute;

  /// Optional remaining time hint; never a limit on lesson duration or access.
  /// Round up the final partial minute so a non-zero remainder stays usable.
  int? get remainingMinutes {
    final goal = goalMinutes;
    if (goal == null || goal <= 0) return null;
    final remaining = goal * Duration.millisecondsPerMinute - milliseconds;
    return remaining <= 0
        ? 0
        : (remaining + Duration.millisecondsPerMinute - 1) ~/
            Duration.millisecondsPerMinute;
  }

  double get fraction {
    final goal = goalMinutes;
    return goal == null || goal <= 0
        ? 0
        : (milliseconds / (goal * Duration.millisecondsPerMinute))
            .clamp(0.0, 1.0)
            .toDouble();
  }

  String get label => goalMinutes == null
      ? '$wholeMinutes phút'
      : '$wholeMinutes/$goalMinutes phút';
}

/// Account-scoped local durable ledger. Existing lesson and progress records
/// are not migrated into it: inferred minutes are not observed time.
class StudyTimeLedger {
  StudyTimeLedger({UserScope? scope, DateTime Function()? now})
      : _storage = UserScopedStorage(scope: scope),
        _now = now ?? DateTime.now;

  final UserScopedStorage _storage;
  final DateTime Function() _now;
  UserLease get lease => _storage.lease;
  static const _prefix = 'studydeck_active_study_ms_v1_';
  static final _changes = ValueNotifier<int>(0);
  static Listenable get changes => _changes;
  String get currentDateKey => dateKey(_now());

  /// The next local civil day may begin in less or more than 24 hours.
  /// This is a display deadline only, not a source of measured duration.
  Duration get untilNextLocalDate {
    final now = _now().toLocal();
    final next = DateTime(now.year, now.month, now.day + 1);
    return next.difference(now);
  }

  /// Keep an already-open Home/Profile display honest after a local midnight.
  /// No activity or time is written by refreshing the display.
  void refreshDisplay() {
    if (lease.isCurrent && lease.owner != null) _changes.value++;
  }

  static String dateKey(DateTime time) {
    final d = time.toLocal();
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  Future<DailyStudyTime> today({int? goalMinutes}) => _storage.run(() async {
        final prefs = await _storage.open();
        return DailyStudyTime(
            milliseconds: prefs.getInt('$_prefix${dateKey(_now())}') ?? 0,
            goalMinutes: goalMinutes);
      });

  /// Check a stored local civil date without accepting DateTime's normalization
  /// of invalid dates such as 2026-02-30 or any future day.
  static bool isRecordedDay(String day, DateTime now) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}
  /// deltas on failed saves, and cannot write with an expired account lease.
  Future<void> add(Map<String, int> deltas) async {
    if (deltas.isEmpty) return;
    for (final entry in deltas.entries) {
      if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(entry.key) ||
          entry.value <= 0) {
        throw ArgumentError('Invalid study interval');
      }
    }
    await _storage.run(() async {
      final prefs = await _storage.open();
      for (final entry in deltas.entries) {
        final key = '$_prefix${entry.key}';
        final prior = prefs.getInt(key) ?? 0;
        await prefs.setInt(key, prior + entry.value);
      }
    });
    lease.validate();
    _changes.value++;
  }
}

/// Counts only monotonic elapsed time while a learning route is foregrounded
/// and recently active. The wall clock assigns days, never creates duration.
/// A long unexplained sampling gap (e.g. suspended browser) or a clock jump
/// is conservatively omitted rather than fabricated.
class StudyTimeMeter {
  StudyTimeMeter({
    required this.elapsedMilliseconds,
    required this.wallNow,
    this.idleLimit = const Duration(minutes: 5),
    this.maxSampleGap = const Duration(seconds: 30),
  });

  final int Function() elapsedMilliseconds;
  final DateTime Function() wallNow;
  final Duration idleLimit;
  final Duration maxSampleGap;

  int? _lastMs;
  DateTime? _lastWall;
  int? _lastInteraction;
  bool _learning = false;
  bool _foreground = false;

  Map<String, int> sample() {
    final now = elapsedMilliseconds();
    final wall = wallNow().toLocal();
    final previous = _lastMs;
    final before = _lastWall;
    _lastMs = now;
    _lastWall = wall;
    final interaction = _lastInteraction;
    if (!_learning || !_foreground ||
        previous == null || before == null || interaction == null) {
      return {};
    }
    final elapsed = now - previous;
    if (elapsed == 0) return {};
    if (elapsed < 0 || elapsed > maxSampleGap.inMilliseconds ||
        (wall.difference(before).inMilliseconds - elapsed).abs() > 2000) {
      // Reset the baseline without inventing elapsed activity.
      _lastInteraction = null;
      return {};
    }
    final end = now < interaction + idleLimit.inMilliseconds
        ? now
        : interaction + idleLimit.inMilliseconds;
    if (end <= previous) return {};
    final amount = end - previous;
    final endWall = wall.subtract(Duration(milliseconds: now - end));
    var startWall = endWall.subtract(Duration(milliseconds: amount));
    var remaining = amount;
    final result = <String, int>{};
    while (remaining > 0) {
      final nextMidnight =
          DateTime(startWall.year, startWall.month, startWall.day + 1);
      final untilMidnight = nextMidnight.difference(startWall).inMilliseconds;
      // Civil dates can have different lengths across daylight saving changes.
      final credit = untilMidnight > 0 && untilMidnight < remaining
          ? untilMidnight
          : remaining;
      final day = StudyTimeLedger.dateKey(startWall);
      result[day] = (result[day] ?? 0) + credit;
      remaining -= credit;
      startWall = startWall.add(Duration(milliseconds: credit));
    }
    return result;
  }

  Map<String, int> learning(bool value, {
    bool restart = false,
    bool startOnEnter = true,
  }) {
    final credit = sample();
    if (value == _learning && !restart) return credit;
    _learning = value;
    _lastInteraction = value && _foreground && startOnEnter ? _lastMs : null;
    return credit;
  }

  Map<String, int> foreground(bool value) {
    final credit = sample();
    if (value == _foreground) return credit;
    _foreground = value;
    // Resume is not evidence of learning until the person interacts again.
    _lastInteraction = null;
    return credit;
  }

  Map<String, int> interaction() {
    final credit = sample();
    if (_learning && _foreground) _lastInteraction = _lastMs;
    return credit;
  }

  bool get isForeground => _foreground;
  bool get isTracking => _learning && _foreground;
}
).hasMatch(day)) return false;
    final parsed = DateTime.tryParse(day);
    return parsed != null &&
        parsed.year >= 1 &&
        dateKey(parsed) == day &&
        day.compareTo(dateKey(now)) <= 0;
  }

  /// Positive, actually persisted foreground study time is evidence of a
  /// study day, not of completing a lesson or achieving a time goal.
  /// A malformed individual duration is not valid evidence. Other storage
  /// errors (including a stale owner) still propagate.
  Future<Set<String>> recordedDays() => _storage.run(() async {
        final prefs = await _storage.open();
        final now = _now();
        final result = <String>{};
        for (final key in prefs.getKeys()) {
          if (!key.startsWith(_prefix)) continue;
          final day = key.substring(_prefix.length);
          if (!isRecordedDay(day, now)) continue;
          try {
            final duration = prefs.getInt(key);
            if (duration != null && duration > 0) result.add(day);
          } on TypeError {
            // Never count a string, double or other corrupt duration.
          }
        }
        return Set.unmodifiable(result);
      });

  /// Apply each sampled interval only once. The caller retains uncommitted
  /// deltas on failed saves, and cannot write with an expired account lease.
  Future<void> add(Map<String, int> deltas) async {
    if (deltas.isEmpty) return;
    for (final entry in deltas.entries) {
      if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(entry.key) ||
          entry.value <= 0) {
        throw ArgumentError('Invalid study interval');
      }
    }
    await _storage.run(() async {
      final prefs = await _storage.open();
      for (final entry in deltas.entries) {
        final key = '$_prefix${entry.key}';
        final prior = prefs.getInt(key) ?? 0;
        await prefs.setInt(key, prior + entry.value);
      }
    });
    lease.validate();
    _changes.value++;
  }
}

/// Counts only monotonic elapsed time while a learning route is foregrounded
/// and recently active. The wall clock assigns days, never creates duration.
/// A long unexplained sampling gap (e.g. suspended browser) or a clock jump
/// is conservatively omitted rather than fabricated.
class StudyTimeMeter {
  StudyTimeMeter({
    required this.elapsedMilliseconds,
    required this.wallNow,
    this.idleLimit = const Duration(minutes: 5),
    this.maxSampleGap = const Duration(seconds: 30),
  });

  final int Function() elapsedMilliseconds;
  final DateTime Function() wallNow;
  final Duration idleLimit;
  final Duration maxSampleGap;

  int? _lastMs;
  DateTime? _lastWall;
  int? _lastInteraction;
  bool _learning = false;
  bool _foreground = false;

  Map<String, int> sample() {
    final now = elapsedMilliseconds();
    final wall = wallNow().toLocal();
    final previous = _lastMs;
    final before = _lastWall;
    _lastMs = now;
    _lastWall = wall;
    final interaction = _lastInteraction;
    if (!_learning || !_foreground ||
        previous == null || before == null || interaction == null) {
      return {};
    }
    final elapsed = now - previous;
    if (elapsed == 0) return {};
    if (elapsed < 0 || elapsed > maxSampleGap.inMilliseconds ||
        (wall.difference(before).inMilliseconds - elapsed).abs() > 2000) {
      // Reset the baseline without inventing elapsed activity.
      _lastInteraction = null;
      return {};
    }
    final end = now < interaction + idleLimit.inMilliseconds
        ? now
        : interaction + idleLimit.inMilliseconds;
    if (end <= previous) return {};
    final amount = end - previous;
    final endWall = wall.subtract(Duration(milliseconds: now - end));
    var startWall = endWall.subtract(Duration(milliseconds: amount));
    var remaining = amount;
    final result = <String, int>{};
    while (remaining > 0) {
      final nextMidnight =
          DateTime(startWall.year, startWall.month, startWall.day + 1);
      final untilMidnight = nextMidnight.difference(startWall).inMilliseconds;
      // Civil dates can have different lengths across daylight saving changes.
      final credit = untilMidnight > 0 && untilMidnight < remaining
          ? untilMidnight
          : remaining;
      final day = StudyTimeLedger.dateKey(startWall);
      result[day] = (result[day] ?? 0) + credit;
      remaining -= credit;
      startWall = startWall.add(Duration(milliseconds: credit));
    }
    return result;
  }

  Map<String, int> learning(bool value, {
    bool restart = false,
    bool startOnEnter = true,
  }) {
    final credit = sample();
    if (value == _learning && !restart) return credit;
    _learning = value;
    _lastInteraction = value && _foreground && startOnEnter ? _lastMs : null;
    return credit;
  }

  Map<String, int> foreground(bool value) {
    final credit = sample();
    if (value == _foreground) return credit;
    _foreground = value;
    // Resume is not evidence of learning until the person interacts again.
    _lastInteraction = null;
    return credit;
  }

  Map<String, int> interaction() {
    final credit = sample();
    if (_learning && _foreground) _lastInteraction = _lastMs;
    return credit;
  }

  bool get isForeground => _foreground;
  bool get isTracking => _learning && _foreground;
}
