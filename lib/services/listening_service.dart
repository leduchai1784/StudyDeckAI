import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/network/supabase_service.dart';
import '../core/storage/user_scope.dart';
import '../features/skills/listening/models/dictation_model.dart';
import '../features/skills/listening/models/listening_test_model.dart';

/// The smallest current IPA scoring identities needed for activity coverage.
/// This deliberately excludes audio, examples, meanings and other lesson data.
typedef IpaCoverageQuestion = ({
  String wordA,
  String wordB,
  String targetWord,
});

typedef IpaCoverageCatalog = Map<String, Map<String, IpaCoverageQuestion>>;

/// Exact current text-only Dictation source identity, generated only after
/// bounded current Data API validation. Not audio, rights or score evidence.
/// A stale owner or a different materialized exercise cannot reuse it.
class DictationTextSnapshot {
  DictationTextSnapshot._(this.exerciseId, this.lease,
      List<int> ids, List<String> targets)
      : rowIds = List.unmodifiable(ids),
        _targets = List.unmodifiable(targets),
        fingerprint = sha256.convert(utf8.encode(jsonEncode([
          'dictation-system-tts-content-v1',
          exerciseId,
          ids.length,
          for (var i = 0; i < ids.length; i++) [ids[i], i + 1, targets[i]],
        ]))).toString();

  final String exerciseId;
  final UserLease lease;
  final List<int> rowIds;
  final List<String> _targets;
  final String fingerprint;

  bool matchesExercise(DictationExercise exercise) {
    if (!lease.isCurrent || lease.owner == null ||
        exercise.id != exerciseId ||
        exercise.declaredTotalSentences != rowIds.length ||
        exercise.sentences.length != rowIds.length) {
      return false;
    }
    for (var i = 0; i < rowIds.length; i++) {
      final sentence = exercise.sentences[i];
      if (sentence.sourceExerciseId != exerciseId ||
          sentence.sourceRowId != rowIds[i] ||
          sentence.sentenceNumber != i + 1 ||
          sentence.targetText != _targets[i]) {
        return false;
      }
    }
    return true;
  }
}

/// Loads public Listening catalog data (Cambridge tests, Dictation, IPA) from
/// Supabase Data API using explicit ascending pagination and lazy detail fetches.
class ListeningService {
  ListeningService({SupabaseClient? client, this.pageSize = 250})
      : _client = client;

  static final ListeningService instance = ListeningService();
  static ListeningService? overrideForTesting;
  static ListeningService get effective => overrideForTesting ?? instance;

  final SupabaseClient? _client;
  final int pageSize;
  List<ListeningTest>? _testsCache;
  final Map<String, ListeningTest> _testDetailsCache = {};
  List<DictationExercise>? _dictationCache;
  final Map<String, DictationExercise> _dictationDetailsCache = {};
  List<IpaMinimalPairCategory>? _ipaCache;

  SupabaseClient get client => _client ?? SupabaseService.instance.client;

  List<DictationExercise> get cachedDictationExercises =>
      _dictationCache ?? const <DictationExercise>[];

  void clearCache() {
    _testsCache = null;
    _testDetailsCache.clear();
    _dictationCache = null;
    _dictationDetailsCache.clear();
    _ipaCache = null;
  }

  Future<List<Map<String, dynamic>>> _fetchAllPages(
    Future<List<dynamic>> Function(int offset, int limit) fetchPage,
  ) async {
    if (pageSize <= 0) {
      throw ArgumentError.value(pageSize, 'pageSize');
    }
    final all = <Map<String, dynamic>>[];
    for (var offset = 0;; offset += pageSize) {
      final rows = await fetchPage(offset, pageSize);
      for (final r in rows) {
        all.add(Map<String, dynamic>.from(r as Map));
      }
      if (rows.length < pageSize) break;
    }
    return all;
  }

  Future<List<ListeningTest>> fetchTests({bool forceRefresh = false}) async {
    if (!forceRefresh && _testsCache != null) return _testsCache!;
    final rows = await _fetchAllPages((offset, limit) => client
        .from('listening_tests')
        .select(
          'id,title,subtitle,book_series,band_target,duration_minutes,total_questions,is_published',
        )
        .eq('is_published', true)
        .order('book_series', ascending: true)
        .order('id', ascending: true)
        .range(offset, offset + limit - 1));
    final list = rows.map(ListeningTest.fromRow).toList(growable: false);
    _testsCache = list;
    return list;
  }

  /// Optional catalog metadata for a selected Cambridge book. Only the
  /// already-public section identity/number projection is read. Never fetch
  /// audio locations, transcripts, questions or assessment answer material.
  Future<Map<String, List<int>>> fetchCatalogParts(List<String> testIds) async {
    final ids = testIds.toSet();
    if (ids.isEmpty ||
        ids.length != testIds.length ||
        ids.length > 50 ||
        ids.any((id) => id.isEmpty || id != id.trim())) {
      return const {};
    }
    try {
      // A Cambridge test has at most four Parts. A sentinel row lets us
      // detect an unexpectedly long/truncated response without fetching media.
      final limit = ids.length * 4 + 1;
      final rows = await client
          .from('listening_sections')
          .select('test_id,part_number')
          .inFilter('test_id', testIds)
          .order('test_id', ascending: true)
          .order('part_number', ascending: true)
          .limit(limit);
      if (rows.length >= limit) return const {};
      final parts = <String, Set<int>>{};
      final invalid = <String>{};
      for (final row in rows) {
        final id = row['test_id'];
        if (id is! String ||
            !ids.contains(id) ||
            row.keys.any((key) => key != 'test_id' && key != 'part_number')) {
          return const {};
        }
        final part = row['part_number'];
        if (part is! int || part < 1 || part > 4 ||
            !parts.putIfAbsent(id, () => <int>{}).add(part)) {
          invalid.add(id);
        }
      }
      return Map<String, List<int>>.unmodifiable({
        for (final entry in parts.entries)
          if (entry.value.isNotEmpty && !invalid.contains(entry.key))
            entry.key: List<int>.unmodifiable(entry.value.toList()..sort()),
      });
    } on Exception {
      // Optional metadata failure: the reference catalog remains navigable.
      return const {};
    }
  }

  Future<ListeningTest> fetchTestDetail(
    ListeningTest summary, {
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && summary.sections.isNotEmpty) return summary;
    if (!forceRefresh && _testDetailsCache.containsKey(summary.id)) {
      return _testDetailsCache[summary.id]!;
    }

    final secRows = await _fetchAllPages((offset, limit) => client
        .from('listening_sections')
        .select(
          'id,test_id,part_number,section_title,section_instruction,audio_url',
        )
        .eq('test_id', summary.id)
        .order('part_number', ascending: true)
        .order('id', ascending: true)
        .range(offset, offset + limit - 1));

    if (secRows.isEmpty) {
      throw const FormatException('Listening test has no sections on server.');
    }

    final sectionIds =
        secRows.map((s) => s['id'].toString()).toList(growable: false);
    final qRows = await _fetchAllPages((offset, limit) => client
        .from('listening_questions')
        .select(
          'id,section_id,question_number,question_type,question_text,options,audio_timestamp_seconds',
        )
        .inFilter('section_id', sectionIds)
        .order('section_id', ascending: true)
        .order('question_number', ascending: true)
        .range(offset, offset + limit - 1));

    final questionsBySection = <String, List<ListeningQuestion>>{};
    for (final qRow in qRows) {
      final secId = qRow['section_id']?.toString() ?? '';
      questionsBySection
          .putIfAbsent(secId, () => <ListeningQuestion>[])
          .add(ListeningQuestion.fromRow({
            for (final key in [
              'id',
              'section_id',
              'question_number',
              'question_type',
              'question_text',
              'options',
              'audio_timestamp_seconds'
            ])
              if (qRow.containsKey(key)) key: qRow[key]
          }));
    }

    final sections = secRows.map((sRow) {
      final secId = sRow['id'].toString();
      final qs = questionsBySection[secId] ?? const <ListeningQuestion>[];
      return ListeningSection.fromRow({
        for (final key in [
          'id',
          'test_id',
          'part_number',
          'section_title',
          'section_instruction',
          'audio_url'
        ])
          if (sRow.containsKey(key)) key: sRow[key]
      }, questions: qs);
    }).toList(growable: false);

    final detailed = summary.copyWithSections(sections);
    _testDetailsCache[summary.id] = detailed;
    return detailed;
  }

  Future<List<DictationExercise>> fetchDictationExercises({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _dictationCache != null) return _dictationCache!;
    final rows = await _fetchAllPages((offset, limit) => client
        .from('dictation_exercises')
        .select(
          'id,title,band_level,source_topic,category,description,'
          'duration_minutes,total_sentences,difficulty_tier',
        )
        .order('id', ascending: true)
        .range(offset, offset + limit - 1));
    final list = rows.map(DictationExercise.fromJson).toList(growable: false);
    _dictationCache = list;
    return list;
  }

  Future<DictationExercise> fetchDictationDetail(
    DictationExercise summary, {
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && summary.sentences.isNotEmpty) return summary;
    if (!forceRefresh && _dictationDetailsCache.containsKey(summary.id)) {
      return _dictationDetailsCache[summary.id]!;
    }

    final sRows = await _fetchAllPages((offset, limit) => client
        .from('dictation_sentences')
        .select(
          'id,exercise_id,sentence_number,target_text,hint,translation_vi,'
          'audio_url,time_start,time_end',
        )
        .eq('exercise_id', summary.id)
        .order('sentence_number', ascending: true)
        .order('id', ascending: true)
        .range(offset, offset + limit - 1));

    if (sRows.isEmpty) {
      throw const FormatException(
          'Dictation exercise has no sentences on server.');
    }

    final sentences =
        sRows.map(DictationSentence.fromJson).toList(growable: false);
    if (sentences.any((s) => s.targetText.trim().isEmpty) ||
        (summary.totalSentences > 0 &&
            sentences.length != summary.totalSentences)) {
      throw const FormatException('Incomplete dictation study material.');
    }
    final detailed = summary.copyWithSentences(sentences);
    _dictationDetailsCache[summary.id] = detailed;
    return detailed;
  }

  /// Materialize only one current, already text-verified Dictation source.
  /// The bounded response is rechecked against the supplied exact snapshot;
  /// media URLs are ordinary lesson metadata, no recording is fetched here.
  Future<DictationExercise> fetchCurrentDictationReviewExercise(
      DictationTextSnapshot snapshot) async {
    final lease = snapshot.lease;
    lease.validate(writing: true);
    final id = snapshot.exerciseId;
    final count = snapshot.rowIds.length;
    final header = await client
        .from('dictation_exercises')
        .select('id,title,band_level,source_topic,category,description,'
            'duration_minutes,total_sentences,difficulty_tier')
        .eq('id', id)
        .limit(2)
        .count(CountOption.exact)
        .retry(enabled: false)
        .timeout(const Duration(seconds: 3));
    lease.validate(writing: true);
    if (header.count != 1 || header.data.length != 1 ||
        header.data.single['id'] != id ||
        header.data.single['title'] is! String ||
        (header.data.single['title'] as String).trim().isEmpty ||
        header.data.single['total_sentences'] is! int ||
        header.data.single['total_sentences'] != count) {
      throw const FormatException('Current Dictation exercise unavailable.');
    }
    final rows = await client
        .from('dictation_sentences')
        .select('id,exercise_id,sentence_number,target_text,hint,translation_vi,'
            'audio_url,time_start,time_end')
        .eq('exercise_id', id)
        .order('sentence_number', ascending: true)
        .order('id', ascending: true)
        .limit(count + 1)
        .count(CountOption.exact)
        .retry(enabled: false)
        .timeout(const Duration(seconds: 5));
    lease.validate(writing: true);
    if (rows.count != count || rows.data.length != count) {
      throw const FormatException('Changed Dictation exercise.');
    }
    bool validTime(Object? value) =>
        value == null || (value is num && value.isFinite && value >= 0);
    for (var i = 0; i < count; i++) {
      final row = rows.data[i];
      final start = row['time_start'], end = row['time_end'];
      if (row['id'] is! int || row['id'] != snapshot.rowIds[i] ||
          row['exercise_id'] != id ||
          row['sentence_number'] is! int || row['sentence_number'] != i + 1 ||
          row['target_text'] is! String || !validTime(start) ||
          !validTime(end) || (start is num && end is num && end < start)) {
        throw const FormatException('Changed Dictation exercise row.');
      }
    }
    final exercise = DictationExercise.fromJson(header.data.single)
        .copyWithSentences(List.unmodifiable(
            rows.data.map(DictationSentence.fromJson)));
    if (!snapshot.matchesExercise(exercise)) {
      throw const FormatException('Changed Dictation exercise.');
    }
    lease.validate(writing: true);
    return exercise;
  }

  /// Re-read one exact current source for future system-TTS evidence only.
  /// This uses neither cached material nor raw route payloads, and never
  /// fetches media URLs, audio bytes, hints, translations or learner records.
  Future<DictationTextSnapshot> fetchCurrentDictationTextSnapshot(
      String exerciseId, UserLease lease) async {
    lease.validate(writing: true);
    if (exerciseId.isEmpty || exerciseId != exerciseId.trim()) {
      throw const FormatException('Invalid Dictation source identity.');
    }
    const maxSentences = 500;
    const maxSafeRowId = 9007199254740991;
    final metadata = await client
        .from('dictation_exercises')
        .select('id,total_sentences')
        .eq('id', exerciseId)
        .limit(2)
        .count(CountOption.exact)
        .retry(enabled: false)
        .timeout(const Duration(seconds: 3));
    lease.validate(writing: true);
    if (metadata.count != 1 || metadata.data.length != 1) {
      throw const FormatException('Current Dictation source unavailable.');
    }
    final header = metadata.data.single;
    final declaredCount = header['total_sentences'];
    if (header.length != 2 ||
        header['id'] != exerciseId ||
        declaredCount is! int ||
        declaredCount < 1 ||
        declaredCount > maxSentences) {
      throw const FormatException('Invalid Dictation source metadata.');
    }
    final detail = await client
        .from('dictation_sentences')
        .select('id,exercise_id,sentence_number,target_text,time_start,time_end')
        .eq('exercise_id', exerciseId)
        .order('sentence_number', ascending: true)
        .order('id', ascending: true)
        .limit(declaredCount + 1)
        .count(CountOption.exact)
        .retry(enabled: false)
        .timeout(const Duration(seconds: 5));
    lease.validate(writing: true);
    if (detail.count != declaredCount || detail.data.length != declaredCount) {
      throw const FormatException('Incomplete Dictation text source.');
    }
    final ids = <int>[];
    final seen = <int>{};
    final targets = <String>[];
    bool validTime(Object? value) =>
        value == null || (value is num && value.isFinite && value >= 0);
    for (var i = 0; i < detail.data.length; i++) {
      final row = detail.data[i];
      final id = row['id'];
      final number = row['sentence_number'];
      final target = row['target_text'];
      final start = row['time_start'];
      final end = row['time_end'];
      if (row.length != 6 ||
          !row.keys.toSet().containsAll(const {
            'id', 'exercise_id', 'sentence_number', 'target_text',
            'time_start', 'time_end',
          }) ||
          row['exercise_id'] != exerciseId ||
          id is! int ||
          id < 1 ||
          id > maxSafeRowId ||
          !seen.add(id) ||
          number is! int ||
          number != i + 1 ||
          target is! String ||
          DictationSentence(sentenceNumber: number, targetText: target)
              .isAccurate('') ||
          !validTime(start) ||
          !validTime(end) ||
          (start is num && end is num && end < start)) {
        throw const FormatException('Invalid Dictation text source row.');
      }
      ids.add(id);
      targets.add(target);
    }
    lease.validate(writing: true);
    return DictationTextSnapshot._(exerciseId, lease, ids, targets);
  }

  /// Fresh catalog evidence for a recommendation candidate, not a substitute
  /// for the existing reference catalog used by the IPA practice screen.
  /// Both the category and its entire question set must be explicitly approved.
  Future<IpaMinimalPairCategory?> fetchApprovedIpaReviewPair(
    String pairId,
  ) async {
    if (pairId.isEmpty || pairId != pairId.trim()) return null;
    try {
      final rows = await client
          .from('ipa_categories')
          .select(
            'id,sound_pair_title,word_pair_label,sound_type,description,'
            'total_questions,review_status,ipa_questions('
            'id,category_id,word_a,ipa_a,meaning_a,word_b,ipa_b,meaning_b,'
            'target_word,example_sentence,review_status)',
          )
          .eq('id', pairId)
          .eq('review_status', 'approved')
          .eq('ipa_questions.review_status', 'approved')
          .limit(2);
      if (rows.length != 1) return null;
      final row = rows.single;
      final total = row['total_questions'];
      final questions = row['ipa_questions'];
      if (row['id'] != pairId ||
          row['review_status'] != 'approved' ||
          total is! int ||
          total < 1 ||
          total > 100 ||
          questions is! List ||
          questions.length != total) {
        return null;
      }
      final mapped = <IpaQuestion>[];
      final ids = <String>{};
      for (final question in questions) {
        if (question is! Map<String, dynamic> ||
            question['category_id'] != pairId ||
            question['review_status'] != 'approved') {
          return null;
        }
        final id = question['id'];
        if (id is! String || id.trim().isEmpty || !ids.add(id)) return null;
        final parsed = IpaQuestion.fromRow(question);
        if (parsed.wordA.trim().isEmpty ||
            parsed.wordB.trim().isEmpty ||
            parsed.wordA == parsed.wordB ||
            (parsed.targetWord != parsed.wordA &&
                parsed.targetWord != parsed.wordB)) {
          return null;
        }
        mapped.add(parsed);
      }
      // Ordinary practice orders by question ID. Match that canonical order
      // before comparing a receipt's exact ordered scoring fingerprint.
      mapped.sort((a, b) => a.id.compareTo(b.id));
      final result = IpaMinimalPairCategory.fromRow(
        row,
        questions: List<IpaQuestion>.unmodifiable(mapped),
      );
      return result.soundPairTitle.trim().isEmpty ? null : result;
    } on Exception {
      // Includes older backends without review_status and network failures.
      // Never fall back to cached reference or bundled demo material.
      return null;
    }
  }

  /// Bounded current catalogue metadata for Profile only. The ordinary IPA
  /// practice catalogue is account-visible, not an expert-score cohort.
  /// Reject partial or ambiguous data instead of publishing a smaller total.
  /// Never loads media, lesson explanations, or the full practice payload.
  Future<IpaCoverageCatalog> fetchIpaProgressCatalog(UserLease lease) async {
    lease.validate(writing: true);
    const maxPairs = 64;
    const maxQuestions = 800;
    final categoriesResponse = await client
        .from('ipa_categories')
        .select('id,total_questions')
        .order('id', ascending: true)
        .limit(maxPairs + 1)
        .count(CountOption.exact)
        .retry(enabled: false)
        .timeout(const Duration(seconds: 2));
    lease.validate(writing: true);
    final categories = categoriesResponse.data;
    if (categories.isEmpty ||
        categories.length > maxPairs ||
        categoriesResponse.count != categories.length) {
      throw const FormatException('IPA progress catalogue unavailable.');
    }
    final counts = <String, int>{};
    var total = 0;
    for (final row in categories) {
      final id = row['id'];
      final count = row['total_questions'];
      if (row.length != 2 ||
          id is! String ||
          id.isEmpty ||
          id != id.trim() ||
          counts.containsKey(id) ||
          count is! int ||
          count < 1 ||
          count > 100) {
        throw const FormatException('Invalid IPA progress category.');
      }
      counts[id] = count;
      total += count;
    }
    if (total > maxQuestions) {
      throw const FormatException('IPA progress catalogue exceeds limit.');
    }
    final questionsResponse = await client
        .from('ipa_questions')
        .select('id,category_id,word_a,word_b,target_word')
        .inFilter('category_id', counts.keys.toList())
        .order('category_id', ascending: true)
        .order('id', ascending: true)
        .limit(total + 1)
        .count(CountOption.exact)
        .retry(enabled: false)
        .timeout(const Duration(seconds: 2));
    lease.validate(writing: true);
    final rows = questionsResponse.data;
    if (rows.length != total || questionsResponse.count != total) {
      throw const FormatException('Truncated or changed IPA catalogue.');
    }

    final pairs = <String, Map<String, IpaCoverageQuestion>>{
      for (final id in counts.keys) id: {},
    };
    final seen = <String>{};
    for (final row in rows) {
      final id = row['id'];
      final category = row['category_id'];
      final a = row['word_a'];
      final b = row['word_b'];
      final target = row['target_word'];
      if (row.length != 5 ||
          id is! String ||
          id.isEmpty ||
          id != id.trim() ||
          !seen.add(id) ||
          category is! String ||
          !pairs.containsKey(category) ||
          a is! String ||
          a.trim().isEmpty ||
          b is! String ||
          b.trim().isEmpty ||
          a.trim() == b.trim() ||
          (target != a && target != b)) {
        throw const FormatException('Invalid IPA progress question.');
      }
      pairs[category]![id] = (
        wordA: a,
        wordB: b,
        targetWord: target as String,
      );
    }
    for (final entry in pairs.entries) {
      if (entry.value.length != counts[entry.key]) {
        throw const FormatException('IPA pair coverage is incomplete.');
      }
    }
    return Map.unmodifiable({
      for (final entry in pairs.entries)
        entry.key: Map<String, IpaCoverageQuestion>.unmodifiable(entry.value),
    });
  }

  Future<List<IpaMinimalPairCategory>> fetchIpaCategories({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _ipaCache != null) return _ipaCache!;

    final catRows = await _fetchAllPages((offset, limit) => client
        .from('ipa_categories')
        .select(
          'id,sound_pair_title,word_pair_label,sound_type,description,total_questions',
        )
        .order('id', ascending: true)
        .range(offset, offset + limit - 1));

    final qRows = await _fetchAllPages((offset, limit) => client
        .from('ipa_questions')
        .select(
          'id,category_id,word_a,ipa_a,meaning_a,word_b,ipa_b,meaning_b,'
          'target_word,example_sentence',
        )
        .order('category_id', ascending: true)
        .order('id', ascending: true)
        .range(offset, offset + limit - 1));

    final questionsByCat = <String, List<IpaQuestion>>{};
    for (final qRow in qRows) {
      final catId = qRow['category_id']?.toString() ?? '';
      questionsByCat
          .putIfAbsent(catId, () => <IpaQuestion>[])
          .add(IpaQuestion.fromRow(qRow));
    }

    final categories = catRows.map((cRow) {
      final catId = cRow['id'].toString();
      return IpaMinimalPairCategory.fromRow(
        cRow,
        questions: questionsByCat[catId] ?? const <IpaQuestion>[],
      );
    }).toList(growable: false);

    _ipaCache = categories;
    return categories;
  }
}
