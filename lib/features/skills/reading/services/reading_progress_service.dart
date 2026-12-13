import 'dart:convert';
import '../../../../core/storage/user_scoped_storage.dart';
import '../models/reading_result_model.dart';

class ReadingProgressService {
  final UserScopedStorage _storage = UserScopedStorage();
  static const String _resultsKeyPrefix = 'reading_results_';
  static const String _allCompletedIdsKey = 'reading_completed_test_ids';

  Future<void> saveTestResult(ReadingTestResult result) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final jsonStr = jsonEncode(result.toJson());
      await prefs.setString('$_resultsKeyPrefix${result.testId}', jsonStr);

      final completedList = prefs.getStringList(_allCompletedIdsKey) ?? [];
      if (!completedList.contains(result.testId)) {
        completedList.add(result.testId);
        await prefs.setStringList(_allCompletedIdsKey, completedList);
      }
    });
  }

  Future<ReadingTestResult?> getLatestResult(String testId) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final raw = prefs.getString('$_resultsKeyPrefix$testId');
      if (raw == null) return null;
      try {
        final json = jsonDecode(raw) as Map<String, dynamic>;
        return ReadingTestResult.fromJson(json);
      } catch (_) {
        return null;
      }
    });
  }

  Future<List<ReadingTestResult>> getAllResults() async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final completedIds = prefs.getStringList(_allCompletedIdsKey) ?? [];
      final List<ReadingTestResult> list = [];

      for (final id in completedIds) {
        final result = await getLatestResult(id);
        if (result != null) list.add(result);
      }
      return list;
    });
  }

  Future<Set<String>> getCompletedTestIds() async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      return (prefs.getStringList(_allCompletedIdsKey) ?? []).toSet();
    });
  }
}
