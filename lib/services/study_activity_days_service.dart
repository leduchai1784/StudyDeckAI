import '../core/storage/user_scoped_storage.dart';
import 'flashcard_progress_service.dart';
import 'study_time_service.dart';

/// One consistent view of activity-day evidence, independent from scores or
/// completion counts. No migration or write to either source ledger.
class StudyActivityDaysSnapshot {
  StudyActivityDaysSnapshot(Set<String> days, this.streak)
      : days = Set.unmodifiable(days);

  final Set<String> days;
  final int streak;
}

class StudyActivityDaysService {
  StudyActivityDaysService({DateTime Function()? now})
      : _now = now ?? DateTime.now;

  final DateTime Function() _now;
  final _storage = UserScopedStorage();

  Future<StudyActivityDaysSnapshot> load() => _storage.run(() async {
        // The enclosing scoped transaction gives both nested reads exactly
        // the same committed owner snapshot. Freeze the local civil day so
        // a read crossing midnight cannot disagree on the date or streak.
        final now = _now();
        final prior = FlashcardProgressService(now: () => now);
        final measured = StudyTimeLedger(now: () => now);
        final legacyDays = await prior.getActiveStudyDates();
        final measuredDays = await measured.recordedDays();
        final days = {
          for (final day in legacyDays)
            if (StudyTimeLedger.isRecordedDay(day, now)) day,
          ...measuredDays,
        };
        return StudyActivityDaysSnapshot(
            days, prior.calculateRealTimeStreak(days));
      });
}
