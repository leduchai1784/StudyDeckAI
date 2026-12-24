import '../core/storage/user_scoped_storage.dart';
import '../features/grammar/data/grammar_lessons_repository.dart';
import 'flashcard_progress_service.dart';
import 'roadmap_preferences_service.dart';
import 'study_time_service.dart';

class RoadmapDailyGoalSummary {
  final int completedLessons;
  final DailyStudyTime studyTime;
  double get progressPercent => studyTime.fraction;
  String get timeGoalLabel => studyTime.goalMinutes == null
      ? 'Chưa chọn thời lượng'
      : '${studyTime.goalMinutes} phút';
  final String subtitle;
  final String nextLessonId;
  final String nextLessonTitle;
  final String nextLessonRoute;

  const RoadmapDailyGoalSummary({
    required this.completedLessons,
    required this.studyTime,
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
      final time = await StudyTimeLedger().today(goalMinutes: minutes);
      final completed = await getTodayCompletedLessonsCount();
      final subtitle = minutes == null
          ? 'Bạn chưa chọn mục tiêu thời gian học.'
          : time.fraction >= 1
              ? 'Bạn đã đạt mục tiêu $minutes phút học hôm nay!'
              : 'Thời gian học thực tế được cộng dồn từ các bài đã mở.';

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
        completedLessons: completed,
        studyTime: time,
        subtitle: subtitle,
        nextLessonId: nextId,
        nextLessonTitle: nextTitle,
        nextLessonRoute: nextRoute,
      );
    });
  }
}
