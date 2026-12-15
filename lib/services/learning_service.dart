import '../core/storage/user_scope.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/constants/supabase_tables.dart';
import '../core/network/supabase_service.dart';
import '../models/course.dart';
import '../models/lesson.dart';

class LearningService {
  final UserLease _lease = UserScope.instance.capture();
  String _owner([String? requested]) {
    _lease.validate(writing: true);
    if (requested != null && requested != _lease.owner) {
      throw const UserScopeException();
    }
    return _lease.owner!;
  }

  final SupabaseClient _client = SupabaseService.instance.client;

  // Fetch all courses
  Future<List<CourseModel>> fetchCourses() async {
    final response = await _client
        .from(SupabaseTables.courses)
        .select()
        .order('created_at', ascending: true);

    return (response as List)
        .map((json) => CourseModel.fromJson(json))
        .toList();
  }

  // Fetch lessons by course ID
  Future<List<LessonModel>> fetchLessons(String courseId) async {
    final response = await _client
        .from(SupabaseTables.lessons)
        .select()
        .eq('course_id', courseId)
        .order('order_index', ascending: true);

    return (response as List)
        .map((json) => LessonModel.fromJson(json))
        .toList();
  }

  // Record learning activity log
  Future<void> logActivity({
    required String userId,
    required String activityType,
    String? referenceId,
    int? durationSeconds,
    bool? isCorrect,
  }) async {
    final owner = _owner(userId);
    if (isCorrect != null) {
      throw ArgumentError(
          'Correctness must come from server assessment results.');
    }
    await _client.from(SupabaseTables.learningLogs).insert({
      'user_id': owner,
      'activity_type': activityType,
      'reference_id': referenceId,
      'duration_seconds': durationSeconds,
    });
    _lease.validate();
  }
}
