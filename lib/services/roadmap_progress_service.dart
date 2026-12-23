import 'dart:math';

import '../core/storage/user_scoped_storage.dart';
import '../features/grammar/data/grammar_lessons_repository.dart';
import 'flashcard_progress_service.dart';
import 'roadmap_preferences_service.dart';

class RoadmapDailyGoalSummary {
  final int targetLessons;
  final int completedLessons;
  final int remainingLessons;
  final double progressPercent;
  final String timeGoalLabel;
  final String subtitle;
  final String nextLessonId;
  final String nextLessonTitle;
  final String nextLessonRoute;

  const RoadmapDailyGoalSummary({
    required this.targetLessons,
    required this.completedLessons,
    required this.remainingLessons,
    required this.progressPercent,
    required this.timeGoalLabel,
    required this.subtitle,
    required this.nextLessonId,
    required this.nextLessonTitle,
    required this.nextLessonRoute,
  });
}

class RoadmapProgressService {
  final UserScopedStorage _storage = UserScopedStorage();

  RoadmapProgressService();

  final _preferences = RoadmapPreferencesService();
  final FlashcardProgressService _flashcardProgressService =
      FlashcardProgressService();

  static const String _completedLessonsPrefix =
      'studydeck_completed_lessons_v1_';
  static const String _allCompletedLessonsKey =
      'studydeck_all_completed_lessons_v1';

  static String _todayKey() {
    final now = DateTime.now();
    return '$_completedLessonsPrefix${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  Future<List<String>> getTodayCompletedLessonIds() async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      return prefs.getStringList(_todayKey()) ?? [];
    });
  }

  Future<int> getTodayCompletedLessonsCount() async {
    return _storage.run(() async {
      final list = await getTodayCompletedLessonIds();
      return list.where((id) => id != 'sample_a2_comparatives').length;
    });
  }

  Future<Set<String>> getAllCompletedLessonIds() async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final list = prefs.getStringList(_allCompletedLessonsKey) ?? [];
      return list.toSet();
    });
  }

  Future<void> recordLessonCompleted(
    String lessonId, {
    int durationMinutes = 15,
    String? lessonTitle,
    bool countForDailyGoal = true,
  }) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final today = await getTodayCompletedLessonIds();

      if (countForDailyGoal && !today.contains(lessonId)) {
        today.add(lessonId);
        await prefs.setStringList(_todayKey(), today);
      }

      final all = await getAllCompletedLessonIds();
      if (!all.contains(lessonId)) {
        all.add(lessonId);
        await prefs.setStringList(_allCompletedLessonsKey, all.toList());
      }

      // Trigger streak & active study date update
      await _flashcardProgressService.recordTodayStudyActivity();
    });
  }

  Future<RoadmapDailyGoalSummary> getDailyGoalSummary({
    bool includeNextLesson = true,
    RoadmapPreferences? preferences,
  }) async {
    return _storage.run(() async {
      final minutes = (preferences ?? await _preferences.load()).minutes;
      // Keep the existing lesson-count goal conversion (not measured time).
      final target =
          minutes == null ? 0 : (minutes < 15 ? 1 : (minutes < 30 ? 2 : 3));
      final completed = await getTodayCompletedLessonsCount();
      final remaining = max(0, target - completed);
      final percent = target > 0 ? (completed / target).clamp(0.0, 1.0) : 0.0;
      final timeLabel =
          minutes == null ? 'Chưa chọn thời lượng' : '$minutes phút';

      String subtitle;
      if (target == 0) {
        subtitle = 'Bạn chưa chọn mục tiêu thời gian học.';
      } else if (completed >= target) {
        subtitle =
            '🎉 Tuyệt vời! Bạn đã hoàn thành mục tiêu $target bài học hôm nay!';
      } else {
        subtitle =
            'Còn $remaining bài học lộ trình nữa để hoàn thành mục tiêu $timeLabel!';
      }

      // Determine next roadmap lesson
      final allCompleted = await getAllCompletedLessonIds();
      final grammarLessons = includeNextLesson
          ? await GrammarLessonsRepository.instance.getAllLessons()
          : const [];

      String nextId = '';
      String nextTitle = '';
      String nextRoute = '/learning';

      for (final l in grammarLessons) {
        if (!allCompleted.contains(l.id)) {
          nextId = l.id;
          nextTitle = l.title;
          nextRoute = '/grammar/lesson';
          break;
        }
      }

      return RoadmapDailyGoalSummary(
        targetLessons: target,
        completedLessons: completed,
        remainingLessons: remaining,
        progressPercent: percent,
        timeGoalLabel: timeLabel,
        subtitle: subtitle,
        nextLessonId: nextId,
        nextLessonTitle: nextTitle,
        nextLessonRoute: nextRoute,
      );
    });
  }
}
