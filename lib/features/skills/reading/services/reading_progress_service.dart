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

  Future<ReadingTestResult?> getLatestResult(String testId,
      {bool strict = false}) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final raw = prefs.getString('$_resultsKeyPrefix$testId');
      if (raw == null) {
        if (strict) throw const FormatException('Missing saved Reading result');
        return null;
      }
      try {
        final json = jsonDecode(raw) as Map<String, dynamic>;
        final result = ReadingTestResult.fromJson(json);
        if (strict && result.testId != testId) {
          throw const FormatException('Mismatched Reading result ID');
        }
        return result;
      } catch (_) {
        if (strict) throw const FormatException('Invalid saved Reading result');
        return null;
      }
    });
  }

  Future<List<ReadingTestResult>> getAllResults({bool strict = false}) async {
    return _storage.run(() async {
      final prefs = await _storage.open();
      final completedIds = prefs.getStringList(_allCompletedIdsKey) ?? [];
      final List<ReadingTestResult> list = [];

      for (final id in completedIds.toSet()) {
        final result = await getLatestResult(id, strict: strict);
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
