import 'dart:convert';
import 'package:flutter/services.dart';
import '../models/grammar_lesson_model.dart';
import '../../../services/cloud_learning_catalog.dart';

class GrammarLessonsRepository {
  static final GrammarLessonsRepository instance = GrammarLessonsRepository._();
  GrammarLessonsRepository._();

  List<GrammarLessonModel>? _cachedLessons;

  /// Nạp toàn bộ bài học từ assets/data/grammar_lessons.json (có cache)
  Future<List<GrammarLessonModel>> getAllLessons() async {
    if (_cachedLessons != null) {
      return _cachedLessons!;
    }

    if (CloudLearningCatalog.enabled) {
      final rows = await CloudLearningCatalog.instance.load('grammar');
      return _cachedLessons = rows.map(GrammarLessonModel.fromJson).toList();
    }

    try {
      final jsonString =
          await rootBundle.loadString('assets/data/grammar_lessons.json');
      final dynamic raw = jsonDecode(jsonString);

      if (raw is List) {
        _cachedLessons = raw
            .map((item) =>
                GrammarLessonModel.fromJson(item as Map<String, dynamic>))
            .toList();
      } else {
        _cachedLessons = [];
      }
      return _cachedLessons!;
    } catch (e) {
      return [];
    }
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
    if (id == 'sample_a2_comparatives' || id == 'sample-a2-comparatives') {
      try {
        final data = jsonDecode(await rootBundle.loadString(
            'assets/data/grammar_sample_cluster.json')) as List<dynamic>;
        return GrammarLessonModel.fromJson(data.first as Map<String, dynamic>);
      } catch (_) {
        return null;
      }
    }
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
