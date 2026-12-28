import 'package:flutter/foundation.dart' show kDebugMode, visibleForTesting;
import '../models/grammar_lesson_model.dart';
import '../../../services/cloud_learning_catalog.dart';

class GrammarLessonsRepository {
  static final GrammarLessonsRepository instance = GrammarLessonsRepository._();
  GrammarLessonsRepository._();

  List<GrammarLessonModel>? _cachedLessons;

  /// Explicit repository fixture for historical widget regression tests.
  /// Not an asset fallback; release builds always read Cloud.
  @visibleForTesting
  static Future<List<Map<String, dynamic>>> Function()? fixtureLoaderForTesting;

  /// Đọc danh mục bài học từ Supabase (có cache), không thay bằng bài mẫu.
  Future<List<GrammarLessonModel>> getAllLessons() async {
    if (_cachedLessons != null) {
      return _cachedLessons!;
    }

    final fixture = kDebugMode ? fixtureLoaderForTesting : null;
    final rows = fixture == null
        ? await CloudLearningCatalog.instance.load('grammar')
        : await fixture();
    return _cachedLessons = rows.map(GrammarLessonModel.fromJson).toList();
  }

  /// Lấy 25 chủ đề Ngữ pháp toàn tập (Reference)
  Future<List<GrammarLessonModel>> getReferenceLessons() async {
    final all = await getAllLessons();
    return all.where((l) => l.category == 'reference').toList();
  }

  /// Lấy các bài học Ngữ pháp nâng cao (Advanced)
  Future<List<GrammarLessonModel>> getAdvancedLessons() async {
    final all = await getAllLessons();
    return all.where((l) => l.category == 'advanced').toList();
  }

  /// Lấy bài học theo ID hoặc Slug
  Future<GrammarLessonModel?> getLessonById(String id) async {
    final all = await getAllLessons();
    try {
      return all.firstWhere((l) => l.id == id || l.slug == id);
    } catch (_) {
      return null;
    }
  }

  /// Lấy danh sách bài học theo Phần (Part 1 -> 6, hoặc 7 cho Advanced)
  Future<List<GrammarLessonModel>> getLessonsByPart(int partNumber) async {
    final all = await getAllLessons();
    return all.where((l) => l.partNumber == partNumber).toList();
  }

  /// Lấy danh sách 6 phần của Ngữ pháp toàn tập
  Future<Map<int, List<GrammarLessonModel>>>
      getGroupedReferenceLessons() async {
    final ref = await getReferenceLessons();
    final Map<int, List<GrammarLessonModel>> map = {};
    for (final l in ref) {
      final p = l.partNumber ?? 1;
      map.putIfAbsent(p, () => []).add(l);
    }
    return map;
  }

  /// Xóa cache khi cần nạp lại dữ liệu
  void clearCache() {
    _cachedLessons = null;
    CloudLearningCatalog.instance.clearCache();
  }
}
